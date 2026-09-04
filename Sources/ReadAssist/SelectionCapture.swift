import AppKit
import ApplicationServices

enum SelectionError: LocalizedError, Equatable {
    case permissionRequired, noSourceApp, sourceChanged, noSelection, protectedField
    case clipboardUnavailable, releaseShortcut, copyUnavailable
    var errorDescription: String? {
        switch self {
        case .permissionRequired: "Enable Accessibility access for Read Assist in Settings to use highlighted text without copying."
        case .noSourceApp: "Return to your reading app, select text, then press Control–Option–R."
        case .sourceChanged: "The active app changed before the selection was captured. Select the text and try again."
        case .noSelection: "No selected text was received. Select a word or passage, then try again. Old clipboard text was not used."
        case .protectedField: "Read Assist does not capture password or protected text fields."
        case .clipboardUnavailable: "The clipboard couldn't be safely preserved. Use the explicit Read Copied Text option for now."
        case .releaseShortcut: "Release the shortcut keys after pressing Control–Option–R, then try again."
        case .copyUnavailable: "This app couldn't provide the selection. Try its Services menu or the explicit Read Copied Text option."
        }
    }
}

struct SelectionSource: Sendable {
    let pid: pid_t
    let bundleID: String
}

enum AccessibleSelection: Sendable {
    case text(String), unavailable, protectedField
}

@MainActor
protocol SelectionEnvironment {
    var permitted: Bool { get }
    var frontmostPID: pid_t? { get }
    var pasteboard: NSPasteboard { get }
    func selectedText(pid: pid_t) async -> AccessibleSelection
    func waitForReleasedModifiers() async throws
    func sendCopy(pid: pid_t) throws
    func pause() async throws
}

/// Materializes all available clipboard types before requesting Copy. Never clears the board on failure.
@MainActor
struct ClipboardSnapshot {
    let changeCount: Int
    private let items: [[NSPasteboard.PasteboardType: Data]]

    init(_ board: NSPasteboard) throws {
        changeCount = board.changeCount
        var items: [[NSPasteboard.PasteboardType: Data]] = []
        var bytes = 0
        for item in board.pasteboardItems ?? [] {
            var types: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                guard let data = item.data(forType: type) else { throw SelectionError.clipboardUnavailable }
                bytes += data.count
                guard bytes <= 16_000_000 else { throw SelectionError.clipboardUnavailable }
                types[type] = data
            }
            items.append(types)
        }
        guard board.changeCount == changeCount else { throw SelectionError.clipboardUnavailable }
        self.items = items
    }

    @discardableResult func restore(_ board: NSPasteboard, ifUnchanged expected: Int) -> Bool {
        guard board.changeCount == expected else { return false }
        let originals = items.map { data in
            let item = NSPasteboardItem()
            for (type, bytes) in data { item.setData(bytes, forType: type) }
            return item
        }
        board.clearContents()
        if !originals.isEmpty { board.writeObjects(originals) }
        return true
    }
}

@MainActor
struct SelectionCapturer {
    let environment: any SelectionEnvironment
    init(environment: any SelectionEnvironment = MacSelectionEnvironment()) { self.environment = environment }

    func capture(from source: SelectionSource) async throws -> String {
        guard environment.permitted else { throw SelectionError.permissionRequired }
        try checkSource(source)
        let accessible = await environment.selectedText(pid: source.pid)
        try Task.checkCancellation()
        try checkSource(source)
        switch accessible {
        case .protectedField: throw SelectionError.protectedField
        case .text(let text) where !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty: return text
        default: break
        }
        // Capture while the source still owns focus; the reading panel is only activated afterward.
        try await environment.waitForReleasedModifiers()
        try Task.checkCancellation()
        try checkSource(source)
        let board = environment.pasteboard
        let snapshot = try ClipboardSnapshot(board)
        var copiedChange: Int?
        defer {
            if let copiedChange { snapshot.restore(board, ifUnchanged: copiedChange) }
        }
        try environment.sendCopy(pid: source.pid)
        for _ in 0..<75 {
            try checkSource(source)
            if board.changeCount != snapshot.changeCount {
                copiedChange = board.changeCount
                if let text = board.string(forType: .string), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   board.changeCount == copiedChange {
                    try Task.checkCancellation()
                    return text
                }
            }
            do { try await environment.pause() }
            catch {
                // A cancellation can arrive just after Copy was delivered, before the next poll.
                if copiedChange == nil, environment.frontmostPID == source.pid, board.changeCount != snapshot.changeCount {
                    copiedChange = board.changeCount
                }
                throw error
            }
        }
        throw SelectionError.noSelection
    }

