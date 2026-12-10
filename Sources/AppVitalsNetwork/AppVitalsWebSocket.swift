import AppVitalsCore
import AppVitalsStorage
import Foundation

/// A `URLSessionWebSocketTask` that logs its traffic. `URLProtocol` cannot see WebSockets,
/// so connections must be opened through this type to appear in the console.
public final class AppVitalsWebSocket: Sendable {
    public let id = UUID()
    public let task: URLSessionWebSocketTask
    private let url: URL
    private let store: WebSocketStore

    public init(url: URL, store: WebSocketStore, session: URLSession = .shared) {
        self.url = url
        self.store = store
        task = session.webSocketTask(with: url)
    }

    public func resume() async {
        task.resume()
        await record(.system, "Opened")
    }

    public func send(_ message: URLSessionWebSocketTask.Message) async throws {
        await record(.sent, message)
        do {
            try await task.send(message)
        } catch {
            await record(.system, "Send failed: \(error.localizedDescription)")
            throw error
        }
    }

    @discardableResult
    public func receive() async throws -> URLSessionWebSocketTask.Message {
        do {
            let message = try await task.receive()
            await record(.received, message)
            return message
        } catch {
            await record(.system, "Receive failed: \(error.localizedDescription)")
            await store.close(connectionID: id)
            throw error
        }
    }

    public func close(code: URLSessionWebSocketTask.CloseCode = .normalClosure, reason: Data? = nil) async {
        task.cancel(with: code, reason: reason)
        await record(.system, "Closed (\(code.rawValue))")
        await store.close(connectionID: id)
    }

    private func record(_ direction: WebSocketFrame.Direction, _ message: URLSessionWebSocketTask.Message) async {
        switch message {
        case let .string(text):
            await record(direction, text, byteCount: text.utf8.count)
        case let .data(data):
            await record(direction, String(data: data, encoding: .utf8) ?? "<\(data.count) bytes binary>", byteCount: data.count)
        @unknown default:
            await record(direction, "<unsupported message>")
        }
    }

    private func record(_ direction: WebSocketFrame.Direction, _ text: String, byteCount: Int? = nil) async {
        let configuration = AppVitalsURLProtocol.configuration
        guard configuration.isEnabled, configuration.isNetworkTrackingEnabled else { return }
        let redactor = RequestRedactor(policy: configuration.redactionPolicy)
        let redacted = redactor.redactBody(Data(text.utf8), contentType: nil) ?? Data()
        let limited = NetworkBodyFormatter.limited(redacted, maxBytes: configuration.limits.maxBodyBytes) ?? Data()
        // Lossy on purpose: the byte limit can cut a character in half.
        // swiftlint:disable:next optional_data_string_conversion
        let captured = String(decoding: limited, as: UTF8.self)
        await store.record(
            WebSocketFrame(direction: direction, text: captured, byteCount: byteCount),
            connectionID: id,
            url: redactor.redact(url)
        )
    }
}
