import Foundation
import ReadAssistCore

/// A deterministic client for local demos and tests.
///
/// The real `LunaClient` sends a request to OpenAI. This client implements the
/// same public protocol but only returns synthetic text, so this example never
/// needs an API key and never makes an HTTP request.
struct FakeExplanationClient: ExplanationClient {
    func explain(
        _ request: ReadingRequest,
        apiKey _: String,
        update: @escaping @Sendable (String) async -> Void
    ) async throws -> String {
        let explanation: String
        switch request.mode {
        case .word:
            let word = request.token?.word ?? "the selected word"
            explanation = "In this context, \(word) describes a deliberate and careful way of reading."
        case .passage:
            explanation = "The passage encourages a patient reading habit: slow down, notice context, and connect each idea to the next."
        }

        // `LunaClient` sends accumulated text to `update`, so the fake mirrors
        // that behavior by delivering each accumulated chunk to the callback.
        var partial = ""
        for chunk in explanation.split(separator: " ", omittingEmptySubsequences: true) {
            try Task.checkCancellation()
            partial += partial.isEmpty ? "" : " "
            partial += chunk
            await update(partial)
        }
        return partial
    }
}

/// The only dependency of this coordinator is the public client protocol.
/// Production code can inject `LunaClient`; tests and previews can inject the
/// deterministic fake above.
struct DemoCoordinator<Client: ExplanationClient> {
    let client: Client

    func run() async throws {
        let source = "A patient reader notices how context shapes meaning."
        let selectedWord = WordToken.tokenize(source).first { $0.word == "patient" }
        let wordRequest = try ReadingRequest(
            source: source,
            mode: .word,
            token: selectedWord
        )
        try await explain(label: "word", request: wordRequest)

        let passageRequest = try ReadingRequest(source: source, mode: .passage)
        try await explain(label: "passage", request: passageRequest)
    }

    private func explain(label: String, request: ReadingRequest) async throws {
        print("\n[\(label)] source: \(request.source)")
        let answer = try await client.explain(request, apiKey: "demo-placeholder", update: { partial in
            print("  stream: \(partial)")
        })
        print("  final:  \(answer)")
    }
}

@main
enum ReadAssistCoreDemo {
    static func main() async throws {
        print("Synthetic fixture demo: no model is called and no API key is needed.")
        try await DemoCoordinator(client: FakeExplanationClient()).run()
    }
}
