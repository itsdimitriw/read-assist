import Foundation
import Testing
@testable import ReadAssistCore

struct CoreTests {
    @Test func tokenizationPreservesUnicodeAndExactOccurrence() throws {
        let source = "‘Café’ — countenance, then countenance. well-being don't"
        let tokens = WordToken.tokenize(source)
        #expect(tokens.map(\.word) == ["Café", "countenance", "then", "countenance", "well-being", "don't"])
        #expect(tokens[1].id != tokens[3].id)
        for token in tokens { #expect((source as NSString).substring(with: token.range) == token.word) }
        let request = try ReadingRequest(source: source, mode: .word, token: tokens[3])
        let body = try #require(JSONSerialization.jsonObject(with: request.payload()) as? [String: Any])
        let input = try #require(body["input"] as? String)
        let context = try #require(JSONSerialization.jsonObject(with: Data(input.utf8)) as? [String: String])
        #expect(context["selected_word"] == "countenance")
        #expect(context["text_before"] == "‘Café’ — countenance, then ")
        #expect(context["text_after"] == ". well-being don't")
    }
    @Test func payloadIsStatelessAndUsesApprovedModel() throws {
        let request = try ReadingRequest(source: "Some passage.", mode: .passage)
        let object = try #require(JSONSerialization.jsonObject(with: request.payload()) as? [String: Any])
        #expect(object["model"] as? String == "gpt-5.6-luna")
        #expect((object["reasoning"] as? [String: String])?["effort"] == "none")
        #expect(object["store"] as? Bool == false)
        #expect(object["stream"] as? Bool == true)
        #expect(object["tools"] == nil)
        #expect(object["previous_response_id"] == nil)
        #expect(object["max_output_tokens"] as? Int == 350)
        let more = try ReadingRequest(source: request.source, mode: .passage, detailed: true)
        let expanded = try #require(JSONSerialization.jsonObject(with: more.payload()) as? [String: Any])
        #expect(expanded["max_output_tokens"] as? Int == 900)
    }
    @Test func rejectsEmptyOversizedAndStaleSelections() throws {
        #expect(throws: ReadingError.emptyText) { try ReadingRequest(source: " \n", mode: .passage) }
        #expect(throws: ReadingError.tooLong) { try ReadingRequest(source: String(repeating: "x", count: 12_001), mode: .passage) }
        #expect(throws: ReadingError.tooLong) { try ReadingRequest(source: String(repeating: "🌏", count: 6_001), mode: .passage) }
        let token = try #require(WordToken.tokenize("old passage").first)
        #expect(throws: ReadingError.invalidWord) { try ReadingRequest(source: "new passage", mode: .word, token: token) }
        #expect(throws: ReadingError.invalidWord) { try ReadingRequest(source: "some text", mode: .word) }
        #expect(WordToken.tokenize("… — !!!").isEmpty)
    }
    @Test func streamRequiresExplicitCompletion() throws {
        var stream = ResponseStream()
        #expect(try stream.consume("event: response.output_text.delta") == false)
        try stream.consume(#"data: {"type":"response.output_text.delta","delta":"Café "}"#)
        try stream.consume(#"data: {"type":"response.output_text.delta","delta":"means café."}"#)
        #expect(stream.text == "Café means café.")
        #expect(throws: ReadingError.interrupted) { try stream.finish() }
        try stream.consume(#"data: {"type":"response.completed","response":{"status":"completed","output":[]}}"#)
        #expect(try stream.finish() == "Café means café.")
    }
    @Test func supportsCompletionWithNoDeltas() throws {
        var stream = ResponseStream()
        try stream.consume(#"data: {"type":"response.completed","response":{"status":"completed","output":[{"content":[{"type":"output_text","text":"A meaning."}]}]}}"#)
        #expect(try stream.finish() == "A meaning.")
    }
    @Test func rejectsRefusedMalformedTruncatedAndEmptyResponses() throws {
        var stream = ResponseStream()
        #expect(throws: ReadingError.invalidResponse) { try stream.consume("data: not json") }
        #expect(throws: ReadingError.refused) { try stream.consume(#"data: {"type":"response.refusal.delta","delta":"No"}"#) }
        #expect(throws: ReadingError.outputLimit) { try stream.consume(#"data: {"type":"response.incomplete"}"#) }
        #expect(throws: ReadingError.invalidResponse) { try stream.consume(#"data: {"type":"response.failed"}"#) }
        #expect(throws: ReadingError.invalidResponse) { try stream.consume(#"data: {"type":"response.completed","response":{"status":"completed","output":[]}}"#) }
        try stream.consume("data: [DONE]")
        #expect(throws: ReadingError.interrupted) { try stream.finish() }
    }
}
