#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

struct MinerEndpointCatalogFilters {
    enum Scope: String, CaseIterable {
        case all = "All"
        case reads = "Reads"
        case writes = "Writes"
    }

    var search = ""
    var scope: Scope = .all
}

struct MinerEndpointCatalogView: View {
    let device: MinerDevice
    @Bindable var store: FleetStore
    var insights: MiningInsightsStore?

    #if HASHFLEET_DESKTOP_ADAPTER
    @Binding var filters: MinerEndpointCatalogFilters
    let openRead: @MainActor @Sendable (DesktopMinerEndpointRead) -> Void

    private struct OperationSection: Identifiable {
        let endpoints: [MinerEndpoint]
        let writes: Bool
        var id: Bool { writes }
    }
    #else
    @State private var filters = MinerEndpointCatalogFilters()
    @Environment(\.dynamicTypeSize) private var textSize
    #endif

    #if !HASHFLEET_DESKTOP_ADAPTER
    private var navigationIdentity: MinerNavigationIdentity {
        let context = MinerMiningContext.resolve(info: store.snapshot(for: device.id)?.info)
        let coin = context.pool?.coin
        return MinerNavigationIdentity(
            deviceName: device.name,
            poolName: context.pool == nil ? nil : context.providerLabel,
            coin: coin,
            market: coin.flatMap { insights?.coinMarkets[$0] }
        )
    }
    #endif

    private var report: MinerCapabilityReport? {
        #if HASHFLEET_DESKTOP_ADAPTER
        store.isDemo ? nil : store.capabilities.report(for: device)
        #else
        store.isDemo ? nil : store.capabilities.reports[device.id]
        #endif
    }

    private var usesReadOnlyDriver: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        Self.usesTCPDriver(for: device, store: store)
        #else
        let info = store.snapshot(for: device.id)?.info
        return !store.isDemo && store.minerDriverCapabilities(for: device, info: info).isReadOnly
        #endif
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    static func usesTCPDriver(for device: MinerDevice, store: FleetStore) -> Bool {
        guard !store.isDemo else { return false }
        if (try? device.validatedURL())?.port == MinerFirmwareAdapter.portCgminer { return true }
        let report = store.capabilities.report(for: device)
        func isTCPFamily(_ family: String?) -> Bool {
            guard let family else { return false }
            let normalized = family.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return ["luxos", "braiins", "canaan", "canaannano3", "cgminer"].contains(normalized)
                || MinerDriverCapabilities.forFamily(normalized).isReadOnly
        }
        func hasTCPEvidence(_ info: MinerInfo?, asic: JSONValue? = nil) -> Bool {
            isTCPFamily(info?.raw["firmwareFamily"]?.stringValue)
                || isTCPFamily(MinerFirmwareAdapter.detectedFamily(from: info, asic: asic))
        }
        // A generic saved family or older compatibility report cannot override a TCP identification.
        return isTCPFamily(device.firmwareFamily) || hasTCPEvidence(report?.info, asic: report?.asic)
            || hasTCPEvidence(store.snapshot(for: device.id)?.info)
    }

    static func canOpenRead(device: MinerDevice, store: FleetStore) -> Bool {
        device.kind == .espMiner && (try? device.validatedURL()) != nil && !usesTCPDriver(for: device, store: store)
    }
    #endif

