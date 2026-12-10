import AppVitalsCore
import AppVitalsNetwork
import AppVitalsStorage
import SwiftUI
import UniformTypeIdentifiers

public struct AppVitalsConsoleView: View {
    @State private var model: AppVitalsConsoleModel
    @State private var selection: ConsoleTab = .logs
    @State private var throttle = NetworkTracking.throttle
    @State private var isConfirmingClear = false
    @AppStorage("AppVitals.theme") private var themeName = ""
    @AppStorage("AppVitals.compact") private var isCompact = false
    @Environment(\.dismiss) private var dismiss
    #if os(iOS)
        @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif
    private let customTheme: AppVitalsTheme?

    public init(stores: AppVitalsStores, theme: AppVitalsTheme? = nil) {
        _model = State(initialValue: AppVitalsConsoleModel(stores: stores))
        customTheme = theme
    }

    private var themes: [AppVitalsTheme] {
        [customTheme].compactMap(\.self) + AppVitalsTheme.builtIn.filter { $0.name != customTheme?.name }
    }

    private var theme: AppVitalsTheme {
        themes.first { $0.name == themeName } ?? customTheme ?? .system
    }

    private var isWide: Bool {
        #if os(iOS)
            horizontalSizeClass == .regular
        #else
            false
        #endif
    }

    public var body: some View {
        Group {
            if isWide {
                splitLayout
            } else {
                stackLayout
            }
        }
        .environment(\.appVitalsTheme, theme)
        .environment(\.appVitalsCompact, isCompact)
        .tint(theme.accent)
        .preferredColorScheme(theme.colorScheme)
        // Translucent sheets let the app behind wash out dark themes.
        .presentationBackground(.background)
        .confirmationDialog("Clear logs and network activity?", isPresented: $isConfirmingClear, titleVisibility: .visible) {
            Button("Clear", role: .destructive) {
                Task { await model.clear() }
            }
        }
        .task {
            // ponytail: polls once a second; switch to store change streams if this shows up in profiles.
            while !Task.isCancelled {
                await model.refresh()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .onChange(of: model.searchText) {
            Task { await model.refresh() }
        }
    }

    private var stackLayout: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Console", selection: $selection) {
                    ForEach(ConsoleTab.allCases, id: \.self) { tab in
                        Label(tab.title, systemImage: tab.systemImage).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding([.horizontal, .top])

                inspector
            }
            .navigationTitle("AppVitals")
            .toolbar { toolbarItems }
            .searchable(text: $model.searchText)
        }
    }

    /// Tablet layout: tabs, list, and detail side by side.
    private var splitLayout: some View {
        NavigationSplitView {
            List(ConsoleTab.allCases, id: \.self, selection: Binding<ConsoleTab?>(
                get: { selection },
                set: { selection = $0 ?? selection }
            )) { tab in
                Label(tab.title, systemImage: tab.systemImage)
            }
            .navigationTitle("AppVitals")
            .navigationSplitViewColumnWidth(min: 170, ideal: 200)
        } content: {
            inspector
                .navigationTitle(selection.title)
                .toolbar { toolbarItems }
                .searchable(text: $model.searchText)
                .navigationSplitViewColumnWidth(min: 320, ideal: 400)
        } detail: {
            NavigationStack {
                ContentUnavailableView("Select an Item", systemImage: selection.systemImage)
            }
            .id(selection)
        }
        .navigationSplitViewStyle(.balanced)
    }

