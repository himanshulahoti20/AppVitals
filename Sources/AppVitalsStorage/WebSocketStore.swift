import AppVitalsCore
import Foundation

public actor WebSocketStore {
    private var connections: [WebSocketConnection] = []
    private let connectionLimit: Int
    private let frameLimit: Int

    public init(connectionLimit: Int = 20, frameLimit: Int = 200) {
        self.connectionLimit = max(1, connectionLimit)
        self.frameLimit = max(1, frameLimit)
    }

    /// Records one frame, creating the connection on first use. Also usable to log third-party socket libraries.
    public func record(_ frame: WebSocketFrame, connectionID: UUID, url: URL) {
        let index: Int
        if let existing = connections.firstIndex(where: { $0.id == connectionID }) {
            index = existing
        } else {
            connections.append(WebSocketConnection(id: connectionID, url: url, openedAt: frame.timestamp))
            if connections.count > connectionLimit {
                connections.removeFirst()
            }
            index = connections.count - 1
        }
        connections[index].frames.append(frame)
        if connections[index].frames.count > frameLimit {
            connections[index].frames.removeFirst()
        }
    }

    public func close(connectionID: UUID, at date: Date = Date()) {
        guard let index = connections.firstIndex(where: { $0.id == connectionID }) else { return }
        connections[index].closedAt = connections[index].closedAt ?? date
    }

    public func all() -> [WebSocketConnection] {
        connections
    }

    public func removeAll() {
        connections = []
    }
}