    private var matchingEndpoints: [MinerEndpoint] {
        let terms = filters.search.split(whereSeparator: \.isWhitespace)
        let isTCP = usesReadOnlyDriver
        let endpoints: [MinerEndpoint] = isTCP ? [.info] : MinerEndpoint.catalog
        return endpoints.filter { endpoint in
            let text = isTCP ? "TCP cgminer \(endpoint.title)"
                : "\(endpoint.method) \(endpoint.path) \(endpoint.title)"
            return terms.allSatisfy { text.localizedCaseInsensitiveContains($0) }
        }
    }

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        ScrollView { catalogContent }
            .background(FleetTheme.canvas)
        #else
        ScrollViewReader { scroll in
            ScrollView { catalogContent }
                .fleetEditingScroll()
                .onChange(of: filters.search) { _, _ in scroll.scrollTo("endpointCatalog.top", anchor: .top) }
        }
        .navigationTitle("Endpoint explorer")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $filters.search, placement: FleetToolbarLocation.search, prompt: "Find path, method, or operation")
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .toolbar {
            ToolbarItem(placement: .principal) {
                MinerNavigationTitle(pageTitle: "Endpoint explorer")
            }
        }
        .environment(\.minerNavigationIdentity, navigationIdentity)
        #endif
    }

    private var catalogContent: some View {
        let matches = matchingEndpoints
        let reads = filters.scope == .writes && !usesReadOnlyDriver ? [] : matches.filter { !$0.isDestructive }
        let writes = filters.scope == .reads || usesReadOnlyDriver ? [] : matches.filter(\.isDestructive)
        return VStack(alignment: .leading, spacing: 12) {
            #if HASHFLEET_DESKTOP_ADAPTER
            desktopEndpointHeading("Endpoint explorer", deviceName: device.name, id: "endpointCatalog.title")
            #else
            MinerToolMasthead(title: "Endpoint explorer", deviceName: device.name,
                              symbol: "terminal", identifier: "endpointCatalog.title")
                .id("endpointCatalog.top")
            #endif
            filterPanel(count: reads.count + writes.count)
            if reads.isEmpty && writes.isEmpty {
                emptyState
            } else {
                #if HASHFLEET_DESKTOP_ADAPTER
                let sections = [OperationSection(endpoints: reads, writes: false),
                                OperationSection(endpoints: writes, writes: true)].filter { !$0.endpoints.isEmpty }
                DesktopAdaptiveGrid(sections, minimumWidth: 330, columnSpacing: 12, rowSpacing: 12,
                                    maximumColumns: 2) { section in
                    operations(section.endpoints, writes: section.writes)
                }
                #else
                FleetMinerDetailGrid(maximumColumns: FleetLayout.isMac && !textSize.isAccessibilitySize ? 2 : 1,
                                     minimumColumnWidth: 330, spacing: 12) {
                    if !reads.isEmpty { operations(reads, writes: false) }
                    if !writes.isEmpty { operations(writes, writes: true) }
                }
                #endif
            }
        }
        .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
    }

    private func filterPanel(count: Int) -> some View {
        catalogCommand {
            VStack(alignment: .leading, spacing: 5) {
                Text("Firmware-dependent capabilities")
                    .fleetFont(.headline)
                    .fleetOverviewInk(FleetTheme.ink)
                Text("Open an operation to inspect its request.")
                    .fleetFont(.subheadline)
                    .fleetOverviewInk(FleetTheme.secondary)
                #if HASHFLEET_DESKTOP_ADAPTER
                Text(usesReadOnlyDriver ? "TCP tools are not available on Windows yet."
                     : "Open an available read to check a saved miner. Writes and live streams aren’t available here.")
                    .fleetFont(.caption).fleetOverviewInk(FleetTheme.secondary)
                if store.isDemo {
                    Text("Demo mode previews operations without sending requests.")
                        .fleetFont(.caption).fleetOverviewInk(FleetTheme.secondary)
                }
                #else
                if store.isDemo {
                    Label("Demo mode previews operations without sending requests.", systemImage: "lock.fill")
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                }
                #endif
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } controls: {
            VStack(alignment: .trailing, spacing: 4) {
                #if HASHFLEET_DESKTOP_ADAPTER
                TextField("Find path, method, or operation", text: $filters.search)
                    .addMinerInput(id: "endpointCatalog.search", label: "Find path, method, or operation")
                    .frame(minHeight: 44)
                if !usesReadOnlyDriver {
                    HStack(spacing: 5) {
                        ForEach(MinerEndpointCatalogFilters.Scope.allCases, id: \.self) { choice in
                            DesktopFleetHistorySegment(title: choice.rawValue, name: choice.rawValue,
                                selected: filters.scope == choice, identifier: "endpointCatalog.scope.\(choice.rawValue)",
                                mark: nil, individualSurface: true, fillsWidth: false) { filters.scope = choice }
                        }
                    }
                }
                #else
                if !usesReadOnlyDriver {
                    Picker("Endpoint category", selection: $filters.scope) {
                        ForEach(MinerEndpointCatalogFilters.Scope.allCases, id: \.self) { choice in
                            Text(choice.rawValue).tag(choice)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize(horizontal: FleetLayout.isMac, vertical: false)
                        .accessibilityIdentifier("endpointCatalog.scope")
                }
                #endif

                Text(count == 1 ? "1 operation" : "\(count) operations")
                    .fleetFont(.caption)
                    .fleetOverviewInk(FleetTheme.secondary)
                    .fleetOverviewID("endpointCatalog.count")
            }
            #if !HASHFLEET_DESKTOP_ADAPTER
            .frame(maxWidth: FleetLayout.isMac ? 300 : .infinity, alignment: .trailing)
            #endif
        }
        .fleetCard(padding: 15, border: FleetTheme.separator, cornerRadius: 18)
    }

    private var emptyState: some View {
        catalogCommand {
            HStack(alignment: .top, spacing: 12) {
                #if HASHFLEET_DESKTOP_ADAPTER
                FleetOverviewGlyph(kind: .find, tint: FleetTheme.accent, size: 24)
                #else
                Image(systemName: "magnifyingglass")
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                #endif

                VStack(alignment: .leading, spacing: 5) {
                    Text("No matching endpoints")
                        .fleetFont(.title3, weight: .semibold)
                        .fleetOverviewInk(FleetTheme.ink)
                        .fleetOverviewID("endpointCatalog.empty.title", heading: true)
                    Text("Try a different method, path, or operation name.")
                        .fleetFont(.subheadline)
                        .fleetOverviewInk(FleetTheme.secondary)
                        .fleetOverviewID("endpointCatalog.empty.guidance")
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        } controls: {
            Button("Clear search") { filters.search = "" }
                #if HASHFLEET_DESKTOP_ADAPTER
                .desktopSidebarControl("Clear search", id: "endpointCatalog.clear")
                .frame(minHeight: 44)
                #else
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: !FleetLayout.isMac))
                .accessibilityIdentifier("endpointCatalog.clear")
                #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 16, fill: FleetTheme.surface, border: FleetTheme.accent.opacity(0.24), cornerRadius: 18)
    }

    @ViewBuilder private func catalogCommand<Description: View, Controls: View>(
        @ViewBuilder description: () -> Description, @ViewBuilder controls: () -> Controls
    ) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        VStack(alignment: .leading, spacing: 10) {
            description()
            controls()
        }
        #else
        MinerToolCommand {
            description()
            controls()
        }
        #endif
    }

    private func operations(_ endpoints: [MinerEndpoint], writes: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: headerAlignment, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    #if HASHFLEET_DESKTOP_ADAPTER
                    Text(writes ? "Write endpoints" : "Read endpoints")
                        .fleetFont(.headline).fleetOverviewInk(FleetTheme.ink)
                        .fleetOverviewID(writes ? "endpointCatalog.writes.title" : "endpointCatalog.reads.title", heading: true)
                    #else
                    Label(writes ? "Write endpoints" : "Read endpoints",
                          systemImage: writes ? "square.and.pencil" : "arrow.down.to.line")
                        .fleetFont(.headline)
                        .foregroundStyle(FleetTheme.ink)
                        .accessibilityAddTraits(.isHeader)
                    #endif
                    if !usesReadOnlyDriver {
                        Text(operationGuidance(writes: writes))
                            .fleetFont(.caption)
                            .fleetOverviewInk(writes ? FleetTheme.accent : FleetTheme.secondary)
                    }
                }
                Spacer(minLength: 4)
                Text(endpoints.count.formatted())
                    .fleetFont(.caption, weight: .semibold, design: .monospaced)
                    .fleetOverviewInk(FleetTheme.secondary)
                    #if !HASHFLEET_DESKTOP_ADAPTER
                    .accessibilityLabel("\(endpoints.count) endpoints")
                    #endif
            }
            .padding(.bottom, 10)

            ForEach(endpoints) { endpoint in
                #if HASHFLEET_DESKTOP_ADAPTER
                Divider()
                #else
                Divider().overlay(FleetTheme.separator)
                #endif
                endpointLink(endpoint)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: 15, border: FleetTheme.separator, cornerRadius: 18)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(writes ? "endpointCatalog.writes" : "endpointCatalog.reads")
        #endif
    }

    private var headerAlignment: VerticalAlignment {
        #if HASHFLEET_DESKTOP_ADAPTER
        .top
        #else
        .firstTextBaseline
        #endif
    }

    private func operationGuidance(writes: Bool) -> String {
        #if HASHFLEET_DESKTOP_ADAPTER
        writes ? "Listed for reference only." : "Firmware reads and streams."
        #else
        writes ? "Writes always require exact review." : "Read requests and live streams."
        #endif
    }

    @ViewBuilder private func endpointLink(_ endpoint: MinerEndpoint) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        let canOpen = Self.canOpenRead(device: device, store: store)
            && (endpoint != .dashboardStatistics || DesktopDashboardStatisticsReceipt.readPath(for: device) != nil)
        let operation = canOpen ? DesktopMinerEndpointRead(endpoint) : nil
        let row = MinerCatalogEndpointRow(endpoint: endpoint, report: report, usesCgminer: usesReadOnlyDriver,
                                          availableOnDesktop: operation != nil)
        if let operation {
            Button { openRead(operation) } label: { row }
                .desktopSidebarControl(endpoint.title, id: "endpointCatalog.row.\(endpoint.id)", help: endpoint.id)
                .buttonStyle(.plain)
        } else {
            row
        }
        #else
        NavigationLink {
            if endpoint.isWebSocket {
                MinerLiveView(device: device, isDemo: store.isDemo, initialEndpoint: endpoint,
                              navigationIdentity: navigationIdentity)
            } else {
                MinerEndpointView(device: device, store: store, endpoint: endpoint, insights: insights)
            }
        } label: {
            MinerCatalogEndpointRow(endpoint: endpoint, report: report, usesCgminer: usesReadOnlyDriver)
        }
        .buttonStyle(.plain)
        .fleetPointerHover()
        .accessibilityIdentifier("endpointCatalog.row.\(endpoint.id)")
        #endif
    }
}