    private var inspector: some View {
        VStack(spacing: 0) {
            if let throttle {
                Label("Throttling: \(throttle.name)", systemImage: "tortoise.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.warning)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(theme.warning.opacity(0.12))
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            content
                .id(selection)
                .transition(.opacity)
                .refreshable { await model.refresh() }
        }
        .inspectorAnimation(selection)
        .inspectorAnimation(throttle)
        // A large title collapses to a blank gap above the tab-specific headers.
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    @ViewBuilder
    private var content: some View {
        switch selection {
        case .logs:
            EventListView(events: model.events)
        case .network:
            NetworkTabView(model: model)
        case .errors:
            EventListView(events: model.errors)
        case .timeline:
            TimelineListView(entries: model.timeline, model: model)
        case .memory:
            MemoryTabView(
                snapshots: model.memorySnapshots,
                objectStats: model.objectLifecycleStats,
                streamStats: model.streamStats,
                viewRebuildStats: model.viewRebuildStats
            )
        case .tests:
            TestRunListView(runs: model.testRuns, model: model)
        }
    }

    private var exportContent: String {
        switch selection {
        case .logs: model.exportLogsText()
        case .network: model.exportNetworkText()
        case .errors: model.exportErrorsText()
        case .timeline: model.exportTimelineText()
        case .memory: model.exportMemoryText()
        case .tests: model.exportTestsText()
        }
    }

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        ToolbarItem(placement: .automatic) {
            filterButton
        }
        ToolbarItem(placement: .automatic) {
            ShareLink(item: exportContent) {
                Label("Export", systemImage: "square.and.arrow.up")
            }
        }
        ToolbarItem(placement: .automatic) {
            moreMenu
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Done") { dismiss() }
        }
    }

    private var moreMenu: some View {
        Menu {
            Picker("Network Throttling", selection: $throttle) {
                Text("No Throttling").tag(NetworkThrottle?.none)
                // A custom throttle set from code stays selectable.
                if let throttle, !NetworkThrottle.presets.contains(throttle) {
                    Text(throttle.name).tag(Optional(throttle))
                }
                ForEach(NetworkThrottle.presets, id: \.self) { preset in
                    Text(preset.name).tag(Optional(preset))
                }
            }
            .pickerStyle(.menu)
            Picker("Theme", selection: Binding(get: { theme.name }, set: { themeName = $0 })) {
                ForEach(themes) { theme in
                    Text(theme.name).tag(theme.name)
                }
            }
            .pickerStyle(.menu)
            Toggle("Compact Mode", isOn: $isCompact)
            Divider()
            ShareLink(item: HARFile(transactions: model.filteredTransactions), preview: SharePreview("appvitals.har")) {
                Label("Export HAR", systemImage: "doc.badge.arrow.up")
            }
            Button(role: .destructive) {
                isConfirmingClear = true
            } label: {
                Label("Clear Logs & Network", systemImage: "trash")
            }
        } label: {
            Label("More", systemImage: "ellipsis.circle")
        }
        .onChange(of: throttle) {
            NetworkTracking.throttle = throttle
        }
    }
}

// MARK: - Filters

private extension AppVitalsConsoleView {
    @ViewBuilder
    var filterButton: some View {
        switch selection {
        case .logs:
            logFilterMenu
        case .network:
            networkFilterMenu
        case .errors, .timeline, .memory, .tests:
            EmptyView()
        }
    }

    var logFilterMenu: some View {
        Menu {
            Picker("Category", selection: $model.selectedCategory) {
                Text("All Categories").tag(AppVitalsEventCategory?.none)
                ForEach(AppVitalsEventCategory.allCases, id: \.self) { category in
                    Text(category.rawValue.capitalized).tag(Optional(category))
                }
            }
        } label: {
            filterIcon(isActive: model.selectedCategory != nil)
        }
    }

    var networkFilterMenu: some View {
        Menu {
            Picker("Method", selection: $model.networkMethodFilter) {
                Text("All Methods").tag(String?.none)
                ForEach(["GET", "POST", "PUT", "PATCH", "DELETE"], id: \.self) { method in
                    Text(method).tag(Optional(method))
                }
            }
            .pickerStyle(.menu)
            Picker("Status", selection: $model.networkStatusFilter) {
                Text("All Status").tag(NetworkStatusFilter?.none)
                ForEach(NetworkStatusFilter.allCases, id: \.self) { filter in
                    Text(filter.rawValue).tag(Optional(filter))
                }
            }
            .pickerStyle(.menu)
            Divider()
            Toggle("Slow Requests Only (>2s)", isOn: $model.showSlowOnly)
            Toggle("GraphQL Only", isOn: $model.showGraphQLOnly)
            Toggle("Group by Host", isOn: $model.isGroupedByHost)
        } label: {
            filterIcon(
                isActive: model.networkMethodFilter != nil || model.networkStatusFilter != nil
                    || model.showSlowOnly || model.showGraphQLOnly || model.isGroupedByHost
            )
        }
    }

    func filterIcon(isActive: Bool) -> some View {
        Label("Filter", systemImage: isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
            .labelStyle(.iconOnly)
    }
}

private struct HARFile: Transferable {
    let transactions: [NetworkTransaction]

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { try HARExporter.data(for: $0.transactions) }
            .suggestedFileName("appvitals.har")
    }
}

private enum ConsoleTab: CaseIterable {
    case logs, network, errors, timeline, memory, tests

    var title: String {
        switch self {
        case .logs: "Logs"
        case .network: "Network"
        case .errors: "Errors"
        case .timeline: "Timeline"
        case .memory: "Memory"
        case .tests: "Tests"
        }
    }

    var systemImage: String {
        switch self {
        case .logs: "list.bullet.rectangle"
        case .network: "network"
        case .errors: "exclamationmark.triangle"
        case .timeline: "clock.arrow.circlepath"
        case .memory: "memorychip"
        case .tests: "checklist"
        }
    }
}
