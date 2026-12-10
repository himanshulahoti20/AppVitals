import Foundation

public struct NetworkTransaction: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var startedAt: Date
    public var completedAt: Date?
    public var request: NetworkRequestSnapshot
    public var response: NetworkResponseSnapshot?
    public var errorDescription: String?
    /// The transaction this one re-sent, when it came from request replay.
    public var replayOf: UUID?

    public init(
        id: UUID = UUID(),
        startedAt: Date = Date(),
        completedAt: Date? = nil,
        request: NetworkRequestSnapshot,
        response: NetworkResponseSnapshot? = nil,
        errorDescription: String? = nil,
        replayOf: UUID? = nil
    ) {
        self.id = id
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.request = request
        self.response = response
        self.errorDescription = errorDescription
        self.replayOf = replayOf
    }

    public var duration: TimeInterval? {
        completedAt.map { $0.timeIntervalSince(startedAt) }
    }
}

public struct NetworkRequestSnapshot: Codable, Equatable, Sendable {
    public var method: String
    public var url: URL
    public var headers: [String: String]
    public var body: Data?
    /// Size of the body as sent; larger than `body` when the capture limit truncated it.
    public var bodyByteCount: Int?

    public init(method: String, url: URL, headers: [String: String] = [:], body: Data? = nil, bodyByteCount: Int? = nil) {
        self.method = method
        self.url = url
        self.headers = headers
        self.body = body
        self.bodyByteCount = bodyByteCount
    }

    public var isBodyTruncated: Bool {
        (bodyByteCount ?? 0) > (body?.count ?? 0)
    }

    /// Case-insensitive header lookup.
    public func header(_ name: String) -> String? {
        headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
    }
}

public struct NetworkResponseSnapshot: Codable, Equatable, Sendable {
    public var statusCode: Int
    public var headers: [String: String]
    public var body: Data?

    public init(statusCode: Int, headers: [String: String] = [:], body: Data? = nil) {
        self.statusCode = statusCode
        self.headers = headers
        self.body = body
    }

    /// Case-insensitive header lookup.
    public func header(_ name: String) -> String? {
        headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
    }
}