private struct MinerCatalogEndpointRow: View {
    let endpoint: MinerEndpoint
    let report: MinerCapabilityReport?
    let usesCgminer: Bool
    #if HASHFLEET_DESKTOP_ADAPTER
    let availableOnDesktop: Bool
    #else
    @Environment(\.dynamicTypeSize) private var textSize
    #endif

    private var checkedStatus: MinerProbeStatus? {
        switch endpoint {
        case .info: report?.infoStatus
        case .asic: report?.asicStatus
        default: nil
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            #if HASHFLEET_DESKTOP_ADAPTER
            VStack(alignment: .leading, spacing: 4) {
                methodBadge
                rowDetails
            }
            #else
            let layout = textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 7))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
            layout {
                methodBadge
                rowDetails
            }
            Image(systemName: "chevron.right")
                .fleetFont(.caption2, weight: .semibold)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityHidden(true)
            #endif
        }
        .padding(.vertical, 11)
        .frame(minHeight: 44)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .contentShape(Rectangle())
        #endif
    }

    private var rowDetails: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(endpoint.title)
                .fleetFont(.subheadline, weight: .semibold)
                .fleetOverviewInk(FleetTheme.ink)
                #if HASHFLEET_DESKTOP_ADAPTER
                .fleetOverviewID("endpointCatalog.operation.\(endpoint.id)")
                #endif
            Text(usesCgminer ? "cgminer" : endpoint.path)
                .fleetFont(.caption, design: .monospaced)
                .fleetOverviewInk(FleetTheme.secondary)
            statusLine
            #if HASHFLEET_DESKTOP_ADAPTER
            if !availableOnDesktop {
                Text("Not available on Windows").fleetFont(.caption2).fleetOverviewInk(FleetTheme.secondary)
                    .fleetOverviewID("endpointCatalog.unavailable.\(endpoint.id)")
            }
            #endif
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var methodBadge: some View {
        let tint = endpoint.isDestructive ? FleetTheme.accent : FleetTheme.positive
        return Text(usesCgminer ? "TCP" : endpoint.isWebSocket ? "WS" : endpoint.method)
            .fleetFont(.caption2, weight: .semibold, design: .monospaced)
            .fleetOverviewInk(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .frame(minWidth: 54)
            #if HASHFLEET_DESKTOP_ADAPTER
            .fleetCard(padding: 0, fill: tint.opacity(0.11), borderWidth: 0, cornerRadius: 7)
            #else
            .background(tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 7))
            .accessibilityLabel(usesCgminer ? "TCP" : endpoint.isWebSocket ? "WebSocket" : endpoint.method)
            #endif
    }

    @ViewBuilder private var statusLine: some View {
        if let report, let status = checkedStatus {
            #if HASHFLEET_DESKTOP_ADAPTER
            VStack(alignment: .leading, spacing: 4) { checkedDetails(status, date: report.checkedAt) }
            #else
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { checkedDetails(status, date: report.checkedAt) }
                    .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 4) { checkedDetails(status, date: report.checkedAt) }
            }
            #endif
        } else {
            Text(endpoint.isLegacy ? "Legacy endpoint · support unverified" : "Support: unverified on this firmware")
                .fleetFont(.caption2)
                .fleetOverviewInk(FleetTheme.secondary)
        }
    }

    @ViewBuilder private func checkedDetails(_ status: MinerProbeStatus, date: Date) -> some View {
        Text("Detected: \(status.friendlyTitle)")
            .fleetFont(.caption2, weight: .semibold)
            .fleetOverviewInk(status.tint)
        Text(date.formatted(.dateTime.month(.abbreviated).day().hour().minute()))
            .fleetFont(.caption2)
            .fleetOverviewInk(FleetTheme.secondary)
    }
}

