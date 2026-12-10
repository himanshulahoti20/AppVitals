import Foundation

/// One GraphQL operation carried by a request. Batched requests carry several.
public struct GraphQLOperation: Equatable, Sendable {
    public enum Kind: String, Sendable {
        case query, mutation, subscription
    }

    public var kind: Kind
    public var name: String?
    /// Empty for persisted queries, which send only a hash.
    public var query: String
    /// Pretty-printed JSON.
    public var variables: String?

    public var displayName: String {
        name ?? "anonymous"
    }
}

public extension NetworkRequestSnapshot {
    /// GraphQL operations in this request, or an empty array for non-GraphQL traffic.
    var graphQLOperations: [GraphQLOperation] {
        if let body, !body.isEmpty {
            guard let json = try? JSONSerialization.jsonObject(with: body) else { return [] }
            let objects = (json as? [[String: Any]]) ?? (json as? [String: Any]).map { [$0] } ?? []
            return objects.compactMap(Self.operation(from:))
        }
        guard let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return [] }
        var object: [String: Any] = [:]
        for item in items {
            guard let value = item.value else { continue }
            if item.name == "variables" || item.name == "extensions" {
                object[item.name] = try? JSONSerialization.jsonObject(with: Data(value.utf8))
            } else {
                object[item.name] = value
            }
        }
        return Self.operation(from: object).map { [$0] } ?? []
    }

    private static func operation(from object: [String: Any]) -> GraphQLOperation? {
        let query = (object["query"] as? String) ?? ""
        let isPersisted = (object["extensions"] as? [String: Any])?["persistedQuery"] != nil
        // Skip leading comments, then require GraphQL syntax so `{"query": "shoes"}` is not a match.
        let source = query
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.hasPrefix("#") }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let starts = ["{", "query", "mutation", "subscription", "fragment"]
        guard isPersisted || (source.contains("{") && starts.contains(where: source.hasPrefix)) else { return nil }

        let header = source.prefix { $0 != "{" && $0 != "(" }
        let words = header.split(whereSeparator: \.isWhitespace).map(String.init)
        let kind = words.first.flatMap(GraphQLOperation.Kind.init(rawValue:)) ?? .query
        let parsedName = words.count > 1 && GraphQLOperation.Kind(rawValue: words[0]) != nil ? words[1] : nil

        let variables = (object["variables"] as? [String: Any]).flatMap { value -> String? in
            guard !value.isEmpty,
                  let data = try? JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys])
            else { return nil }
            return String(data: data, encoding: .utf8)
        }

        return GraphQLOperation(
            kind: kind,
            name: (object["operationName"] as? String) ?? parsedName,
            query: query,
            variables: variables
        )
    }
}

public extension NetworkResponseSnapshot {
    /// Messages from a GraphQL `errors` array. GraphQL servers report these with HTTP 200.
    var graphQLErrors: [String] {
        guard let body, let json = try? JSONSerialization.jsonObject(with: body) else { return [] }
        let objects = (json as? [[String: Any]]) ?? (json as? [String: Any]).map { [$0] } ?? []
        return objects
            .flatMap { ($0["errors"] as? [[String: Any]]) ?? [] }
            .compactMap { $0["message"] as? String }
    }
}
