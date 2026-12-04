import SwiftUI
import HashFleetCore

struct MinerEndpointCatalogView: View {
    let device: MinerDevice
    @Bindable var store: FleetStore
    var insights: MiningInsightsStore?

    @State private var search = ""
    @State private var scope: Scope = .all
    @Environment(\.dynamicTypeSize) private var textSize

    private enum Scope: String, CaseIterable {
        case all = "All"
        case reads = "Reads"
        case writes = "Writes"
    }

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

    private var report: MinerCapabilityReport? {
        store.isDemo ? nil : store.capabilities.reports[device.id]
    }

    private var usesReadOnlyDriver: Bool {
        let info = store.snapshot(for: device.id)?.info
        return !store.isDemo && store.minerDriverCapabilities(for: device, info: info).isReadOnly
    }

    private var matchingEndpoints: [MinerEndpoint] {
        let terms = search.split(whereSeparator: \.isWhitespace)
        let endpoints: [MinerEndpoint] = usesReadOnlyDriver ? [.info] : MinerEndpoint.catalog
        return endpoints.filter { endpoint in
            let text = usesReadOnlyDriver ? "TCP cgminer \(endpoint.title)"
                : "\(endpoint.method) \(endpoint.path) \(endpoint.title)"
            return terms.allSatisfy { text.localizedCaseInsensitiveContains($0) }
        }
    }

    var body: some View {
        let matches = matchingEndpoints
        let reads = scope == .writes && !usesReadOnlyDriver ? [] : matches.filter { !$0.isDestructive }
        let writes = scope == .reads || usesReadOnlyDriver ? [] : matches.filter(\.isDestructive)

        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    MinerToolMasthead(title: "Endpoint explorer", deviceName: device.name,
                                      symbol: "terminal", identifier: "endpointCatalog.title")
                        .id("endpointCatalog.top")
                    filterPanel(count: reads.count + writes.count)
                    if reads.isEmpty && writes.isEmpty {
                        emptyState
                    } else {
                        FleetMinerDetailGrid(maximumColumns: FleetLayout.isMac && !textSize.isAccessibilitySize ? 2 : 1,
                                             minimumColumnWidth: 330, spacing: 12) {
                            if !reads.isEmpty { operations(reads, writes: false) }
                            if !writes.isEmpty { operations(writes, writes: true) }
                        }
                    }
                }
                .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
            }
            .fleetEditingScroll()
            .onChange(of: search) { _, _ in scroll.scrollTo("endpointCatalog.top", anchor: .top) }
        }
        .navigationTitle("Endpoint explorer")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, placement: FleetToolbarLocation.search, prompt: "Find path, method, or operation")
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .toolbar {
            ToolbarItem(placement: .principal) {
                MinerNavigationTitle(pageTitle: "Endpoint explorer")
            }
        }
        .environment(\.minerNavigationIdentity, navigationIdentity)
    }

    private func filterPanel(count: Int) -> some View {
        MinerToolCommand {
            VStack(alignment: .leading, spacing: 5) {
                Text("Firmware-dependent capabilities")
                    .fleetFont(.headline)
                    .foregroundStyle(FleetTheme.ink)
                Text("Open an operation to inspect its request.")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
                if store.isDemo {
                    Label("Demo mode previews operations without sending requests.", systemImage: "lock.fill")
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 4) {
                if !usesReadOnlyDriver {
                    Picker("Endpoint category", selection: $scope) {
                        ForEach(Scope.allCases, id: \.self) { choice in
                            Text(choice.rawValue).tag(choice)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize(horizontal: FleetLayout.isMac, vertical: false)
                    .accessibilityIdentifier("endpointCatalog.scope")
                }

                Text(count == 1 ? "1 operation" : "\(count) operations")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("endpointCatalog.count")
            }
            .frame(maxWidth: FleetLayout.isMac ? 300 : .infinity, alignment: .trailing)
        }
        .fleetCard(padding: 15, border: FleetTheme.separator, cornerRadius: 18)
    }

    private var emptyState: some View {
        MinerToolCommand {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 5) {
                    Text("No matching endpoints")
                        .fleetFont(.title3, weight: .semibold)
                        .foregroundStyle(FleetTheme.ink)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("endpointCatalog.empty.title")
                    Text("Try a different method, path, or operation name.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityIdentifier("endpointCatalog.empty.guidance")
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button("Clear search") { search = "" }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: !FleetLayout.isMac))
                .accessibilityIdentifier("endpointCatalog.clear")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 16, fill: FleetTheme.surface, border: FleetTheme.accent.opacity(0.24), cornerRadius: 18)
    }

    private func operations(_ endpoints: [MinerEndpoint], writes: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Label(writes ? "Write endpoints" : "Read endpoints",
                          systemImage: writes ? "square.and.pencil" : "arrow.down.to.line")
                        .fleetFont(.headline)
                        .foregroundStyle(FleetTheme.ink)
                        .accessibilityAddTraits(.isHeader)
                    if !usesReadOnlyDriver {
                        Text(writes ? "Writes always require exact review." : "Read requests and live streams.")
                            .fleetFont(.caption)
                            .foregroundStyle(writes ? FleetTheme.accent : FleetTheme.secondary)
                    }
                }
                Spacer(minLength: 4)
                Text(endpoints.count.formatted())
                    .fleetFont(.caption, weight: .semibold, design: .monospaced)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityLabel("\(endpoints.count) endpoints")
            }
            .padding(.bottom, 10)

            ForEach(endpoints) { endpoint in
                Divider().overlay(FleetTheme.separator)
                endpointLink(endpoint)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: 15, border: FleetTheme.separator, cornerRadius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(writes ? "endpointCatalog.writes" : "endpointCatalog.reads")
    }

    private func endpointLink(_ endpoint: MinerEndpoint) -> some View {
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
    }
}

