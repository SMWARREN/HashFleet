import Foundation
#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

struct MinerFirmwareTelemetryPage: View {
    let device: MinerDevice
    #if HASHFLEET_DESKTOP_ADAPTER
    @Bindable var store: FleetStore
    @State private var now = Date()
    #else
    let store: FleetStore
    #endif

    private var snapshot: MinerSnapshot? {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        // Keep the detail route open while exercising loss of its telemetry data source.
        if arguments.contains("--ui-testing") && arguments.contains("--ui-test-firmware-snapshot-unavailable") {
            return nil
        }
        #endif
        return store.snapshot(for: device.id)
    }

    init(device: MinerDevice, store: FleetStore) {
        self.device = device
        self.store = store
    }

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        snapshotContent(now: now)
            .task {
                now = Date()
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(MinerSnapshotFreshness.refreshInterval)) }
                    catch { return }
                    now = Date()
                }
            }
            .background(FleetTheme.canvas)
        #else
        TimelineView(.periodic(from: .now, by: MinerSnapshotFreshness.refreshInterval)) { context in
            snapshotContent(now: context.date)
        }
        .navigationTitle("Firmware telemetry")
        .navigationBarTitleDisplayMode(.inline)
        .background(FleetTheme.canvas)
        #endif
    }

    @ViewBuilder private func snapshotContent(now: Date) -> some View {
        if let snapshot, let info = snapshot.info {
            let observedAt = snapshot.completeSnapshotAt ?? snapshot.updatedAt
            ScrollView {
                pageContent {
                    FirmwareTelemetryView(
                        info: info, observedAt: observedAt, minerIdentity: device.id.uuidString,
                        isCached: snapshot.isCached, error: snapshot.error,
                        isReconnecting: snapshot.isReconnecting,
                        freshness: MinerSnapshotFreshness(updatedAt: observedAt, now: now),
                        initiallyExpanded: true
                    )
                }
            }
        } else {
            #if HASHFLEET_DESKTOP_ADAPTER
            ScrollView { pageContent { unavailableNotice } }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            #else
            ViewThatFits(in: .vertical) {
                pageContent { unavailableNotice }.fixedSize(horizontal: false, vertical: true)
                ScrollView { pageContent { unavailableNotice } }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            #endif
        }
    }

    private func pageContent<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            #if HASHFLEET_DESKTOP_ADAPTER
            VStack(alignment: .leading, spacing: 6) {
                Text(device.name).desktopTextAccessibility(id: "detail.firmwareTelemetry.miner", isHeading: true)
                    .fleetFont(.title2, weight: .bold)
                Text(store.isDemo ? "Simulated readings" : "Firmware telemetry · Read only")
                    .fleetFont(.caption, weight: .semibold).foregroundColor(FleetTheme.accent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background { FleetWelcomeLighting(placement: .wideHero) }
            #else
            Text(device.name)
                .fleetFont(.title2, weight: .bold)
                .firmwareHeading("detail.firmwareTelemetry.miner")
            if store.isDemo {
                FirmwareTelemetryLabel(title: "Simulated readings", symbol: "sparkles", tint: FleetTheme.accent)
                    .fleetFont(.caption, weight: .semibold)
            }
            #endif
            content()
        }
        .fleetPageContainer()
    }

    private var unavailableNotice: some View {
        HStack(alignment: .top, spacing: 12) {
            FirmwareTelemetryIcon(symbol: "cpu", tint: FleetTheme.accent, size: 48,
                                  cornerRadius: 13, opacity: 0.12, style: .title2)
            VStack(alignment: .leading, spacing: 5) {
                Text("Firmware readings unavailable")
                    .fleetFont(.title3, weight: .semibold)
                    .fleetOverviewInk(FleetTheme.ink)
                    .firmwareHeading("detail.firmwareTelemetry.unavailable.title")
                Text("Waiting for a snapshot from this miner.")
                    .fleetFont(.subheadline)
                    .fleetOverviewInk(FleetTheme.secondary)
                    .fleetOverviewID("detail.firmwareTelemetry.unavailable.message")
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fleetCard(padding: 16, fill: FleetTheme.surface, border: FleetTheme.separator, cornerRadius: 16)
    }
}

/// Read-only ASIC domain readings and pool selection diagnostics for the current real snapshot.
struct FirmwareTelemetryView: View {
    let info: MinerInfo
    let observedAt: Date?
    let minerIdentity: String
    let isCached: Bool
    let error: String?
    let isReconnecting: Bool
    let freshness: MinerSnapshotFreshness?

    @State private var history = FirmwareTelemetryHistory()
    @State private var isDomainsExpanded: Bool
    #if !HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    #endif

    init(
        info: MinerInfo,
        observedAt: Date?,
        minerIdentity: String,
        isCached: Bool,
        error: String?,
        isReconnecting: Bool,
        freshness: MinerSnapshotFreshness?,
        initiallyExpanded: Bool = false
    ) {
        self.info = info
        self.observedAt = observedAt
        self.minerIdentity = minerIdentity
        self.isCached = isCached
        self.error = error
        self.isReconnecting = isReconnecting
        self.freshness = freshness
        _isDomainsExpanded = State(wrappedValue: initiallyExpanded)
    }

    private var domains: [FirmwareTelemetryDomainSample] {
        info.hashrateDomains.compactMap { item -> FirmwareTelemetryDomainSample? in
            guard item.chipIndex >= 0, item.domainIndex >= 0,
                  item.hashrateGHs.isFinite, item.hashrateGHs >= 0 else { return nil }
            return FirmwareTelemetryDomainSample(
                chipIndex: item.chipIndex,
                domainIndex: item.domainIndex,
                hashrateGHs: item.hashrateGHs,
                nominalHashrateGHs: item.nominalHashrateGHs.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
            )
        }.sorted {
            $0.chipIndex == $1.chipIndex
                ? $0.domainIndex < $1.domainIndex
                : $0.chipIndex < $1.chipIndex
        }
    }

    var body: some View {
        let domains = domains
        VStack(alignment: .leading, spacing: 12) {
            if isRetained {
                retainedNotice
            }
            poolStatus
                #if !HASHFLEET_DESKTOP_ADAPTER
                .accessibilityElement(children: .contain)
                #endif
                .fleetOverviewID("detail.poolDiagnostics")
            if domains.isEmpty {
                missingDomainReadings
            } else {
                domainDisclosure(domains)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .contain)
        #endif
        .fleetOverviewID("detail.firmwareTelemetry")
        .onAppear { recordCurrentSnapshot() }
        .onChange(of: observedAt) { recordCurrentSnapshot() }
        .onChange(of: isCached) { recordCurrentSnapshot() }
        .onChange(of: error) { recordCurrentSnapshot() }
        .onChange(of: isReconnecting) { recordCurrentSnapshot() }
    }

    private var retainedNotice: some View {
        HStack(alignment: .center, spacing: 12) {
            FirmwareTelemetryIcon(symbol: isReconnecting ? "clock.arrow.circlepath" : "clock",
                                  tint: FleetTheme.warning, size: 42, cornerRadius: 12, opacity: 0.14)

            Text(isReconnecting
                 ? "Refreshing. The readings below are retained."
                 : "The readings below are retained from the last available snapshot.")
                .fleetFont(.subheadline, weight: .semibold)
                .fleetOverviewInk(FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .fleetOverviewID("detail.firmwareTelemetry.retained")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 14, fill: FleetTheme.surface,
                   border: FleetTheme.warning.opacity(0.34), cornerRadius: 16)
    }

    private var missingDomainReadings: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                FirmwareTelemetryIcon(symbol: "cpu", tint: FleetTheme.accent, size: 44,
                                      cornerRadius: 12, opacity: 0.11)

                VStack(alignment: .leading, spacing: 5) {
                    Text("Per-domain hashrate unavailable")
                        .fleetFont(.headline)
                        .firmwareHeading("detail.asicTelemetry.unsupported")
                    Text(isRetained
                         ? "The last available snapshot had no hashrate readings for individual chips or domains."
                         : "The latest firmware response had no hashrate readings for individual chips or domains.")
                        .fleetFont(.subheadline)
                        .fleetOverviewInk(FleetTheme.secondary)
                        .fleetOverviewID("detail.asicTelemetry.unsupportedDetail")
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            if let hashrate = FleetMetricTotal.reading(info, keys: FleetTotals.hashrateKeys) {
                #if HASHFLEET_DESKTOP_ADAPTER
                Divider().desktopDecorativeArtwork()
                VStack(alignment: .leading, spacing: 3) {
                    minerTotalLabel
                    minerTotalValue(hashrate)
                        .fleetOverviewID("detail.asicTelemetry.minerTotal")
                }
                #else
                Divider().accessibilityHidden(true)
                LabeledContent {
                    minerTotalValue(hashrate)
                } label: {
                    minerTotalLabel
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("detail.asicTelemetry.minerTotal")
                #endif
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetOverviewInk(FleetTheme.ink)
        .fleetCard(padding: 16, border: FleetTheme.accent.opacity(0.23), cornerRadius: 16)
    }

    private var minerTotalLabel: some View {
        Text(isRetained ? "Last known miner total" : "Miner total hashrate")
            .fleetFont(.subheadline)
            .fleetOverviewInk(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func minerTotalValue(_ hashrate: Double) -> some View {
        Text(FleetFormat.hashrateWithUnit(hashrate))
            .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
            .fleetOverviewInk(FleetTheme.ink)
            .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder private func domainDisclosure(_ domains: [FirmwareTelemetryDomainSample]) -> some View {
        let title = isRetained ? "Last known ASIC hashrate" : "ASIC hashrate"
        let hint = "Shows read-only ASIC chip and domain hashrate readings"
        let detail = "\(domains.count) chip-domain readings · observed GH/s"
        #if HASHFLEET_DESKTOP_ADAPTER
        VStack(alignment: .leading, spacing: 3) {
            Button {
                isDomainsExpanded.toggle()
            } label: {
                HStack(spacing: 8) {
                    FleetOverviewGlyph(kind: isDomainsExpanded ? .up : .down)
                    Text(title).fleetFont(.headline)
                }
            }
            .desktopSidebarControl(title, id: "detail.asicTelemetry.disclosure", help: hint,
                                   status: isDomainsExpanded ? "Expanded" : "Collapsed")
            Text(detail).fleetFont(.caption).fleetOverviewInk(FleetTheme.secondary)
            if isDomainsExpanded { expandedDomains(domains) }
        }
        .fleetCard(padding: 12, border: isRetained ? FleetTheme.warning.opacity(0.24) : FleetTheme.separator,
                   cornerRadius: 16)
        #else
        DisclosureGroup(isExpanded: $isDomainsExpanded) {
            expandedDomains(domains)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                FirmwareTelemetryLabel(title: title, symbol: "cpu", tint: FleetTheme.ink)
                    .fleetFont(.headline)
                Text(detail)
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(isDomainsExpanded ? "Expanded" : "Collapsed")
            .accessibilityHint(hint)
            .accessibilityIdentifier("detail.asicTelemetry.disclosure")
        }
        .tint(FleetTheme.accent)
        .fleetCard(padding: 12, border: isRetained ? FleetTheme.warning.opacity(0.24) : FleetTheme.separator,
                   cornerRadius: 16)
        #endif
    }

    private func expandedDomains(_ domains: [FirmwareTelemetryDomainSample]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if domains.contains(where: { $0.nominalHashrateGHs != nil }) {
                FirmwareTelemetryLabel(title: "Dashed line shows nominal hashrate", symbol: "line.horizontal.3",
                                       tint: FleetTheme.secondary)
                    .fleetFont(.caption2)
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopAdaptiveGrid(domains, minimumWidth: FirmwareTelemetryGridMetrics.minimumTileWidth,
                                columnSpacing: FirmwareTelemetryGridMetrics.spacing,
                                rowSpacing: FirmwareTelemetryGridMetrics.spacing,
                                maximumColumns: FirmwareTelemetryGridMetrics.maximumColumns) { domain in
                domainRow(domain)
            }
            .fleetOverviewID("detail.asicTelemetry.grid")
            #else
            FirmwareTelemetryGridLayout(accessibilitySize: dynamicTypeSize.isAccessibilitySize) {
                ForEach(domains) { domain in domainRow(domain) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("ASIC chip and domain readings")
            .accessibilityIdentifier("detail.asicTelemetry.grid")
            #endif
            Text(
                "Samples run oldest to newest. History resets when the miner, firmware, " +
                "uptime session, or domain layout changes."
            )
            .fleetFont(.caption2)
            .fleetOverviewInk(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 8)
    }

    private func domainRow(_ domain: FirmwareTelemetryDomainSample) -> some View {
        let label = "Chip \(domain.chipIndex + 1) · Domain \(domain.domainIndex + 1)"
        let nominal = domain.nominalHashrateGHs
        let values = history.samples.compactMap { $0.values[domain.id] }
        let graphLabel = "Observed hashrate history for \(label)" + (nominal == nil ? "" : ". Dashed line shows nominal hashrate")
        let graphValue = "\(values.count) observed samples. " + (values.last.map { FleetFormat.measurement($0, unit: "GH/s", decimals: 1) } ?? "No history")
        let sampleCount = values.isEmpty ? "Waiting for fresh readings" : (values.count == 1 ? "1 sample · building trend" : "\(values.count) observed samples")
        return VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .fleetFont(.caption, weight: .semibold)
                .fleetOverviewInk(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(FleetFormat.measurement(domain.hashrateGHs, unit: "GH/s", decimals: 1))
                #if HASHFLEET_DESKTOP_ADAPTER
                .fleetFont(.title3, weight: .bold, design: .monospaced)
                #else
                .fleetFont(.title3, weight: .bold, design: .rounded)
                .monospacedDigit()
                #endif
                .fixedSize(horizontal: false, vertical: true)
            if let nominal, nominal.isFinite, nominal > 0 {
                let percentage = domain.hashrateGHs / nominal * 100
                let reference = "Nominal \(FleetFormat.measurement(nominal, unit: "GH/s", decimals: 1))"
                VStack(alignment: .leading, spacing: 2) {
                    Text(reference)
                    if percentage.isFinite {
                        Text("\(percentage.formatted(.number.precision(.fractionLength(0))))% of nominal")
                            .fleetOverviewInk(FleetTheme.accent)
                    }
                }
                .fleetFont(.caption2)
                .fleetOverviewInk(FleetTheme.secondary)
            } else {
                Text("Nominal reference not reported")
                    .fleetFont(.caption2)
                    .fleetOverviewInk(FleetTheme.secondary)
            }
            FirmwareTelemetrySparkline(
                values: values,
                nominal: domain.nominalHashrateGHs
            )
                .frame(height: 64)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .accessibilityLabel(graphLabel)
                .accessibilityValue(graphValue)
                .accessibilityIdentifier("detail.asicGraph.\(domain.chipIndex).\(domain.domainIndex)")
                #endif
            Text(sampleCount)
                #if HASHFLEET_DESKTOP_ADAPTER
                .desktopTextAccessibility(id: "detail.asicGraph.\(domain.chipIndex).\(domain.domainIndex)",
                                          spokenText: graphLabel + ". " + graphValue)
                #endif
                .fleetFont(.caption2)
                .fleetOverviewInk(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .fleetOverviewID("detail.asicDomain.\(domain.chipIndex).\(domain.domainIndex)")
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .fleetCard(padding: 10, fill: FleetTheme.canvas, border: FleetTheme.separator, cornerRadius: 11)
        #else
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("detail.asicDomain.\(domain.chipIndex).\(domain.domainIndex)")
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 11))
        .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(FleetTheme.separator) }
        #endif
    }

    private var poolStatus: some View {
        let diagnostics = MinerPoolDiagnostics(info: info)
        return VStack(alignment: .leading, spacing: 8) {
            FirmwareTelemetryLabel(title: "Pool connection", symbol: "server.rack", tint: FleetTheme.accent,
                                   headingID: "detail.poolDiagnostics.heading")
                .fleetFont(.headline)
            if let error = diagnostics.primaryError, !error.isEmpty {
                #if HASHFLEET_DESKTOP_ADAPTER
                NetworkDesktopPair(minimumWidth: 230, spacing: 16) {
                    poolSelection(diagnostics)
                } second: {
                    primaryPoolIssue(error)
                }
                #else
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 16) {
                        poolSelection(diagnostics)
                            .frame(minWidth: 230, maxWidth: .infinity, alignment: .leading)
                        primaryPoolIssue(error)
                            .frame(minWidth: 180, maxWidth: .infinity, alignment: .leading)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        poolSelection(diagnostics)
                        primaryPoolIssue(error)
                    }
                }
                #endif
            } else {
                poolSelection(diagnostics)
            }
            if let banner = diagnostics.banner, !banner.isEmpty {
                Text(banner).fleetFont(.footnote).fleetOverviewInk(FleetTheme.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .fleetOverviewID("detail.poolDiagnostics.banner")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 16)
    }

    private func poolSelection(_ diagnostics: MinerPoolDiagnostics) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(fallbackLabel(diagnostics.usingFallback))
                .fleetFont(.subheadline, weight: .semibold)
                .fleetOverviewInk(diagnostics.usingFallback == true ? FleetTheme.warning : FleetTheme.ink)
            Text(diagnostics.transportLabel)
                .fleetFont(.caption)
                .fleetOverviewInk(FleetTheme.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .combine)
        #endif
        .fleetOverviewID("detail.poolDiagnostics.transport")
    }

    private func primaryPoolIssue(_ error: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Primary pool issue").fleetFont(.caption, weight: .semibold)
            Text(error).fleetFont(.caption)
        }
        .fleetOverviewInk(FleetTheme.secondary)
        .fixedSize(horizontal: false, vertical: true)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .combine)
        #endif
        .fleetOverviewID("detail.poolDiagnostics.primaryError")
    }

    private func fallbackLabel(_ usingFallback: Bool?) -> String {
        switch usingFallback {
        case true: "Using fallback pool"
        case false: "Primary pool selected"
        case nil: "Active pool not reported"
        }
    }

    private var isRetained: Bool {
        isCached || error != nil || isReconnecting || freshness?.isStale == true
    }

    private func recordCurrentSnapshot() {
        guard FirmwareTelemetryHistory.mayRecordSample(
            observedAt: observedAt,
            isCached: isCached,
            hasError: error != nil,
            isReconnecting: isReconnecting,
            isStale: freshness?.isStale == true
        ), let observedAt else { return }
        var next = history
        next.record(
            domains: domains,
            observedAt: observedAt,
            identity: "\(minerIdentity)|\(info.macAddress)",
            firmware: info.version.isEmpty ? nil : info.version,
            uptimeSeconds: info.raw["uptimeSeconds"]?.intValue
        )
        if next != history { history = next }
    }
}

private extension View {
    func firmwareHeading(_ id: String) -> some View { fleetOverviewID(id, heading: true) }
}

private struct FirmwareTelemetryLabel: View {
    let title: String
    let symbol: String
    let tint: Color
    var headingID: String?

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        HStack(spacing: 6) {
            FleetOverviewGlyph(kind: symbol == "sparkles" ? .sparkles : (symbol == "server.rack" ? .network : .more), tint: tint)
            if let headingID { Text(title).firmwareHeading(headingID) } else { Text(title) }
        }
        .fleetOverviewInk(tint)
        #else
        Label(title, systemImage: symbol)
            .foregroundStyle(tint)
            .accessibilityAddTraits(headingID == nil ? [] : .isHeader)
        #endif
    }
}

private struct FirmwareTelemetryIcon: View {
    let symbol: String
    let tint: Color
    let size: Double
    let cornerRadius: Double
    let opacity: Double
    var style: Font.TextStyle = .title3

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        FleetOverviewGlyph(kind: symbol == "cpu" ? .controls : .refreshing, tint: tint, size: 20)
            .frame(width: size, height: size)
            .fleetCard(padding: 0, fill: tint.opacity(opacity), border: tint.opacity(0), cornerRadius: cornerRadius)
            .desktopDecorativeArtwork()
        #else
        Image(systemName: symbol)
            .fleetFont(style, weight: .semibold)
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(opacity), in: RoundedRectangle(cornerRadius: cornerRadius))
            .accessibilityHidden(true)
        #endif
    }
}

enum FirmwareTelemetryGridMetrics {
    static let minimumTileWidth: CGFloat = 144
    static let spacing: CGFloat = 12
    static let maximumColumns = 4

    static func columnCount(availableWidth: CGFloat, accessibilitySize: Bool) -> Int {
        guard !accessibilitySize, availableWidth.isFinite else { return 1 }
        let usableWidth = max(availableWidth, 0)
        let count = Int((usableWidth + spacing) / (minimumTileWidth + spacing))
        return min(maximumColumns, max(1, count))
    }
}

#if !HASHFLEET_DESKTOP_ADAPTER
private struct FirmwareTelemetryGridLayout: Layout {
    let accessibilitySize: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let naturalWidth = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let proposedWidth = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? naturalWidth
        let width = max(proposedWidth.isFinite ? proposedWidth : 1, 1)
        let columns = FirmwareTelemetryGridMetrics.columnCount(
            availableWidth: width, accessibilitySize: accessibilitySize
        )
        let tileWidth = (width - CGFloat(columns - 1) * FirmwareTelemetryGridMetrics.spacing) / CGFloat(columns)
        let rowHeights = stride(from: 0, to: subviews.count, by: columns).map { start in
            (start..<min(start + columns, subviews.count)).map { index in
                subviews[index].sizeThatFits(ProposedViewSize(width: tileWidth, height: nil)).height
            }.max() ?? 0
        }
        let height = rowHeights.reduce(0, +)
            + CGFloat(max(0, rowHeights.count - 1)) * FirmwareTelemetryGridMetrics.spacing
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let columns = FirmwareTelemetryGridMetrics.columnCount(
            availableWidth: bounds.width, accessibilitySize: accessibilitySize
        )
        let tileWidth = (bounds.width - CGFloat(columns - 1) * FirmwareTelemetryGridMetrics.spacing) / CGFloat(columns)
        var y = bounds.minY
        for start in stride(from: 0, to: subviews.count, by: columns) {
            let row = start..<min(start + columns, subviews.count)
            let rowHeights = row.map { index in
                subviews[index].sizeThatFits(ProposedViewSize(width: tileWidth, height: nil)).height
            }
            let rowHeight = rowHeights.max() ?? 0
            for (offset, index) in row.enumerated() {
                let x = bounds.minX + CGFloat(offset) * (tileWidth + FirmwareTelemetryGridMetrics.spacing)
                subviews[index].place(
                    at: CGPoint(x: x, y: y),
                    proposal: ProposedViewSize(width: tileWidth, height: rowHeight)
                )
            }
            y += rowHeight + FirmwareTelemetryGridMetrics.spacing
        }
    }
}
#endif