#if HASHFLEET_DESKTOP_ADAPTER
/// Only these typed operations have a native result page. The rest of the original
/// catalog is documentation, never an input to the request executor.
enum DesktopMinerEndpointRead: String {
    case info, asic, scoreboard, theme, preflight, dashboardStatistics

    init?(_ endpoint: MinerEndpoint) {
        switch endpoint {
        case .info: self = .info
        case .asic: self = .asic
        case .scoreboard: self = .scoreboard
        case .theme: self = .theme
        case .options: self = .preflight
        case .dashboardStatistics: self = .dashboardStatistics
        default: return nil
        }
    }

    var endpoint: MinerEndpoint {
        switch self {
        case .info: .info
        case .asic: .asic
        case .scoreboard: .scoreboard
        case .theme: .theme
        case .preflight: .options
        case .dashboardStatistics: .dashboardStatistics
        }
    }

    var pageTitle: String {
        self == .theme ? MinerThemeSummary.pageTitle : endpoint.title
    }

    var pageSymbol: String? {
        switch self {
        case .theme: "paintpalette"
        case .scoreboard: "trophy.fill"
        default: nil
        }
    }

    var readLabel: String {
        switch self {
        case .info: "Read system info"
        case .asic: "Read configuration"
        case .scoreboard: "Read scoreboard"
        case .theme: "Read theme"
        case .preflight: "Check capabilities"
        case .dashboardStatistics: "Read dashboard statistics"
        }
    }

