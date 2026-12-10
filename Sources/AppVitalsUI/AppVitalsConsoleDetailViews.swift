import AppVitalsCore
import AppVitalsNetwork
import SwiftUI

// MARK: - Network Detail

struct NetworkDetailView: View {
    let transaction: NetworkTransaction
    let model: AppVitalsConsoleModel
    @Environment(\.appVitalsTheme) private var theme
    @State private var canReplay = false
    @State private var isReplaying = false
    @State private var isConfirmingReplay = false
    @State private var didReplay = false

    private var curlCommand: String {
        CURLGenerator.makeCommand(for: transaction.request)
    }

    var body: some View {
        let request = transaction.request
        let parts = MultipartBody.parse(request.body ?? Data(), contentType: request.header("Content-Type"))
        let operations = request.graphQLOperations

        List {
            if let error = transaction.errorDescription {
                Section("Error") {
                    Text(error).foregroundStyle(theme.failure).textSelection(.enabled)
                }
            }

            if !operations.isEmpty {
                graphQLSection(operations, errors: transaction.response?.graphQLErrors ?? [])
            }

            Section("Request") {
                LabeledContent("Method", value: request.method)
                LabeledContent("URL", value: request.url.absoluteString)
                DisclosureGroup("Headers") {
                    KeyValueRows(values: request.headers)
                }
                if parts.isEmpty, let body = request.body {
                    CodeText(NetworkBodyFormatter.displayString(from: body, contentType: request.header("Content-Type")))
                }
                if request.isBodyTruncated {
                    Label("Body truncated to the capture limit", systemImage: "scissors")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if !parts.isEmpty {
                Section("Multipart (\(parts.count) parts)") {
                    ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                        MultipartPartRow(part: part)
                    }
                }
            }

            if let response = transaction.response {
                Section("Response") {
                    LabeledContent("Status", value: "\(response.statusCode)")
                    if let duration = transaction.duration {
                        LabeledContent("Duration", value: String(format: "%.3fs", duration))
                    }
                    DisclosureGroup("Headers") {
                        KeyValueRows(values: response.headers)
                    }
                    if let body = response.body, !body.isEmpty {
                        let text = NetworkBodyFormatter.displayString(from: body, contentType: response.header("Content-Type"))
                        CodeText(text)
                        Button {
                            copyToClipboard(text)
                        } label: {
                            Label("Copy Response Body", systemImage: "doc.on.doc")
                        }
                    }
                }
            }

            Section("cURL") {
                CodeText(curlCommand)
                Button {
                    copyToClipboard(curlCommand)
                } label: {
                    Label("Copy cURL", systemImage: "doc.on.doc")
                }
            }
        }
        .navigationTitle(request.method)
        .toolbar {
            if canReplay {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        // Anything but a read may change server data, so ask first.
                        if ["GET", "HEAD"].contains(request.method.uppercased()) {
                            replay()
                        } else {
                            isConfirmingReplay = true
                        }
                    } label: {
                        Label("Replay", systemImage: didReplay ? "checkmark" : "arrow.clockwise")
                    }
                    .disabled(isReplaying)
                }
            }
        }
        .confirmationDialog(
            "Send this \(request.method) request again? It may change data on the server.",
            isPresented: $isConfirmingReplay,
            titleVisibility: .visible
        ) {
            Button("Send Again") { replay() }
        }
        .task(id: transaction.id) { canReplay = await model.canReplay(transaction.id) }
    }

    private func replay() {
        isReplaying = true
        didReplay = false
        Task {
            didReplay = await model.replay(transaction.id)
            isReplaying = false
        }
    }

    private func graphQLSection(_ operations: [GraphQLOperation], errors: [String]) -> some View {
        Section("GraphQL") {
            ForEach(errors, id: \.self) { error in
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(theme.failure)
            }
            ForEach(Array(operations.enumerated()), id: \.offset) { _, operation in
                LabeledContent(operation.kind.rawValue.capitalized, value: operation.displayName)
                if !operation.query.isEmpty {
                    CodeText(operation.query)
                }
                if let variables = operation.variables {
                    DisclosureGroup("Variables") {
                        CodeText(variables)
                    }
                }
            }
        }
    }

    private func copyToClipboard(_ string: String) {
        #if canImport(UIKit)
            UIKit.UIPasteboard.general.string = string
        #elseif canImport(AppKit)
            AppKit.NSPasteboard.general.clearContents()
            AppKit.NSPasteboard.general.setString(string, forType: .string)
        #endif
    }
}

private struct MultipartPartRow: View {
    let part: MultipartPart

    var body: some View {
        DisclosureGroup {
            if let image {
                image
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 200)
                    .accessibilityLabel(part.fileName ?? part.name)
            } else if let text = String(data: part.data.prefix(4000), encoding: .utf8) {
                CodeText(text)
            } else {
                Text("Binary data").foregroundStyle(.secondary)
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(part.name).font(.callout.weight(.semibold))
                Text([part.fileName, part.contentType, part.data.count.formatted(.byteCount(style: .file))]
                    .compactMap(\.self)
                    .joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var image: Image? {
        guard part.contentType?.hasPrefix("image/") == true else { return nil }
        #if canImport(UIKit)
            return UIKit.UIImage(data: part.data).map(Image.init(uiImage:))
        #elseif canImport(AppKit)
            return AppKit.NSImage(data: part.data).map(Image.init(nsImage:))
        #else
            return nil
        #endif
    }
}

// MARK: - Timeline

struct TimelineListView: View {
    let entries: [TimelineEntry]
    let model: AppVitalsConsoleModel

    var body: some View {
        List(entries) { entry in
            switch entry {
            case let .event(event):
                EventTimelineRow(event: event)
            case let .transaction(transaction):
                NavigationLink {
                    NetworkDetailView(transaction: transaction, model: model)
                } label: {
                    NetworkTimelineRow(transaction: transaction)
                }
            }
        }
        .listStyle(.plain)
        .inspectorAnimation(entries.map(\.id))
        .overlay {
            if entries.isEmpty {
                ContentUnavailableView("No Activity", systemImage: "clock.arrow.circlepath")
            }
        }
    }
}

struct EventTimelineRow: View {
    let event: AppVitalsEvent
    @Environment(\.appVitalsTheme) private var theme
    @Environment(\.appVitalsCompact) private var isCompact

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .frame(width: 8, height: 8)
                .foregroundStyle(theme.color(for: event.level))
                .padding(.top, 6)
            VStack(alignment: .leading, spacing: isCompact ? 1 : 3) {
                HStack {
                    Text(event.category.rawValue.capitalized)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(theme.color(for: event.level))
                    Spacer()
                    Text(event.timestamp, style: .time)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                Text(event.message)
                    .font(isCompact ? .caption : .callout)
                    .lineLimit(isCompact ? 1 : 2)
            }
        }
        .padding(.vertical, isCompact ? 0 : 2)
    }
}

struct NetworkTimelineRow: View {
    let transaction: NetworkTransaction
    @Environment(\.appVitalsTheme) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .frame(width: 4, height: 36)
                .foregroundStyle(theme.color(forStatus: transaction.response?.statusCode))
            NetworkRowView(transaction: transaction)
            Text(transaction.startedAt, style: .time)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }
}

// MARK: - Shared

private struct CodeText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.system(.caption, design: .monospaced))
            .textSelection(.enabled)
    }
}

private struct KeyValueRows: View {
    let values: [String: String]

    var body: some View {
        ForEach(values.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
            LabeledContent(key, value: value)
        }
    }
}
