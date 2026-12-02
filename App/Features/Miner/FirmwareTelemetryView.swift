import SwiftUI
import HashFleetCore

struct MinerFirmwareTelemetryPage: View {
    let device: MinerDevice
    let store: FleetStore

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

    var body: some View {
        TimelineView(.periodic(from: .now, by: MinerSnapshotFreshness.refreshInterval)) { context in
            if let snapshot, let info = snapshot.info {
                let observedAt = snapshot.completeSnapshotAt ?? snapshot.updatedAt
                ScrollView {
                    pageContent {
                        FirmwareTelemetryView(
                            info: info, observedAt: observedAt, minerIdentity: device.id.uuidString,
                            isCached: snapshot.isCached, error: snapshot.error,
                            isReconnecting: snapshot.isReconnecting,
                            freshness: MinerSnapshotFreshness(updatedAt: observedAt, now: context.date),
                            initiallyExpanded: true
                        )
                    }
                }
            } else {
                ViewThatFits(in: .vertical) {
                    pageContent { unavailableNotice }.fixedSize(horizontal: false, vertical: true)
                    ScrollView { pageContent { unavailableNotice } }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .navigationTitle("Firmware telemetry")
        .navigationBarTitleDisplayMode(.inline)
        .background(FleetTheme.canvas)
    }

    private func pageContent<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(device.name)
                .fleetFont(.title2, weight: .bold)
                .accessibilityAddTraits(.isHeader)
            if store.isDemo {
                Label("Simulated readings", systemImage: "sparkles")
                    .fleetFont(.caption, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
            }
            content()
        }
        .fleetPageContainer()
    }

    private var unavailableNotice: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "cpu")
                .fleetFont(.title2, weight: .semibold)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 48, height: 48)
                .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text("Firmware readings unavailable")
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("detail.firmwareTelemetry.unavailable.title")
                Text("Waiting for a snapshot from this miner.")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("detail.firmwareTelemetry.unavailable.message")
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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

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
        _isDomainsExpanded = State(initialValue: initiallyExpanded)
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
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("detail.poolDiagnostics")
            if domains.isEmpty {
                missingDomainReadings
            } else {
                domainDisclosure(domains)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("detail.firmwareTelemetry")
        .onAppear { recordCurrentSnapshot() }
        .onChange(of: observedAt) { _, _ in recordCurrentSnapshot() }
        .onChange(of: isCached) { _, _ in recordCurrentSnapshot() }
        .onChange(of: error) { _, _ in recordCurrentSnapshot() }
        .onChange(of: isReconnecting) { _, _ in recordCurrentSnapshot() }
    }

