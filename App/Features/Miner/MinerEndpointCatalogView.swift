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

    func operations(_ endpoints: [MinerEndpoint], writes: Bool) -> some View {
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
