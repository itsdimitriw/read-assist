import Foundation

/// Consumes OpenAI's one-JSON-object-per-data-line SSE format. Never treats EOF as success.
public struct ResponseStream: Sendable {
    public private(set) var text = ""
    public private(set) var completed = false
    public init() {}

    @discardableResult
    public mutating func consume(_ line: String) throws -> Bool {
        guard !completed, line.hasPrefix("data:") else { return false }
        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        guard payload != "[DONE]" else { return false }
        guard let object = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any],
              let type = object["type"] as? String else { throw ReadingError.invalidResponse }
        switch type {
        case "response.output_text.delta":
            guard let delta = object["delta"] as? String else { throw ReadingError.invalidResponse }
            text += delta
            guard text.utf8.count <= 64_000 else { throw ReadingError.invalidResponse }
            return !delta.isEmpty
        case "response.refusal.delta", "response.refusal.done": throw ReadingError.refused
        case "error", "response.failed": throw ReadingError.invalidResponse
        case "response.incomplete": throw ReadingError.outputLimit
        case "response.completed":
            guard let response = object["response"] as? [String: Any],
                  response["status"] as? String == "completed" else { throw ReadingError.invalidResponse }
            let content = (response["output"] as? [[String: Any]] ?? [])
                .flatMap { $0["content"] as? [[String: Any]] ?? [] }
            if content.contains(where: { $0["type"] as? String == "refusal" }) { throw ReadingError.refused }
            if text.isEmpty {
                text = content.filter { $0["type"] as? String == "output_text" }
                    .compactMap { $0["text"] as? String }.joined()
            }
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  text.utf8.count <= 64_000 else { throw ReadingError.invalidResponse }
            completed = true
            return true
        default: return false
        }
    }

    public func finish() throws -> String {
        guard completed else { throw ReadingError.interrupted }
        return text
    }
}