    var identifier: String { "endpoint.\(rawValue)" }
}

struct DesktopMinerEndpointReadPage: View {
    let device: MinerDevice
    let store: FleetStore
    let operation: DesktopMinerEndpointRead
    let canRunRead: @MainActor @Sendable () -> Bool
    let client: MinerAPIClient?
    let savedStatistics: DesktopDashboardStatisticsReceipt?
    let statisticsRead: DesktopDashboardStatisticsRead?

    private struct PendingRead {
        let id: UUID
        let task: Task<Void, Never>
    }

    private enum Phase {
        case idle, reading(PendingRead)
        case info(MinerSystemInfoResponse), asic(MinerASICConfiguration), scoreboard([MinerScoreboardRowValue])
        case theme(MinerThemeReading)
        case preflight(MinerAPIPreflightReading)
        case dashboardStatistics(DesktopDashboardStatisticsPage.Result)
        case failed(String)

        var pending: PendingRead? {
            guard case .reading(let request) = self else { return nil }
            return request
        }
    }

    @State private var isMounted = false
    @State private var phase: Phase = .idle

    private var isAllowed: Bool {
        guard !store.isDemo, canRunRead(), MinerEndpointCatalogView.canOpenRead(device: device, store: store) else {
            return false
        }
        if operation == .dashboardStatistics { return statisticsRead?.permits(device) == true }
        return client?.device == device
    }

