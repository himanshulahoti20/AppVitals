import AppVitalsCore
import Foundation

/// Exports transactions as HAR 1.2, readable by Charles, Proxyman, and browser dev tools.
public enum HARExporter {
    public static func data(for transactions: [NetworkTransaction]) throws -> Data {
        let log: [String: Any] = [
            "version": "1.2",
            "creator": ["name": "AppVitals", "version": "1.5.0"],
            "entries": transactions.map(entry),
        ]
        return try JSONSerialization.data(withJSONObject: ["log": log], options: [.prettyPrinted, .sortedKeys])
    }

    private static func entry(_ transaction: NetworkTransaction) -> [String: Any] {
        let milliseconds = (transaction.duration ?? 0) * 1000
        var entry: [String: Any] = [
            "startedDateTime": transaction.startedAt.ISO8601Format(.iso8601(timeZone: .gmt, includingFractionalSeconds: true)),
            "time": milliseconds,
            "request": request(transaction.request),
            "response": response(transaction.response),
            "cache": [String: Any](),
            "timings": ["send": 0, "wait": milliseconds, "receive": 0],
        ]
        entry["comment"] = transaction.errorDescription
        return entry
    }

    private static func request(_ request: NetworkRequestSnapshot) -> [String: Any] {
        let query = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        var result: [String: Any] = [
            "method": request.method,
            "url": request.url.absoluteString,
            "httpVersion": "HTTP/1.1",
            "cookies": [Any](),
            "headers": pairs(request.headers),
            "queryString": query.map { ["name": $0.name, "value": $0.value ?? ""] },
            "headersSize": -1,
            "bodySize": request.bodyByteCount ?? request.body?.count ?? 0,
        ]
        if let body = request.body, let text = String(data: body, encoding: .utf8) {
            result["postData"] = ["mimeType": request.header("Content-Type") ?? "", "text": text]
        }
        return result
    }

    private static func response(_ response: NetworkResponseSnapshot?) -> [String: Any] {
        let body = response?.body ?? Data()
        var content: [String: Any] = [
            "size": body.count,
            "mimeType": response?.header("Content-Type") ?? "",
        ]
        if let text = String(data: body, encoding: .utf8) {
            content["text"] = text
        } else {
            content["text"] = body.base64EncodedString()
            content["encoding"] = "base64"
        }
        return [
            "status": response?.statusCode ?? 0,
            "statusText": response.map { HTTPURLResponse.localizedString(forStatusCode: $0.statusCode) } ?? "",
            "httpVersion": "HTTP/1.1",
            "cookies": [Any](),
            "headers": pairs(response?.headers ?? [:]),
            "content": content,
            "redirectURL": "",
            "headersSize": -1,
            "bodySize": body.count,
        ]
    }

    private static func pairs(_ headers: [String: String]) -> [[String: String]] {
        headers.sorted { $0.key < $1.key }.map { ["name": $0.key, "value": $0.value] }
    }
}
