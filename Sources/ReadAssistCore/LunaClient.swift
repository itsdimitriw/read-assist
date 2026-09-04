import Foundation

public protocol ExplanationClient: Sendable {
    func explain(_ request: ReadingRequest, apiKey: String,
                 update: @escaping @Sendable (String) async -> Void) async throws -> String
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

public struct LunaClient: ExplanationClient {
    private let session: URLSession
    public init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 60
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
    }

    // Injection is for isolated transport tests; the production endpoint cannot be configured.
    public init(session: URLSession) { self.session = session }

    public func explain(_ request: ReadingRequest, apiKey: String,
                        update: @escaping @Sendable (String) async -> Void) async throws -> String {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw ReadingError.missingKey }
        try Task.checkCancellation()
        var http = URLRequest(url: URL(string: "https://api.openai.com/v1/responses")!)
        http.httpMethod = "POST"
        http.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        http.setValue("application/json", forHTTPHeaderField: "Content-Type")
        http.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        http.httpBody = try request.payload()
        let (bytes, response) = try await session.bytes(for: http)
        defer { bytes.task.cancel() }
        guard let response = response as? HTTPURLResponse else { throw ReadingError.invalidResponse }
        switch response.statusCode {
        case 200: break
        case 401, 403: throw ReadingError.unauthorized
        case 429: throw ReadingError.rateLimited
        default: throw ReadingError.server(response.statusCode)
        }
        guard response.mimeType == "text/event-stream" else { throw ReadingError.invalidResponse }
        var stream = ResponseStream()
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard line.utf8.count <= 128_000 else { throw ReadingError.invalidResponse }
            if try stream.consume(line) { await update(stream.text) }
            if stream.completed { break }
        }
        try Task.checkCancellation()
        return try stream.finish()
    }
}