    var body: some View {
        pageContent
            .fleetOverviewInk(FleetTheme.ink)
            .background(FleetTheme.canvas)
            .onAppear { isMounted = true }
            .onChange(of: isAllowed) { if !isAllowed { resetRead() } }
            .onDisappear {
                isMounted = false
                resetRead()
            }
    }

    @ViewBuilder private var pageContent: some View {
        if operation == .dashboardStatistics {
            DesktopDashboardStatisticsPage(deviceName: device.name,
                readPath: DesktopDashboardStatisticsReceipt.readPath(for: device), result: statisticsResult,
                read: isAllowed ? { @MainActor @Sendable in read() } : nil)
        } else {
            typedEndpointPage
        }
    }

    private var statisticsResult: DesktopDashboardStatisticsPage.Result {
        guard !store.isDemo, canRunRead() else { return .idle }
        switch phase {
        case .reading: return .reading
        case .dashboardStatistics(let result): return result
        default:
            if let savedStatistics, savedStatistics.matches(device) { return .received(savedStatistics) }
            return .idle
        }
    }

    private var typedEndpointPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                desktopEndpointHeading(operation.pageTitle, deviceName: device.name,
                                       id: "\(operation.identifier).title", symbol: operation.pageSymbol)
                requestPanel
                if isAllowed {
                    switch phase {
                    case .idle:
                        status("No response yet", detail: "The miner’s reported values will appear here.")
                    case .reading:
                        status("Waiting for the miner", detail: "Reading \(operation.pageTitle.lowercased()).")
                    case .info(let response):
                        SystemInfoSnapshot(response: response)
                    case .asic(let configuration):
                        ASICConfigurationResults(configuration: configuration)
                    case .scoreboard(let rows):
                        if rows.isEmpty {
                            status("No best shares yet", detail: "The miner returned an empty scoreboard.")
                        } else {
                            MinerScoreboardResults(rows: rows)
                        }
                    case .theme(let reading):
                        MinerThemeSummary(reading: reading)
                    case .preflight(let reading):
                        MinerAPIPreflightSummary(reading: reading)
                    case .failed(let message):
                        status(operation == .preflight ? "Preflight check failed" : "\(operation.pageTitle) read unavailable",
                               detail: message, warning: true)
                    case .dashboardStatistics:
                        EmptyView()
                    }
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
    }

    private var requestPanel: some View {
        let label = switch phase {
        case .idle: operation.readLabel
        case .reading: operation == .preflight ? "Checking…" : "Reading…"
        case .info, .asic, .scoreboard, .theme: "Read again"
        case .preflight: "Check again"
        case .dashboardStatistics: operation.readLabel
        case .failed: operation == .preflight ? "Retry check" : "Retry read"
        }
        // The pinned AppKit button reads its accessible name from a direct text leaf.
        let titleView: @MainActor @Sendable () -> Text = { Text(label) }
        return VStack(alignment: .leading, spacing: 8) {
            Text(operation == .preflight ? "Check this miner" : "Read from this miner").fleetFont(.headline)
            Text(operation.endpoint.id)
                .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                .fleetOverviewInk(FleetTheme.accent)
                .fleetOverviewID("\(operation.identifier).request")
            if isAllowed {
                FleetSensitiveValue(title: "Target address", value: device.address,
                                    identifier: "\(operation.identifier).target")
            } else {
                Text(store.isDemo ? "Reads are disabled in demo mode." : "Reads require an active miner workspace.")
                    .fleetFont(.caption).fleetOverviewInk(FleetTheme.secondary)
                    .fleetOverviewID("\(operation.identifier).disabled")
            }
            Button(action: read, label: titleView)
                .desktopSidebarControl(label, id: "\(operation.identifier).run")
                .frame(minHeight: 44)
                .disabled(!isAllowed || phase.pending != nil)
            if operation == .preflight {
                Text("Inspect the API methods and browser access rules reported by the miner.")
                    .fleetFont(.footnote).fleetOverviewInk(FleetTheme.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 15, border: FleetTheme.separator, cornerRadius: 18)
    }

    private func status(_ title: String, detail: String, warning: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).fleetFont(.headline).fleetOverviewID("\(operation.identifier).status.title", heading: true)
            Text(detail).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
                .fleetOverviewID("\(operation.identifier).status.detail")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 15, border: warning ? FleetTheme.warning.opacity(0.32) : FleetTheme.separator, cornerRadius: 18)
    }

