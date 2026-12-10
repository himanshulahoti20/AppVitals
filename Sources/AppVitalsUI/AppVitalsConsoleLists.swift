import AppVitalsCore
import Charts
import SwiftUI

// MARK: - Logs / Errors

struct EventListView: View {
    let events: [AppVitalsEvent]
    @Environment(\.appVitalsTheme) private var theme
    @Environment(\.appVitalsCompact) private var isCompact

    var body: some View {
        List(events) { event in
            VStack(alignment: .leading, spacing: isCompact ? 2 : 6) {
                HStack {
                    Text(event.category.rawValue.capitalized)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(theme.color(for: event.level))
                    Spacer()
                    Text(event.timestamp, style: .time)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(event.message)
                    .font(isCompact ? .caption : .body)
                    .lineLimit(isCompact ? 2 : nil)
                    .textSelection(.enabled)
                if !isCompact, !event.metadata.isEmpty {
                    Text(event.metadata.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: "  "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            .padding(.vertical, isCompact ? 0 : 4)
        }
        .listStyle(.plain)
        .inspectorAnimation(events.map(\.id))
        .overlay {
            if events.isEmpty {
                ContentUnavailableView("No Logs", systemImage: "list.bullet.rectangle")
            }
        }
    }
}

// MARK: - Network

struct NetworkTabView: View {
    let model: AppVitalsConsoleModel
    @State private var showsWebSockets = false

    var body: some View {
        VStack(spacing: 0) {
            if !model.webSockets.isEmpty {
                Picker("Traffic", selection: $showsWebSockets) {
                    Text("Requests").tag(false)
                    Text("WebSockets (\(model.webSockets.count))").tag(true)
                }
                .pickerStyle(.segmented)
                .padding([.horizontal, .top], 8)
            }
            if showsWebSockets, !model.webSockets.isEmpty {
                WebSocketListView(model: model)
            } else {
                NetworkListView(model: model)
            }
        }
    }
}

private struct NetworkListView: View {
    let model: AppVitalsConsoleModel

    var body: some View {
        let transactions = model.filteredTransactions
        List {
            if model.isGroupedByHost {
                ForEach(model.groupedByHost, id: \.host) { group in
                    Section(group.host) {
                        rows(group.transactions)
                    }
                }
            } else {
                if !transactions.isEmpty {
                    Section {
                        LatencyChartView(transactions: transactions)
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden)
                    }
                }
                rows(transactions)
            }
        }
        .listStyle(.plain)
        .inspectorAnimation(transactions.map(\.id))
        .overlay {
            if transactions.isEmpty {
                ContentUnavailableView("No Requests", systemImage: "network")
            }
        }
    }

    private func rows(_ transactions: [NetworkTransaction]) -> some View {
        ForEach(transactions) { transaction in
            NavigationLink {
                NetworkDetailView(transaction: transaction, model: model)
            } label: {
                NetworkRowView(transaction: transaction)
            }
        }
    }
}

struct NetworkRowView: View {
    let transaction: NetworkTransaction
    @Environment(\.appVitalsTheme) private var theme
    @Environment(\.appVitalsCompact) private var isCompact

    var body: some View {
        let operations = transaction.request.graphQLOperations
        let hasGraphQLErrors = !operations.isEmpty && !(transaction.response?.graphQLErrors.isEmpty ?? true)

        VStack(alignment: .leading, spacing: isCompact ? 2 : 6) {
            HStack(spacing: 8) {
                Text(transaction.request.method)
                    .font(.caption.monospaced().weight(.bold))
                    .foregroundStyle(theme.info)
                Text(transaction.response.map { "\($0.statusCode)" } ?? "ERR")
                    .font(.caption.monospaced())
                    .foregroundStyle(transaction.response.map { theme.color(forStatus: $0.statusCode) } ?? theme.failure)
                if let operation = operations.first {
                    Text("\(operation.kind.rawValue) \(operation.displayName)" + (operations.count > 1 ? " +\(operations.count - 1)" : ""))
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                if hasGraphQLErrors {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(theme.failure)
                        .accessibilityLabel("GraphQL errors")
                }
                if transaction.replayOf != nil {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Replayed")
                }
                Spacer()
                if let duration = transaction.duration {
                    Text(duration, format: .number.precision(.fractionLength(3)))
                        .font(.caption.monospaced())
                        .foregroundStyle(duration > 2.0 ? theme.warning : .secondary)
                }
            }
            Text(transaction.request.url.absoluteString)
                .font(isCompact ? .caption : .callout)
                .lineLimit(isCompact ? 1 : 2)
        }
        .padding(.vertical, isCompact ? 0 : 4)
    }
}

private struct LatencyChartView: View {
    let transactions: [NetworkTransaction]
    @Environment(\.appVitalsTheme) private var theme

    private struct ChartPoint: Identifiable {
        let id: Int
        let duration: Double
    }

    private var points: [ChartPoint] {
        Array(
            transactions.suffix(20).enumerated()
                .map { ChartPoint(id: $0.offset, duration: $0.element.duration ?? 0) }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Latency — last \(min(transactions.count, 20)) requests")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal)
            Chart(points) { point in
                BarMark(
                    x: .value("Request", point.id),
                    y: .value("Duration (s)", point.duration)
                )
                .foregroundStyle(barColor(point.duration))
            }
            .chartXAxis(.hidden)
            .chartYAxisLabel("sec", position: .trailing)
            .frame(height: 72)
            .padding(.horizontal)
            .inspectorAnimation(transactions.map(\.id))
            Divider()
        }
        .padding(.top, 8)
    }

    private func barColor(_ duration: Double) -> Color {
        if duration > 3.0 {
            return theme.failure
        }
        if duration > 1.0 {
            return theme.warning
        }
        return theme.info
    }
}
