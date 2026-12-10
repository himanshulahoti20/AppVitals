import AppVitalsCore
import SwiftUI

struct WebSocketListView: View {
    let model: AppVitalsConsoleModel
    @Environment(\.appVitalsTheme) private var theme
    @Environment(\.appVitalsCompact) private var isCompact

    var body: some View {
        List(model.webSockets) { connection in
            NavigationLink {
                WebSocketDetailView(connectionID: connection.id, model: model)
            } label: {
                VStack(alignment: .leading, spacing: isCompact ? 2 : 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "circle.fill")
                            .font(.system(size: 8))
                            .foregroundStyle(connection.isOpen ? theme.success : .secondary)
                            .symbolEffect(.pulse, isActive: connection.isOpen)
                        Text(connection.isOpen ? "Open" : "Closed")
                        Spacer()
                        Text("\(connection.frames.count) frames")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    Text(connection.url.absoluteString)
                        .font(isCompact ? .caption : .callout)
                        .lineLimit(isCompact ? 1 : 2)
                }
            }
        }
        .listStyle(.plain)
        .inspectorAnimation(model.webSockets.map(\.id))
    }
}

private struct WebSocketDetailView: View {
    let connectionID: UUID
    let model: AppVitalsConsoleModel
    @Environment(\.appVitalsTheme) private var theme

    var body: some View {
        let connection = model.webSockets.first { $0.id == connectionID }
        let frames = Array((connection?.frames ?? []).reversed())

        List(frames) { frame in
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Label(label(frame.direction), systemImage: icon(frame.direction))
                        .foregroundStyle(color(frame.direction))
                    Spacer()
                    if frame.direction != .system {
                        Text(frame.byteCount.formatted(.byteCount(style: .file)))
                    }
                    Text(frame.timestamp, style: .time)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                Text(frame.text)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
            }
        }
        .listStyle(.plain)
        .inspectorAnimation(frames.map(\.id))
        .navigationTitle(connection?.url.host() ?? "WebSocket")
    }

    private func label(_ direction: WebSocketFrame.Direction) -> String {
        switch direction {
        case .sent: "Sent"
        case .received: "Received"
        case .system: "Connection"
        }
    }

    private func icon(_ direction: WebSocketFrame.Direction) -> String {
        switch direction {
        case .sent: "arrow.up.circle.fill"
        case .received: "arrow.down.circle.fill"
        case .system: "info.circle"
        }
    }

    private func color(_ direction: WebSocketFrame.Direction) -> Color {
        switch direction {
        case .sent: theme.info
        case .received: theme.success
        case .system: .secondary
        }
    }
}
