import AppKit
import Combine
import ReadAssistCore

@MainActor
final class ReadingModel: ObservableObject {
    @Published var source = "" {
        didSet {
            if source != oldValue {
                resetAnswer()
                tokens = validText ? WordToken.tokenize(source) : []
                mode = tokens.count > 1 ? .passage : .word
                selected = tokens.count == 1 ? tokens.first : nil
            }
        }
    }
    @Published private(set) var mode: ReadingMode = .word
    @Published var editing = true
    @Published private(set) var selected: WordToken?
    @Published private(set) var tokens: [WordToken] = []
    @Published private(set) var answer = ""
    @Published private(set) var error: String?
    @Published private(set) var busy = false
    @Published private(set) var complete = false
    @Published private(set) var detailed = false
    @Published var shortcutAvailable = true
    @Published var configured = false
    @Published private(set) var needsSelectionAccess = false

    private let client: any ExplanationClient
    private let readKey: @MainActor () throws -> String
    private let cloudAllowed: @MainActor () -> Bool
    private var task: Task<Void, Never>?
    private var generation = UUID()

    init(client: any ExplanationClient = LunaClient(),
         readKey: @escaping @MainActor () throws -> String = { try KeychainStore.read() },
         cloudAllowed: @escaping @MainActor () -> Bool = { UserDefaults.standard.bool(forKey: "cloudEnabled") }) {
        self.client = client
        self.readKey = readKey
        self.cloudAllowed = cloudAllowed
    }

    var validText: Bool {
        !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && source.count <= 12_000 && source.utf8.count <= 24_000
    }

    /// Preview only. Editing and pasting must not send text before an explicit action.
    func load(_ text: String) {
        needsSelectionAccess = false
        resetAnswer()
        self.source = text.trimmingCharacters(in: .whitespacesAndNewlines)
        editing = !validText
        if !source.isEmpty && !validText { error = ReadingError.tooLong.localizedDescription }
    }

    /// Trusted in-app selection actions use automatic routing. macOS Services
    /// use `load` instead so another process cannot trigger billable requests.
    func explainSelection(_ text: String) {
        load(text)
        guard validText else {
            if source.isEmpty { error = ReadingError.emptyText.localizedDescription }
            return
        }
        explain()
    }

    func selectionFailed(_ failure: SelectionError) {
        load("")
        error = failure.localizedDescription
        needsSelectionAccess = failure == .permissionRequired
    }

    func paste() {
        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else {
            load("")
            error = "The clipboard has no text. Copy a sentence or paragraph, then try again."
            return
        }
        load(text)
    }

    func useText() {
        explainSelection(source)
    }

    func explain(more: Bool = false) {
        resetAnswer()
        do {
            let request = try ReadingRequest(source: source, mode: mode, token: selected, detailed: more)
            guard cloudAllowed() else { throw ReadingError.cloudDisabled }
            let key = try readKey()
            guard !key.isEmpty else { throw ReadingError.missingKey }
            let id = generation
            busy = true
            detailed = more
            let client = client
            task = Task { [weak self] in
                do {
                    let text = try await client.explain(request, apiKey: key) { [weak self] text in
                        await self?.receive(text, generation: id)
                    }
                    guard let self, self.generation == id, !Task.isCancelled else { return }
                    self.answer = text
                    self.busy = false
                    self.complete = true
                    self.task = nil
                } catch {
                    guard let self, self.generation == id, !Task.isCancelled else { return }
                    self.busy = false
                    self.complete = false
                    self.error = Self.message(for: error)
                    self.task = nil
                }
            }
        } catch { self.error = Self.message(for: error) }
    }

    private func receive(_ text: String, generation id: UUID) {
        guard generation == id, busy else { return }
        answer = text
    }

    func stop() {
        generation = UUID()
        task?.cancel()
        task = nil
        busy = false
        complete = false
        error = "Stopped. Any text shown is incomplete."
    }

    func resetAnswer() {
        generation = UUID()
        task?.cancel()
        task = nil
        busy = false
        complete = false
        detailed = false
        answer = ""
        error = nil
    }

    func clear() {
        resetAnswer()
        selected = nil
        source = ""
        editing = true
    }

    func refreshConfiguration() {
        configured = cloudAllowed() && KeychainStore.containsKey()
    }

    private static func message(for error: Error) -> String {
        if let error = error as? ReadingError { return error.localizedDescription }
        if let error = error as? KeychainError { return error.localizedDescription }
        if let error = error as? URLError {
            switch error.code {
            case .timedOut: return "The request timed out. Please try again."
            case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost:
                return "Couldn't reach OpenAI. Check your connection, then try again."
            case .cancelled: return "Stopped. Any text shown is incomplete."
            default: return "A network error interrupted the explanation. Please try again."
            }
        }
        return "Couldn't complete the explanation. Please try again."
    }
}
