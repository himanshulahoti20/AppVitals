import AppVitalsCore
import Foundation

public struct RequestRedactor: Sendable {
    private static let placeholder = "<redacted>"
    private let policy: RedactionPolicy

    public init(policy: RedactionPolicy) {
        self.policy = policy
    }

    public func redact(_ request: URLRequest, maxBodyBytes: Int) -> NetworkRequestSnapshot? {
        guard let originalURL = request.url else { return nil }
        let headers = redactHeaders(request.allHTTPHeaderFields ?? [:])
        // Redact before truncating: a cut-off JSON body can no longer be parsed.
        let body = redactBody(request.httpBody, contentType: request.value(forHTTPHeaderField: "Content-Type"))
        return NetworkRequestSnapshot(
            method: request.httpMethod ?? "GET",
            url: redact(originalURL),
            headers: headers,
            body: NetworkBodyFormatter.limited(body, maxBytes: maxBodyBytes),
            bodyByteCount: body?.count
        )
    }

    public func redact(response: HTTPURLResponse, body: Data?, maxBodyBytes: Int) -> NetworkResponseSnapshot {
        let body = redactBody(body, contentType: response.value(forHTTPHeaderField: "Content-Type"))
        return NetworkResponseSnapshot(
            statusCode: response.statusCode,
            headers: redactHeaders(response.allHeaderFields.reduce(into: [:]) { result, pair in
                if let key = pair.key as? String {
                    result[key] = "\(pair.value)"
                }
            }),
            body: NetworkBodyFormatter.limited(body, maxBytes: maxBodyBytes)
        )
    }

    public func redact(_ url: URL) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems
        else {
            return url
        }

        components.queryItems = items.map { item in
            policy.redactedQueryItemNames.contains(item.name.lowercased())
                ? URLQueryItem(name: item.name, value: Self.placeholder)
                : item
        }
        return components.url ?? url
    }

    /// Hides sensitive fields in JSON, form-encoded, and multipart bodies. Other bodies are returned unchanged.
    /// ponytail: matches field names only; inline literals inside a GraphQL query string are not rewritten.
    public func redactBody(_ body: Data?, contentType: String?) -> Data? {
        guard let body, !body.isEmpty, !policy.redactedBodyFieldNames.isEmpty else { return body }
        let type = contentType?.lowercased() ?? ""

        if type.hasPrefix("multipart/") {
            var result = Data(body)
            for part in MultipartBody.parse(body, contentType: contentType).reversed() where isSensitive(part.name) {
                result.replaceSubrange(part.range, with: Data(Self.placeholder.utf8))
            }
            return result
        }
        if type.contains("x-www-form-urlencoded") {
            guard let form = String(bytes: body, encoding: .utf8) else { return body }
            let pairs = form.split(separator: "&", omittingEmptySubsequences: false)
            let redacted = pairs.map { pair -> String in
                let name = String(pair.prefix { $0 != "=" })
                return isSensitive(name.removingPercentEncoding ?? name) ? "\(name)=\(Self.placeholder)" : String(pair)
            }
            return Data(redacted.joined(separator: "&").utf8)
        }
        guard let json = try? JSONSerialization.jsonObject(with: body) else { return body }
        var changed = false
        let redacted = redactJSON(json, changed: &changed)
        // Untouched bodies keep their original bytes and formatting.
        guard changed else { return body }
        return (try? JSONSerialization.data(withJSONObject: redacted, options: [.sortedKeys])) ?? Data(Self.placeholder.utf8)
    }

    private func redactJSON(_ value: Any, changed: inout Bool) -> Any {
        if let object = value as? [String: Any] {
            var result: [String: Any] = [:]
            for (key, child) in object {
                if isSensitive(key), !(child is NSNull) {
                    result[key] = Self.placeholder
                    changed = true
                } else {
                    result[key] = redactJSON(child, changed: &changed)
                }
            }
            return result
        }
        if let array = value as? [Any] {
            return array.map { redactJSON($0, changed: &changed) }
        }
        return value
    }

    private func isSensitive(_ name: String) -> Bool {
        policy.redactedBodyFieldNames.contains(name.lowercased())
    }

    private func redactHeaders(_ headers: [String: String]) -> [String: String] {
        headers.reduce(into: [:]) { result, pair in
            result[pair.key] = policy.redactedHeaderNames.contains(pair.key.lowercased()) ? Self.placeholder : pair.value
        }
    }
}