    private func resetRead() {
        if case .idle = phase { return }
        let pending = phase.pending
        phase = .idle
        pending?.task.cancel()
    }

    private func read() {
        guard isMounted, isAllowed, phase.pending == nil else { return }
        let request = UUID()
        let task = Task { @MainActor in
            defer {
                if phase.pending?.id == request { phase = .idle }
            }
            guard !Task.isCancelled, isMounted, isAllowed, phase.pending?.id == request else { return }
            let next: Phase
            do {
                // The original HTTP client rejects redirects. There are no queries, bodies,
                // alternate endpoints, retries or driver fallbacks on this route.
                next = try await performRead()
            } catch MinerAPIError.http(let status, _, _) {
                if operation == .dashboardStatistics {
                    next = .dashboardStatistics(MinerCapabilityProbe.isUnsupportedStatus(status) ? .unavailable : .failed)
                } else {
                    next = .failed(MinerCapabilityProbe.isUnsupportedStatus(status)
                        ? "This firmware doesn’t expose this endpoint (HTTP \(status))."
                        : "The miner returned HTTP \(status). Check the connection and try again.")
                }
            } catch {
                next = operation == .dashboardStatistics ? .dashboardStatistics(.failed)
                    : .failed("Check that the miner’s web interface is reachable, then try again.")
            }
            guard phase.pending?.id == request, !Task.isCancelled, isMounted, isAllowed else { return }
            phase = next
        }
        // The task starts on this same actor after the synchronous button action returns.
        // Publish one state change so the result, button availability and request never disagree.
        phase = .reading(.init(id: request, task: task))
    }

    private func performRead() async throws -> Phase {
        if operation == .dashboardStatistics, let statisticsRead {
            return .dashboardStatistics(.received(try await statisticsRead.read(device)))
        }
        guard let client, client.device == device else { throw MinerAPIError.invalidResponse }
        return switch operation {
        case .info:
            MinerSystemInfoResponse(data: try await client.execute(.info)).map(Phase.info)
                ?? .failed("The miner replied with data that Hash Fleet couldn’t summarize.")
        case .asic:
            MinerASICConfiguration(data: try await client.execute(.asic)).map(Phase.asic)
                ?? .failed("Hash Fleet couldn’t find ASIC configuration fields in the firmware reply.")
        case .scoreboard:
            MinerScoreboardResponse.desktopRows(in: try await client.execute(.scoreboard)).map(Phase.scoreboard)
                ?? .failed("Hash Fleet couldn’t summarize the scoreboard in the firmware reply.")
        case .theme:
            MinerThemeReading(data: try await client.execute(.theme)).map(Phase.theme)
                ?? .failed("Hash Fleet couldn’t find a recognized color scheme or hex swatch in the firmware reply.")
        case .preflight:
            .preflight(MinerAPIPreflightReading(try await client.executePreflight(query: [])))
        case .dashboardStatistics:
            .dashboardStatistics(.failed)
        }
    }
}

@MainActor private func desktopEndpointHeading(_ title: String, deviceName: String, id: String, symbol: String? = nil) -> some View {
    HStack(alignment: .top, spacing: 12) {
        if let symbol {
            FleetOverviewSecondarySymbol(name: symbol)
                .stroke(FleetTheme.accent, style: .init(width: 1.4, cap: .round, join: .round))
                .frame(width: 27, height: 27)
                .desktopDecorativeArtwork()
        } else {
            FleetOverviewGlyph(kind: .controls, tint: FleetTheme.accent, size: 27)
        }
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .desktopTextAccessibility(id: id, isHeading: true)
                .fleetFont(.title2, weight: .bold)
            Text(deviceName).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
        }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .fleetCard(padding: 15, border: FleetTheme.separator, cornerRadius: 18)
}
#endif

#if !HASHFLEET_DESKTOP_ADAPTER
#Preview("Endpoint explorer · demo") {
    let store = FleetStore(defaults: UserDefaults(suiteName: "app.hashfleet.endpoint-catalog-preview")!)
    store.loadDemo()
    return NavigationStack {
        MinerEndpointCatalogView(device: store.devices[0], store: store)
    }
}

