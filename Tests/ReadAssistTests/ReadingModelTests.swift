import Foundation
import Testing
import ReadAssistCore
@testable import ReadAssist

private actor TestClient: ExplanationClient {
    private(set) var requests: [ReadingRequest] = []
    var calls: Int { requests.count }
    func explain(_ request: ReadingRequest, apiKey: String,
                 update: @escaping @Sendable (String) async -> Void) async throws -> String {
        requests.append(request)
        // Ignore cancellation deliberately: a late provider callback must not corrupt the next result.
        try? await Task.sleep(for: .milliseconds(request.token?.word == "first" ? 80 : 10))
        let result = request.token?.word ?? request.source
        await update(result)
        return result
    }
}
@MainActor
struct ReadingModelTests {
    private func awaitCompletion(_ model: ReadingModel) async throws {
        for _ in 0..<200 {
            if model.complete { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(model.complete, "The fixture request should complete")
    }

    @Test func loadingDoesNotSendAndMissingConsentBlocks() async throws {
        let client = TestClient()
        var keyReads = 0
        let model = ReadingModel(client: client, readKey: { keyReads += 1; return "test-placeholder" }, cloudAllowed: { false })
        model.load("some passage")
        #expect(model.mode == .passage)
        #expect(model.selected == nil)
        #expect(await client.calls == 0)
        model.explainSelection("some passage")
        #expect(model.error == ReadingError.cloudDisabled.localizedDescription)
        #expect(await client.calls == 0)
        #expect(keyReads == 0)
    }
    @Test func keyIsRequiredBeforeSending() async {
        let client = TestClient()
        let model = ReadingModel(client: client, readKey: { "" }, cloudAllowed: { true })
        model.explainSelection("some passage")
        #expect(model.error == ReadingError.missingKey.localizedDescription)
        #expect(await client.calls == 0)
    }
    @Test func newSelectionRejectsLateResults() async throws {
        let model = ReadingModel(client: TestClient(), readKey: { "test-placeholder" }, cloudAllowed: { true })
        model.explainSelection("first")
        try await Task.sleep(for: .milliseconds(10))
        model.explainSelection("a new passage")
        try await Task.sleep(for: .milliseconds(150))
        #expect(model.mode == .passage)
        #expect(model.selected == nil)
        #expect(model.answer == "a new passage")
        #expect(model.complete)
        #expect(!model.busy)
        model.explainSelection("second")
        try await awaitCompletion(model)
        #expect(model.mode == .word)
        #expect(model.selected?.word == "second")
        #expect(model.answer == "second")
    }
    @Test func clearingAndEditingCancelAndEraseResults() async throws {
        let model = ReadingModel(client: TestClient(), readKey: { "test-placeholder" }, cloudAllowed: { true })
        model.explainSelection("first")
        await Task.yield()
        model.clear()
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.source.isEmpty)
        #expect(model.answer.isEmpty)
        #expect(model.selected == nil)
        #expect(!model.busy)
        model.explainSelection("some passage")
        await Task.yield()
        model.source = "edited passage"
        try await Task.sleep(for: .milliseconds(30))
        #expect(model.answer.isEmpty)
        #expect(!model.complete)
    }
    @Test func stopPreventsLateCompletion() async throws {
        let model = ReadingModel(client: TestClient(), readKey: { "test-placeholder" }, cloudAllowed: { true })
        model.explainSelection("first")
        await Task.yield()
        model.stop()
        try await Task.sleep(for: .milliseconds(100))
        #expect(!model.busy)
        #expect(!model.complete)
        #expect(model.answer.isEmpty)
        #expect(model.error?.contains("Stopped") == true)
    }

    @Test(arguments: ["countenance", "  “countenance,”\n", "well-being", "café", "don't"])
    func aSingleWordStartsExactlyOneWordRequest(_ text: String) async throws {
        let client = TestClient()
        let model = ReadingModel(client: client, readKey: { "test-placeholder" }, cloudAllowed: { true })
        model.explainSelection(text)
        #expect(model.mode == .word)
        #expect(model.busy)
        #expect(!model.editing)
        try await awaitCompletion(model)
        let requests = await client.requests
        #expect(requests.count == 1)
        let request = try #require(requests.first)
        #expect(request.mode == .word)
        #expect(request.source == text.trimmingCharacters(in: .whitespacesAndNewlines))
        #expect(request.token == WordToken.tokenize(request.source).first)
        #expect(!request.detailed)
    }

    @Test(arguments: ["some passage", "She would not countenance the proposal.", "A first paragraph.\n\nAnother paragraph."])
    func multipleWordsStartExactlyOnePassageRequest(_ text: String) async throws {
        let client = TestClient()
        let model = ReadingModel(client: client, readKey: { "test-placeholder" }, cloudAllowed: { true })
        model.explainSelection(text)
        #expect(model.mode == .passage)
        #expect(model.selected == nil)
        #expect(model.busy)
        #expect(!model.editing)
        try await awaitCompletion(model)
        let requests = await client.requests
        #expect(requests.count == 1)
        let request = try #require(requests.first)
        #expect(request.mode == .passage)
        #expect(request.source == text)
        #expect(request.token == nil)
    }

    @Test func sameWordCanBeExplainedAgain() async throws {
        let client = TestClient()
        let model = ReadingModel(client: client, readKey: { "test-placeholder" }, cloudAllowed: { true })
        for _ in 0..<2 {
            model.explainSelection("again")
            try await awaitCompletion(model)
            #expect(model.selected?.word == "again")
            #expect(model.answer == "again")
        }
        #expect(await client.calls == 2)
    }

    @Test func previewAndEditingInferModeButWaitForExplain() async throws {
        let client = TestClient()
        let model = ReadingModel(client: client, readKey: { "test-placeholder" }, cloudAllowed: { true })
        model.load("word")
        #expect(model.mode == .word)
        model.source = "  an edited passage  "
        #expect(model.mode == .passage)
        #expect(model.selected == nil)
        #expect(await client.calls == 0)
        model.useText()
        try await awaitCompletion(model)
        #expect(model.answer == "an edited passage")
        model.load("newword")
        #expect(model.mode == .word)
        #expect(model.answer.isEmpty)
        #expect(await client.calls == 1)
        model.useText()
        try await awaitCompletion(model)
        let requests = await client.requests
        #expect(requests.map(\.mode) == [.passage, .word])
        #expect(requests.last?.token?.word == "newword")
    }

    @Test(arguments: ["", " \n\t", "...", String(repeating: "a", count: 12_001), String(repeating: "界", count: 8_001)])
    func invalidSelectionsNeverReadCredentialsOrSend(_ text: String) async {
        let client = TestClient()
        var keyReads = 0
        let model = ReadingModel(client: client, readKey: { keyReads += 1; return "test-placeholder" }, cloudAllowed: { true })
        model.explainSelection(text)
        #expect(model.error != nil)
        #expect(!model.busy)
        #expect(keyReads == 0)
        #expect(await client.calls == 0)
    }

    @Test(arguments: ["countenance", "She would not countenance the proposal."])
    func moreRetainsAutomaticRequestKind(_ text: String) async throws {
        let client = TestClient()
        let model = ReadingModel(client: client, readKey: { "test-placeholder" }, cloudAllowed: { true })
        model.explainSelection(text)
        try await awaitCompletion(model)
        model.explain(more: true)
        try await awaitCompletion(model)
        let requests = await client.requests
        #expect(requests.count == 2)
        #expect(requests[1].mode == requests[0].mode)
        #expect(requests[1].token == requests[0].token)
        #expect(requests[1].source == requests[0].source)
        #expect(requests[1].detailed)
    }
}
