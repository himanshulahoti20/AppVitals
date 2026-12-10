import AppVitalsCore
@testable import AppVitalsNetwork
import AppVitalsStorage
import Foundation
import Testing

/// Stands in for the real network behind `AppVitalsURLProtocol`. Echoes a GraphQL-style error.
private final class StubNetwork: URLProtocol, @unchecked Sendable {
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url, let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        ) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(#"{"errors":[{"message":"nope"}],"token":"abc"}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private func text(_ data: Data?) -> String {
    String(bytes: data ?? Data(), encoding: .utf8) ?? ""
}

/// Serialized: capture configuration and throttle are process-wide.
@Suite(.serialized) struct CaptureTests {
    private let store = NetworkTransactionStore(limit: 2)
    private let session = URLSession(configuration: NetworkTracking.sessionConfiguration(from: .ephemeral))

    init() {
        let stub = URLSessionConfiguration.ephemeral
        stub.protocolClasses = [StubNetwork.self]
        AppVitalsURLProtocol.forwardingSession = URLSession(configuration: stub)
        AppVitalsURLProtocol.configure(store: store, configuration: .debug)
        NetworkTracking.throttle = nil
    }

    private func post(_ body: String) async throws -> URLRequest {
        var request = try URLRequest(url: #require(URL(string: "https://example.com/graphql")))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer secret", forHTTPHeaderField: "Authorization")
        request.httpBody = Data(body.utf8)
        return request
    }

    @Test func capturesStreamedBodyAndRedactsIt() async throws {
        let body = #"{"query":"mutation Login { login }","variables":{"password":"hunter2"}}"#
        _ = try await session.data(for: post(body))

        let transaction = try #require(await store.all().first)
        let captured = text(transaction.request.body)
        #expect(captured.contains("mutation Login"))
        #expect(!captured.contains("hunter2"))
        let responseText = text(transaction.response?.body)
        #expect(!responseText.contains("abc"))
        #expect(transaction.request.graphQLOperations.first?.name == "Login")
        #expect(transaction.response?.graphQLErrors == ["nope"])
    }

    @Test func capturesUploadTaskBodies() async throws {
        _ = try await session.upload(for: post(""), from: Data("uploaded".utf8))

        #expect(await text(store.all().first?.request.body) == "uploaded")
    }

    @Test func replayResendsTheUnredactedOriginal() async throws {
        _ = try await session.data(for: post(#"{"password":"hunter2"}"#))
        let first = try #require(await store.all().first)

        #expect(await NetworkTracking.replay(first.id, from: store))

        let replayed = try #require(await store.all().last)
        #expect(replayed.replayOf == first.id)
        let original = await store.replayRequest(for: replayed.id)
        #expect(original?.value(forHTTPHeaderField: "Authorization") == "Bearer secret")
        #expect(original?.httpBody == Data(#"{"password":"hunter2"}"#.utf8))
    }

    @Test func replayOriginalsAreDroppedWithTheirTransactions() async throws {
        for _ in 0 ..< 3 {
            _ = try await session.data(for: post("{}"))
        }
        let oldest = try #require(await store.all().first)
        _ = try await session.data(for: post("{}"))

        #expect(await store.replayRequest(for: oldest.id) == nil)
        #expect(await NetworkTracking.replay(oldest.id, from: store) == false)
    }

    @Test func offlineThrottleFailsTheRequest() async throws {
        NetworkTracking.throttle = .offline
        defer { NetworkTracking.throttle = nil }

        await #expect(throws: URLError.self) { try await session.data(for: post("{}")) }
        #expect(await store.all().first?.errorDescription != nil)
        #expect(await store.all().first?.response == nil)
    }

    @Test func latencyThrottleDelaysTheRequest() async throws {
        NetworkTracking.throttle = NetworkThrottle(name: "test", latency: 0.2)
        defer { NetworkTracking.throttle = nil }

        _ = try await session.data(for: post("{}"))

        #expect(try #require(await store.all().first?.duration) >= 0.2)
    }
}

@Test func webSocketTasksAreNotIntercepted() throws {
    let url = try #require(URL(string: "wss://example.com/socket"))
    let https = try #require(URL(string: "https://example.com/socket"))
    #expect(!AppVitalsURLProtocol.canInit(with: URLSession.shared.webSocketTask(with: url)))
    #expect(AppVitalsURLProtocol.canInit(with: URLSession.shared.dataTask(with: https)))
}

@Test func parsesMultipartAndRedactsSensitiveParts() {
    let body = Data((
        "--XX\r\nContent-Disposition: form-data; name=\"password\"\r\n\r\nhunter2\r\n"
            + "--XX\r\nContent-Disposition: form-data; name=\"file\"; filename=\"a.txt\"\r\n"
            + "Content-Type: text/plain\r\n\r\nhello\r\n--XX--\r\n"
    ).utf8)
    let contentType = "multipart/form-data; boundary=XX"

    let parts = MultipartBody.parse(body, contentType: contentType)
    #expect(parts.map(\.name) == ["password", "file"])
    #expect(parts.last?.fileName == "a.txt")
    #expect(parts.last?.contentType == "text/plain")
    #expect(parts.last?.data == Data("hello".utf8))

    let redacted = RequestRedactor(policy: .productionSafe).redactBody(body, contentType: contentType)
    let redactedText = text(redacted)
    #expect(!redactedText.contains("hunter2"))
    #expect(redactedText.contains("hello"))
}

@Test func redactsFormBodiesAndLeavesCleanJSONUntouched() {
    let redactor = RequestRedactor(policy: .productionSafe)
    let form = redactor.redactBody(Data("user=ana&password=hunter2".utf8), contentType: "application/x-www-form-urlencoded")
    #expect(form == Data("user=ana&password=<redacted>".utf8))

    let json = Data(#"{ "b": 2, "a": 1 }"#.utf8)
    #expect(redactor.redactBody(json, contentType: "application/json") == json)
}

@Test func plainSearchQueryIsNotGraphQL() throws {
    let url = try #require(URL(string: "https://example.com/search"))
    let search = NetworkRequestSnapshot(method: "POST", url: url, body: Data(#"{"query":"shoes"}"#.utf8))
    #expect(search.graphQLOperations.isEmpty)

    let get = try NetworkRequestSnapshot(method: "GET", url: #require(URL(string: "https://example.com/g?query=%7Bme%7D")))
    #expect(get.graphQLOperations.first?.kind == .query)
}

@Test func harExportContainsEntries() throws {
    let url = try #require(URL(string: "https://example.com/a?x=1"))
    let transaction = NetworkTransaction(
        completedAt: Date(),
        request: NetworkRequestSnapshot(method: "GET", url: url),
        response: NetworkResponseSnapshot(statusCode: 200, body: Data("ok".utf8))
    )

    let data = try HARExporter.data(for: [transaction])
    let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let entries = try #require((root["log"] as? [String: Any])?["entries"] as? [[String: Any]])

    let response = try #require(entries.first?["response"] as? [String: Any])
    #expect(response["status"] as? Int == 200)
}

@Test func webSocketStoreBoundsConnectionsAndFrames() async throws {
    let store = WebSocketStore(connectionLimit: 1, frameLimit: 2)
    let url = try #require(URL(string: "wss://example.com"))
    let first = UUID()
    let second = UUID()
    await store.record(WebSocketFrame(direction: .sent, text: "a"), connectionID: first, url: url)
    for text in ["b", "c", "d"] {
        await store.record(WebSocketFrame(direction: .sent, text: text), connectionID: second, url: url)
    }
    await store.close(connectionID: second)

    let connections = await store.all()
    #expect(connections.map(\.id) == [second])
    #expect(connections.first?.frames.map(\.text) == ["c", "d"])
    #expect(connections.first?.isOpen == false)
}
