import Foundation

public struct WebSocketFrame: Identifiable, Codable, Equatable, Sendable {
    public enum Direction: String, Codable, Sendable {
        case sent, received
        /// Lifecycle notes: opened, closed, errors.
        case system
    }

    public var id: UUID
    public var timestamp: Date
    public var direction: Direction
    public var text: String
    public var byteCount: Int

    public init(id: UUID = UUID(), timestamp: Date = Date(), direction: Direction, text: String, byteCount: Int? = nil) {
        self.id = id
        self.timestamp = timestamp
        self.direction = direction
        self.text = text
        self.byteCount = byteCount ?? text.utf8.count
    }
}

public struct WebSocketConnection: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var url: URL
    public var openedAt: Date
    public var closedAt: Date?
    public var frames: [WebSocketFrame]

    public init(id: UUID, url: URL, openedAt: Date = Date(), closedAt: Date? = nil, frames: [WebSocketFrame] = []) {
        self.id = id
        self.url = url
        self.openedAt = openedAt
        self.closedAt = closedAt
        self.frames = frames
    }

    public var isOpen: Bool {
        closedAt == nil
    }
}