private struct MinerCatalogEndpointRow: View {
    let endpoint: MinerEndpoint
    let report: MinerCapabilityReport?
    let usesCgminer: Bool
    @Environment(\.dynamicTypeSize) private var textSize

    private var checkedStatus: MinerProbeStatus? {
        switch endpoint {
        case .info: report?.infoStatus
        case .asic: report?.asicStatus
        default: nil
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            let layout = textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 7))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
            layout {
                methodBadge
                VStack(alignment: .leading, spacing: 4) {
                    Text(endpoint.title)
                        .fleetFont(.subheadline, weight: .semibold)
                        .foregroundStyle(FleetTheme.ink)
                    Text(usesCgminer ? "cgminer" : endpoint.path)
                        .fleetFont(.caption, design: .monospaced)
                        .foregroundStyle(FleetTheme.secondary)
                    statusLine
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Image(systemName: "chevron.right")
                .fleetFont(.caption2, weight: .semibold)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 11)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private var methodBadge: some View {
        let tint = endpoint.isDestructive ? FleetTheme.accent : FleetTheme.positive
        return Text(usesCgminer ? "TCP" : endpoint.isWebSocket ? "WS" : endpoint.method)
            .fleetFont(.caption2, weight: .semibold, design: .monospaced)
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .frame(minWidth: 54)
            .background(tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 7))
            .accessibilityLabel(usesCgminer ? "TCP" : endpoint.isWebSocket ? "WebSocket" : endpoint.method)
    }

    @ViewBuilder private var statusLine: some View {
        if let report, let status = checkedStatus {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { checkedDetails(status, date: report.checkedAt) }
                    .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 4) { checkedDetails(status, date: report.checkedAt) }
            }
        } else {
            Text(endpoint.isLegacy ? "Legacy endpoint · support unverified" : "Support: unverified on this firmware")
                .fleetFont(.caption2)
                .foregroundStyle(FleetTheme.secondary)
        }
    }

    @ViewBuilder private func checkedDetails(_ status: MinerProbeStatus, date: Date) -> some View {
        Text("Detected: \(status.friendlyTitle)")
            .fleetFont(.caption2, weight: .semibold)
            .foregroundStyle(status.tint)
        Text(date, format: .dateTime.month(.abbreviated).day().hour().minute())
            .fleetFont(.caption2)
            .foregroundStyle(FleetTheme.secondary)
    }
}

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