    private func checkSource(_ source: SelectionSource) throws {
        guard environment.frontmostPID == source.pid else { throw SelectionError.sourceChanged }
    }
}

@MainActor
struct MacSelectionEnvironment: SelectionEnvironment {
    var permitted: Bool { AXIsProcessTrusted() }
    var frontmostPID: pid_t? { NSWorkspace.shared.frontmostApplication?.processIdentifier }
    var pasteboard: NSPasteboard { .general }

    func selectedText(pid: pid_t) async -> AccessibleSelection {
        await Task.detached(priority: .userInitiated) { Self.readAccessibility(pid: pid) }.value
    }

    func waitForReleasedModifiers() async throws {
        let modifiers: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand, .maskShift]
        for _ in 0..<60 {
            if CGEventSource.flagsState(.combinedSessionState).intersection(modifiers).isEmpty { return }
            try await pause()
        }
        throw SelectionError.releaseShortcut
    }

    func sendCopy(pid: pid_t) throws {
        guard frontmostPID == pid else { throw SelectionError.sourceChanged }
        guard let source = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: 8, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: 8, keyDown: false) else {
            throw SelectionError.copyUnavailable
        }
        down.flags = .maskCommand
        up.flags = .maskCommand
        // Deliver only to the captured source process, not whichever app might gain focus next.
        down.postToPid(pid)
        up.postToPid(pid)
    }

    func pause() async throws { try await Task.sleep(for: .milliseconds(20)) }

    /// Only tests the role beneath the selection gesture; does not copy or read document text.
    func isTextSurface(pid: pid_t, at point: NSPoint) async -> Bool {
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        let x = Float(point.x), y = Float(top - point.y)
        return await Task.detached(priority: .userInitiated) {
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.15)
            var hit: AXUIElement?
            guard AXUIElementCopyElementAtPosition(app, x, y, &hit) == .success, let hit else { return false }
            var owner: pid_t = 0
            guard AXUIElementGetPid(hit, &owner) == .success, owner == pid else { return false }
            func string(_ name: String) -> String? {
                var value: CFTypeRef?
                AXUIElementCopyAttributeValue(hit, name as CFString, &value)
                return value as? String
            }
            var protected: CFTypeRef?
            AXUIElementCopyAttributeValue(hit, "AXProtectedContent" as CFString, &protected)
            guard string("AXSubrole") != "AXSecureTextField", (protected as? Bool) != true else { return false }
            return ["AXStaticText", "AXTextArea", "AXTextField"].contains(string("AXRole") ?? "")
        }.value
    }

    nonisolated private static func readAccessibility(pid: pid_t) -> AccessibleSelection {
        func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
            return value
        }
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root, 0.15)
        guard let focused = attribute(root, "AXFocusedUIElement"), CFGetTypeID(focused) == AXUIElementGetTypeID() else {
            return .unavailable
        }
        var element = focused as! AXUIElement
        for _ in 0..<3 {
            let role = attribute(element, "AXSubrole") as? String ?? ""
            if role == "AXSecureTextField" || (attribute(element, "AXProtectedContent") as? Bool) == true { return .protectedField }
            if let text = attribute(element, "AXSelectedText") as? String, !text.isEmpty { return .text(text) }
            if let raw = attribute(element, "AXSelectedTextRange"), CFGetTypeID(raw) == AXValueGetTypeID() {
                var range = CFRange()
                let value = raw as! AXValue
                if AXValueGetType(value) == .cfRange, AXValueGetValue(value, .cfRange, &range), range.length > 0 {
                    var text: CFTypeRef?
                    if AXUIElementCopyParameterizedAttributeValue(element, "AXStringForRange" as CFString, value, &text) == .success,
                       let text = text as? String, !text.isEmpty { return .text(text) }
                }
            }
            guard let parent = attribute(element, "AXParent"), CFGetTypeID(parent) == AXUIElementGetTypeID() else { break }
            element = parent as! AXUIElement
        }
        return .unavailable
    }
}

@MainActor
enum SelectionPermission {
    static var granted: Bool { AXIsProcessTrusted() }
    static func request() {
        // The SDK imports this immutable C option name as a mutable global; use its documented string value.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    static func refreshServices() {
        NSUpdateDynamicServices()
        for name in ["Read Assist: Word Meaning", "Read Assist: Explain Passage"] {
            NSSetShowsServicesMenuItem(name, true)
        }
    }
}