/// Shared validation and formatting keeps every mutation on the same review path.
enum MinerRequestSafety {
    static let maximumUploadBytes = 16 * 1_024 * 1_024
    static let maximumJSONBytes = 256 * 1_024

    static func jsonData(_ text: String) throws -> Data {
        let data = Data(text.utf8)
        guard data.count <= maximumJSONBytes else {
            throw MinerToolError.message("JSON is limited to 256 KiB. Use the binary importer for OTA images.")
        }
        let value = try JSONSerialization.jsonObject(with: data)
        guard let object = value as? [String: Any], !object.isEmpty else {
            throw MinerToolError.message("Enter a non-empty JSON object. Only the fields you include will be sent.")
        }
        return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }

    static func pretty(_ data: Data) -> String {
        if let json = try? JSONSerialization.jsonObject(with: data),
            let pretty = try? JSONSerialization.data(
                withJSONObject: json,
                options: [.prettyPrinted, .sortedKeys, .fragmentsAllowed]
            ),
            let text = String(data: pretty, encoding: .utf8) {
            return text
        }
        return String(data: data, encoding: .utf8) ?? "Binary response: \(data.count.formatted()) bytes"
    }

    static func reviewedBody(_ data: Data?) -> String {
        guard let data else { return "No request body" }
        guard (try? JSONSerialization.jsonObject(with: data)) != nil else {
            return "Raw binary image · \(data.count.formatted()) bytes"
        }
        return JSONRedactor.prettyString(from: data)
    }

    static func isWrite(_ endpoint: MinerEndpoint) -> Bool {
        endpoint.isDestructive || !["GET", "OPTIONS"].contains(endpoint.method.uppercased())
    }

    static func isHighRisk(_ endpoint: MinerEndpoint, data: Data?) -> Bool {
        if [.otaFirmware, .otaWWW, .boot].contains(endpoint) { return true }
        guard let data, let object = try? JSONSerialization.jsonObject(with: data) else { return false }
        func containsHardwareField(_ value: Any) -> Bool {
            if let fields = value as? [String: Any] {
                return fields.contains { key, nested in
                    let field = key.lowercased()
                    let isHardware =
                        field != "statsfrequency"
                        && ["corevoltage", "frequency", "overheat", "overclock", "fanspeed", "temptarget"].contains {
                            field.contains($0)
                        }
                    return isHardware || containsHardwareField(nested)
                }
            }
            if let values = value as? [Any] { return values.contains(where: containsHardwareField) }
            return false
        }
        return containsHardwareField(object)
    }

    static func coreVoltage(in data: Data?) -> Double? {
        guard let data, let object = try? JSONSerialization.jsonObject(with: data) else { return nil }

        func find(_ value: Any) -> Double? {
            if let fields = value as? [String: Any] {
                if let number = fields.first(where: { $0.key.lowercased() == "corevoltage" })?.value,
                    let value = number as? NSNumber {
                    return value.doubleValue
                }
                for nested in fields.values {
                    if let value = find(nested) { return value }
                }
            } else if let values = value as? [Any] {
                for nested in values {
                    if let value = find(nested) { return value }
                }
            }
            return nil
        }

        return find(object)
    }
}

enum MinerToolError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self {
        case .message(let text): text
        }
    }
}

struct PendingMinerWrite: Identifiable {
    let id = UUID()
    let endpoint: MinerEndpoint
    let body: Data?
    let query: [URLQueryItem]
    let filename: String?
    var opensExactRequest = true
    var poolSlotDescription: String?
    var highRisk: Bool { MinerRequestSafety.isHighRisk(endpoint, data: body) }
    var hasRequestParameters: Bool { body != nil || !query.isEmpty || filename != nil }
}

extension MinerEndpoint {
    var plainCommandEffect: String? {
        switch self {
        case .pause: "This stops mining on this device until you resume."
        case .resume: "This asks the miner to start hashing again."
        case .identify: "This asks the miner to signal so you can find the physical device."
        case .dismissBlockFound: "This clears the miner’s block-found alert and preserves its block count."
        case .restart: "This restarts the device. Mining and monitoring will be interrupted while it comes back online."
        default: nil
        }
    }
}
#endif