    private var retainedNotice: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: isReconnecting ? "clock.arrow.circlepath" : "clock")
                .fleetFont(.title3, weight: .semibold)
                .foregroundStyle(FleetTheme.warning)
                .frame(width: 42, height: 42)
                .background(FleetTheme.warning.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)

            Text(isReconnecting
                 ? "Refreshing. The readings below are retained."
                 : "The readings below are retained from the last available snapshot.")
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("detail.firmwareTelemetry.retained")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 14, fill: FleetTheme.surface,
                   border: FleetTheme.warning.opacity(0.34), cornerRadius: 16)
    }

    private var missingDomainReadings: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "cpu")
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(FleetTheme.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 5) {
                    Text("Per-domain hashrate unavailable")
                        .fleetFont(.headline)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("detail.asicTelemetry.unsupported")
                    Text(isRetained
                         ? "The last available snapshot had no hashrate readings for individual chips or domains."
                         : "The latest firmware response had no hashrate readings for individual chips or domains.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityIdentifier("detail.asicTelemetry.unsupportedDetail")
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            if let hashrate = FleetMetricTotal.reading(info, keys: FleetTotals.hashrateKeys) {
                Divider().accessibilityHidden(true)
                LabeledContent {
                    Text(FleetFormat.hashrateWithUnit(hashrate))
                        .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                        .foregroundStyle(FleetTheme.ink)
                        .fixedSize(horizontal: true, vertical: false)
                } label: {
                    Text(isRetained ? "Last known miner total" : "Miner total hashrate")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("detail.asicTelemetry.minerTotal")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(FleetTheme.ink)
        .fleetCard(padding: 16, border: FleetTheme.accent.opacity(0.23), cornerRadius: 16)
    }

    private func domainDisclosure(_ domains: [FirmwareTelemetryDomainSample]) -> some View {
        DisclosureGroup(isExpanded: $isDomainsExpanded) {
            VStack(alignment: .leading, spacing: 10) {
                if domains.contains(where: { $0.nominalHashrateGHs != nil }) {
                    Label("Dashed line shows nominal hashrate", systemImage: "line.horizontal.3")
                        .fleetFont(.caption2)
                        .foregroundStyle(FleetTheme.secondary)
                }
                FirmwareTelemetryGridLayout(accessibilitySize: dynamicTypeSize.isAccessibilitySize) {
                    ForEach(domains) { domain in
                        domainRow(domain)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("ASIC chip and domain readings")
                .accessibilityIdentifier("detail.asicTelemetry.grid")
                Text(
                    "Samples run oldest to newest. History resets when the miner, firmware, " +
                    "uptime session, or domain layout changes."
                )
                    .fleetFont(.caption2)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 8)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Label(isRetained ? "Last known ASIC hashrate" : "ASIC hashrate", systemImage: "cpu")
                    .fleetFont(.headline)
                    .foregroundStyle(FleetTheme.ink)
                Text("\(domains.count) chip-domain readings · observed GH/s")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(isDomainsExpanded ? "Expanded" : "Collapsed")
            .accessibilityHint("Shows read-only ASIC chip and domain hashrate readings")
            .accessibilityIdentifier("detail.asicTelemetry.disclosure")
        }
        .tint(FleetTheme.accent)
        .fleetCard(padding: 12, border: isRetained ? FleetTheme.warning.opacity(0.24) : FleetTheme.separator,
                   cornerRadius: 16)
    }

    private func domainRow(_ domain: FirmwareTelemetryDomainSample) -> some View {
        let label = "Chip \(domain.chipIndex + 1) · Domain \(domain.domainIndex + 1)"
        let nominal = domain.nominalHashrateGHs
        let values = history.samples.compactMap { $0.values[domain.id] }
        return VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(FleetFormat.measurement(domain.hashrateGHs, unit: "GH/s", decimals: 1))
                .fleetFont(.title3, weight: .bold, design: .rounded)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
            if let nominal, nominal.isFinite, nominal > 0 {
                let percentage = domain.hashrateGHs / nominal * 100
                let reference = "Nominal \(FleetFormat.measurement(nominal, unit: "GH/s", decimals: 1))"
                VStack(alignment: .leading, spacing: 2) {
                    Text(reference)
                    if percentage.isFinite {
                        Text("\(percentage.formatted(.number.precision(.fractionLength(0))))% of nominal")
                            .foregroundStyle(FleetTheme.accent)
                    }
                }
                .fleetFont(.caption2)
                .foregroundStyle(FleetTheme.secondary)
            } else {
                Text("Nominal reference not reported")
                    .fleetFont(.caption2)
                    .foregroundStyle(FleetTheme.secondary)
            }
            FirmwareTelemetrySparkline(
                values: values,
                nominal: domain.nominalHashrateGHs
            )
                .frame(height: 64)
                .accessibilityLabel("Observed hashrate history for \(label)" + (nominal == nil ? "" : ". Dashed line shows nominal hashrate"))
                .accessibilityValue("\(values.count) observed samples. " + (values.last.map { FleetFormat.measurement($0, unit: "GH/s", decimals: 1) } ?? "No history"))
                .accessibilityIdentifier("detail.asicGraph.\(domain.chipIndex).\(domain.domainIndex)")
            Text(values.isEmpty ? "Waiting for fresh readings" : (values.count == 1 ? "1 sample · building trend" : "\(values.count) observed samples"))
                .fleetFont(.caption2)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("detail.asicDomain.\(domain.chipIndex).\(domain.domainIndex)")
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 11))
        .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(FleetTheme.separator) }
    }

    private var poolStatus: some View {
        let diagnostics = MinerPoolDiagnostics(info: info)
        return VStack(alignment: .leading, spacing: 8) {
            Label("Pool connection", systemImage: "server.rack")
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.accent)
                .accessibilityAddTraits(.isHeader)
            if let error = diagnostics.primaryError, !error.isEmpty {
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
            } else {
                poolSelection(diagnostics)
            }
            if let banner = diagnostics.banner, !banner.isEmpty {
                Text(banner).fleetFont(.footnote).foregroundStyle(FleetTheme.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("detail.poolDiagnostics.banner")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 16)
    }

    private func poolSelection(_ diagnostics: MinerPoolDiagnostics) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(fallbackLabel(diagnostics.usingFallback))
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(diagnostics.usingFallback == true ? FleetTheme.warning : FleetTheme.ink)
            Text(diagnostics.transportLabel)
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("detail.poolDiagnostics.transport")
    }

    private func primaryPoolIssue(_ error: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Primary pool issue").fleetFont(.caption, weight: .semibold)
            Text(error).fleetFont(.caption)
        }
        .foregroundStyle(FleetTheme.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("detail.poolDiagnostics.primaryError")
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
        history.record(
            domains: domains,
            observedAt: observedAt,
            identity: "\(minerIdentity)|\(info.macAddress)",
            firmware: info.version.isEmpty ? nil : info.version,
            uptimeSeconds: info.raw["uptimeSeconds"]?.intValue
        )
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
