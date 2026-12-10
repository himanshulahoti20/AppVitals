import AppVitalsCore
import AppVitalsStorage
import Foundation
import os

public final class AppVitalsURLProtocol: URLProtocol, @unchecked Sendable {
    private static let handledKey = "AppVitalsURLProtocolHandled"
    static let replayKey = "AppVitalsReplayOf"
    private static let context = OSAllocatedUnfairLock(initialState: CaptureContext())
    /// One session shared across all intercepts — avoids the overhead of creating
    /// a new URLSession per request and exhausting file descriptors under load.
    /// Mutable only so tests can stub the network.
    nonisolated(unsafe) static var forwardingSession: URLSession = {
        let config = URLSessionConfiguration.default
        // Do NOT register our URLProtocol here — the handledKey property on
        // forwarded requests is the recursion guard, but a clean config is safer.
        config.protocolClasses = config.protocolClasses?.filter { $0 != AppVitalsURLProtocol.self }
        return URLSession(configuration: config)
    }()

    private var loadTask: Task<Void, Never>?

    public static func configure(
        store: NetworkTransactionStore,
        eventStore: EventStore? = nil,
        configuration: AppVitalsConfiguration
    ) {
        context.withLock {
            $0 = CaptureContext(store: store, eventStore: eventStore, configuration: configuration)
        }
    }

    static var configuration: AppVitalsConfiguration {
        context.withLock { $0.configuration }
    }

    override public static func canInit(with request: URLRequest) -> Bool {
        guard URLProtocol.property(forKey: handledKey, in: request) == nil else { return false }
        return request.url?.scheme?.hasPrefix("http") == true
    }

    /// WebSocket handshakes look like HTTPS requests; forwarding one as a data task would break the socket.
    override public static func canInit(with task: URLSessionTask) -> Bool {
        guard !(task is URLSessionWebSocketTask), let request = task.currentRequest else { return false }
        return canInit(with: request)
    }

    override public static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override public func startLoading() {
        loadTask = Task { await load() }
    }

    override public func stopLoading() {
        loadTask?.cancel()
        loadTask = nil
    }

    private func load() async {
        let startedAt = Date()
        let capture = Self.context.withLock { $0 }
        let isCapturing = capture.configuration.isEnabled && capture.configuration.isNetworkTrackingEnabled

        var outgoing = request
        var data = Data()
        var response: URLResponse?
        var failure: (any Error)?

        do {
            // URLSession hands protocols the body as a stream; materialise it so it can be recorded and re-sent.
            // ponytail: buffers the whole upload in memory; tee the stream if large uploads matter.
            if let body = try Self.readBody(of: request) {
                outgoing.httpBodyStream = nil
                outgoing.httpBody = body
            }
            (data, response) = try await Self.forward(outgoing, throttle: isCapturing ? NetworkTracking.throttle : nil)
        } catch {
            failure = error
        }

        // Recorded before delivery, so the transaction is in the store by the time the caller resumes.
        if isCapturing {
            let redactor = RequestRedactor(policy: capture.configuration.redactionPolicy)
            let maxBytes = capture.configuration.limits.maxBodyBytes
            if let snapshot = redactor.redact(outgoing, maxBodyBytes: maxBytes) {
                let replayOf = URLProtocol.property(forKey: Self.replayKey, in: request) as? String
                let transaction = NetworkTransaction(
                    startedAt: startedAt,
                    completedAt: Date(),
                    request: snapshot,
                    response: (response as? HTTPURLResponse).map { redactor.redact(response: $0, body: data, maxBodyBytes: maxBytes) },
                    errorDescription: failure?.localizedDescription,
                    replayOf: replayOf.flatMap(UUID.init(uuidString:))
                )
                await Self.record(transaction, original: outgoing, capture: capture)
            }
        }

        guard !Task.isCancelled else { return }
        if let failure {
            client?.urlProtocol(self, didFailWithError: failure)
            return
        }
        if let response {
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        }
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    private static func forward(_ request: URLRequest, throttle: NetworkThrottle?) async throws -> (Data, URLResponse) {
        guard let marked = (request as NSURLRequest).mutableCopy() as? NSMutableURLRequest else {
            throw URLError(.badURL)
        }
        URLProtocol.setProperty(true, forKey: handledKey, in: marked)
        let forwarded = marked as URLRequest

        guard let throttle else { return try await forwardingSession.data(for: forwarded) }
        try await Task.sleep(for: .seconds(throttle.latency))
        if throttle.isOffline { throw URLError(.notConnectedToInternet) }
        if Double.random(in: 0 ..< 1) < throttle.failureRate { throw URLError(.networkConnectionLost) }
        let result = try await forwardingSession.data(for: forwarded)
        try await Task.sleep(for: .seconds(throttle.transferDelay(bytes: (request.httpBody?.count ?? 0) + result.0.count)))
        return result
    }

    private static func readBody(of request: URLRequest) throws -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var body = Data()
        var buffer = [UInt8](repeating: 0, count: 65536)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count < 0 { throw stream.streamError ?? URLError(.requestBodyStreamExhausted) }
            if count == 0 { return body }
            body.append(buffer, count: count)
        }
    }

    private static func record(_ transaction: NetworkTransaction, original: URLRequest, capture: CaptureContext) async {
        guard let store = capture.store else { return }
        let configuration = capture.configuration
        await store.append(transaction, replayRequest: configuration.isRequestReplayEnabled ? original : nil)

        let threshold = configuration.slowRequestThreshold
        if let eventStore = capture.eventStore, threshold > 0, let duration = transaction.duration, duration > threshold {
            await eventStore.append(AppVitalsEvent(
                category: .performance,
                level: .warning,
                message: String(
                    format: "Slow request: %@ %.2fs",
                    transaction.request.url.absoluteString,
                    duration
                ),
                metadata: [
                    "method": transaction.request.method,
                    "url": transaction.request.url.absoluteString,
                    "duration_s": String(format: "%.3f", duration),
                    "threshold_s": String(threshold),
                    "status": transaction.response.map { "\($0.statusCode)" } ?? "—",
                ]
            ))
        }
    }
}

private struct CaptureContext {
    var store: NetworkTransactionStore?
    var eventStore: EventStore?
    var configuration: AppVitalsConfiguration = .production
}
