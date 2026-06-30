import Foundation
import WisprFlowCore

/// Stub URLProtocol that returns canned responses, so the GroqClient networking
/// path (request → status check → parse) is exercised without real sockets.
final class MockURLProtocol: URLProtocol {
    static var handler: ((URLRequest) -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = MockURLProtocol.handler else {
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        let (response, data) = handler(request)
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private func http(_ url: URL, _ status: Int) -> HTTPURLResponse {
    HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
}

func testGroqClientNetwork(_ c: Check) async {
    c.group("groq client (mocked network)")

    let cfg = URLSessionConfiguration.ephemeral
    cfg.protocolClasses = [MockURLProtocol.self]
    let session = URLSession(configuration: cfg)
    let client = GroqClient(config: Config(groqApiKey: "k"), session: session)

    // Happy path: transcription then cleanup.
    MockURLProtocol.handler = { req in
        let url = req.url!
        if url.absoluteString.contains("transcriptions") {
            return (http(url, 200), Data(#"{"text":"um hello"}"#.utf8))
        }
        return (http(url, 200), Data(#"{"choices":[{"message":{"content":"Hello."}}]}"#.utf8))
    }
    if let raw = try? await client.transcribe(wavData: Data(count: 8000)) {
        c.equal(raw, "um hello")
    } else { c.isTrue(false, "transcribe should succeed") }
    if let cleaned = try? await client.cleanup("um hello") {
        c.equal(cleaned, "Hello.")
    } else { c.isTrue(false, "cleanup should succeed") }

    // Non-2xx surfaces as GroqError.httpError.
    MockURLProtocol.handler = { req in (http(req.url!, 401), Data()) }
    do {
        _ = try await client.transcribe(wavData: Data(count: 8000))
        c.isTrue(false, "401 should throw")
    } catch {
        c.equal(error as? GroqError, GroqError.httpError(401))
    }
}
