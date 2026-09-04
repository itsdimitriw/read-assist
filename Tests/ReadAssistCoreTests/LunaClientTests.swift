import Foundation
import Testing
@testable import ReadAssistCore

private final class StubState: @unchecked Sendable {
    private let lock = NSLock()
    private var status = 200
    private var body = ""
    private var request: URLRequest?
    private var holdOpen = false
    private var stopped = false
    func set(status: Int = 200, body: String, holdOpen: Bool = false) {
        lock.withLock {
            self.status = status; self.body = body; self.request = nil
            self.holdOpen = holdOpen; self.stopped = false
        }
    }
    func respond(to request: URLRequest) -> (Int, Data, Bool) {
        lock.withLock { self.request = request; return (status, Data(body.utf8), holdOpen) }
    }
    func lastRequest() -> URLRequest? { lock.withLock { request } }
    func stop() { lock.withLock { stopped = true } }
    func wasStopped() -> Bool { lock.withLock { stopped } }
}
private final class StubProtocol: URLProtocol, @unchecked Sendable {
    static let state = StubState()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let (status, data, holdOpen) = Self.state.respond(to: request)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "text/event-stream"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        if !holdOpen { client?.urlProtocolDidFinishLoading(self) }
    }
    override func stopLoading() { Self.state.stop() }
}
@Suite(.serialized)
struct LunaClientTests {
    func client() -> LunaClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        return LunaClient(session: URLSession(configuration: config))
    }
    @Test func transportStreamsAgainstFixedEndpoint() async throws {
        StubProtocol.state.set(body: "data: {\"type\":\"response.output_text.delta\",\"delta\":\"To tolerate.\"}\n\ndata: {\"type\":\"response.completed\",\"response\":{\"status\":\"completed\",\"output\":[]}}\n\n")
        let request = try ReadingRequest(source: "Some passage.", mode: .passage)
        let result = try await client().explain(request, apiKey: "test-placeholder") { _ in }
        #expect(result == "To tolerate.")
        let sent = try #require(StubProtocol.state.lastRequest())
        #expect(sent.url?.absoluteString == "https://api.openai.com/v1/responses")
        #expect(sent.httpMethod == "POST")
        #expect(sent.value(forHTTPHeaderField: "Authorization") == "Bearer test-placeholder")
    }
    @Test(arguments: [401, 403, 429, 503])
    func mapsHTTPFailures(_ status: Int) async throws {
        StubProtocol.state.set(status: status, body: "Never display raw provider errors containing private text")
        let request = try ReadingRequest(source: "Some passage.", mode: .passage)
        let expected: ReadingError = status == 401 || status == 403 ? .unauthorized : status == 429 ? .rateLimited : .server(status)
        await #expect(throws: expected) { try await client().explain(request, apiKey: "test-placeholder") { _ in } }
    }
    @Test func rejectsEOFWithoutCompletedEvent() async throws {
        StubProtocol.state.set(body: "data: {\"type\":\"response.output_text.delta\",\"delta\":\"Partial\"}\n\n")
        let request = try ReadingRequest(source: "Some passage.", mode: .passage)
        await #expect(throws: ReadingError.interrupted) { try await client().explain(request, apiKey: "test-placeholder") { _ in } }
    }
    @Test func cancellationStopsTheUnderlyingConnection() async throws {
        StubProtocol.state.set(body: "data: {\"type\":\"response.output_text.delta\",\"delta\":\"Partial\"}\n\n", holdOpen: true)
        let request = try ReadingRequest(source: "Some passage.", mode: .passage)
        let connection = client()
        let task = Task { try await connection.explain(request, apiKey: "test-placeholder") { _ in } }
        for _ in 0..<100 {
            if StubProtocol.state.lastRequest() != nil { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        try await Task.sleep(for: .milliseconds(20))
        task.cancel()
        for _ in 0..<100 {
            if StubProtocol.state.wasStopped() { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(StubProtocol.state.wasStopped())
    }
}
