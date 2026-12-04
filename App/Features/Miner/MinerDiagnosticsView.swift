import SwiftUI
import HashFleetCore

/// Read-only diagnostics shared by the embedded disclosure and the dedicated page.
struct MinerDiagnosticsView: View {
    struct PageContext {
        let minerName: String
        let readingSource: String
    }

    private enum Category: String, CaseIterable {
        case electrical, thermal, performance, pool, system

        var title: String {
            switch self {
            case .electrical: "Electrical & clocks"
            case .thermal: "Thermal & cooling"
            case .performance: "Hashrate & performance"
            case .pool: "Pool & connection"
            case .system: "System & firmware"
            }
        }

        var symbol: String {
            switch self {
            case .electrical: "bolt.fill"
            case .thermal: "thermometer.medium"
            case .performance: "waveform.path"
            case .pool: "network"
            case .system: "cpu"
            }
        }
    }

    let model: MinerDiagnosticsModel
    private let page: PageContext?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title3) private var iconColumnWidth: CGFloat = 28
    @State private var isExpanded: Bool = false
    @State private var category: Category = .electrical

    init(model: MinerDiagnosticsModel, isExpanded: Bool = false, page: PageContext? = nil) {
        self.model = model
        self.page = page
        _isExpanded = State(initialValue: isExpanded)
    }

    var body: some View {
        if let page {
            diagnosticsPage(page)
        } else {
            embeddedDisclosure
        }
    }

    private func diagnosticsPage(_ page: PageContext) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                pageHeader(page)
                #if os(macOS)
                if !dynamicTypeSize.isAccessibilitySize {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: 16) {
                            VStack(alignment: .leading, spacing: 14) {
                                categoryList
                                snapshotNotes
                            }
                            .frame(width: 228)
                            readingCard.frame(minWidth: 350)
                        }
                        compactReadings
                    }
                } else {
                    compactReadings
                }
                #else
                compactReadings
                #endif
            }
            #if os(macOS)
            .fleetPageContainer()
            #else
            .frame(maxWidth: 560)
            .padding(20)
            .frame(maxWidth: .infinity)
            #endif
        }
        .background(FleetTheme.canvas)
        .navigationTitle("Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var compactReadings: some View {
        VStack(alignment: .leading, spacing: 14) {
            categoryMenu
            readingCard
            snapshotNotes
        }
    }

    private var readingCard: some View {
        FleetSettingsCard {
            switch category {
            case .electrical: clocksAndElectricalSection
            case .thermal: thermalAndCoolingSection
            case .performance: hashrateAndPerformanceSection
            case .pool: poolAndConnectionSection
            case .system: systemAndFirmwareSection
            }
        }
    }

    @ViewBuilder private var snapshotNotes: some View {
        if !model.attentionNotes.isEmpty {
            FleetSettingsCard {
                ForEach(model.attentionNotes, id: \.self) { note in
                    Label(note, systemImage: "info.circle")
                        .fleetFont(.footnote)
                        .foregroundStyle(FleetTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    #if os(macOS)
    private var categoryList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Readings")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            ForEach(Category.allCases, id: \.self) { item in
                Button {
                    category = item
                } label: {
                    Label(item.title, systemImage: item.symbol)
                        .fleetFont(.subheadline, weight: .semibold)
                        .foregroundStyle(category == item ? FleetTheme.accent : FleetTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.horizontal, 9)
                        .background(category == item ? FleetTheme.accent.opacity(0.12) : .clear,
                                    in: RoundedRectangle(cornerRadius: 9))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(category == item ? .isSelected : [])
                .accessibilityIdentifier("diagnostics.category.\(item.rawValue)")
            }
        }
        .fleetCard(padding: 12, cornerRadius: 16)
    }
    #endif

    private func pageHeader(_ page: PageContext) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 7) {
                Text(page.minerName)
                    .fleetFont(FleetLayout.isMac ? .title : .title2, weight: .bold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("diagnostics.minerName")
                Text(page.readingSource)
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)

            if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: "stethoscope")
                    .fleetFont(.title2, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 54, height: 54)
                    .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
            }
        }
        .padding(16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private var categoryMenu: some View {
        Menu {
            Picker("Reading category", selection: $category) {
                ForEach(Category.allCases, id: \.self) { item in
                    Label(item.title, systemImage: item.symbol).tag(item)
                }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: category.symbol)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: iconColumnWidth)
                    .accessibilityHidden(true)
                Text(category.title)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .fleetFont(.caption, weight: .semibold)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityHidden(true)
            }
            .fleetFont(.headline)
            .foregroundStyle(FleetTheme.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 48)
            .fleetCard(padding: 0, cornerRadius: 14)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Reading category")
        .accessibilityValue(category.title)
        .accessibilityIdentifier("diagnostics.category")
    }

    private var embeddedDisclosure: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.18)) {
                    isExpanded.toggle()
                }
            } label: {
                header
                    .frame(maxWidth: .infinity, minHeight: 44,
                           maxHeight: isExpanded ? nil : .infinity, alignment: .leading)
                    .padding(16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("detail.diagnosticsDisclosure")
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            .accessibilityHint("Shows or hides read-only diagnostics. Does not change miner settings.")
            if isExpanded {
                VStack(alignment: .leading, spacing: 18) {
                    clocksAndElectricalSection
                    thermalAndCoolingSection
                    hashrateAndPerformanceSection
                    poolAndConnectionSection
                    systemAndFirmwareSection
                }
                .padding([.horizontal, .bottom], 16)
                .padding(.top, 14)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isExpanded ? .topLeading : .leading)
        .fleetCard(padding: 0)
        .accessibilityElement(children: .contain)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "stethoscope")
                .fleetFont(.title3)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: iconColumnWidth)
            VStack(alignment: .leading, spacing: 3) {
                Text("Miner Diagnostics")
                    .fleetFont(.headline)
                    .foregroundStyle(FleetTheme.ink)
                Text("Telemetry, clocks, cooling, energy & pool state")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                // Calm, factual notes listed first so gaps and explicit zero readings are
                // visible even while the section is collapsed. No verdicts, no alarms.
                ForEach(Array(model.attentionNotes.prefix(2)), id: \.self) { note in
                    Label(note, systemImage: "info.circle")
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .fleetFont(.caption, weight: .semibold)
                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                .accessibilityHidden(true)
        }
    }
    // MARK: - Pool & Connection

    private var poolAndConnectionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("POOL & STRATUM CONNECTION", symbol: "network")
            VStack(spacing: 7) {
                diagURLRow(
                    model.pool.activeConnectionTitle,
                    value: model.pool.activeConnectionURL,
                    id: "diagnostics.pool.active"
                )
                if let primary = model.pool.primaryURL {
                    diagURLRow("Primary URL", value: primary, id: "diagnostics.pool.primary.url")
                }
                if let port = model.pool.primaryPort {
                    diagRow("Primary port", value: "\(port)", id: "diagnostics.pool.primary.port")
                }
                if let proto = model.pool.primaryProtocol {
                    diagRow("Primary protocol", value: proto, id: "diagnostics.pool.primary.protocol")
                }
                if let tls = model.pool.primaryTLS {
                    diagRow("Primary TLS", value: tls ? "Enabled" : "Disabled", id: "diagnostics.pool.primary.tls")
                }
                if let fallback = model.pool.fallbackURL {
                    diagURLRow("Fallback URL", value: fallback, id: "diagnostics.pool.fallback.url")
                }
                if let port = model.pool.fallbackPort {
                    diagRow("Fallback port", value: "\(port)", id: "diagnostics.pool.fallback.port")
                }
                if let proto = model.pool.fallbackProtocol {
                    diagRow("Fallback protocol", value: proto, id: "diagnostics.pool.fallback.protocol")
                }
                if let tls = model.pool.fallbackTLS {
                    diagRow("Fallback TLS", value: tls ? "Enabled" : "Disabled", id: "diagnostics.pool.fallback.tls")
                }
                diagRow(
                    "Pool response time",
                    value: model.pool.responseTimeMs
                        .map { "\($0.formatted(.number.precision(.fractionLength(0...1)))) ms" } ?? "Not reported",
                    id: "diagnostics.pool.responseTime"
                )
                if let batch = model.pool.responseShareBatch {
                    diagRow("Response share batch", value: "\(batch)", id: "diagnostics.pool.batch")
                }
                diagRow(
                    "Pool difficulty",
                    value: FleetFormat.difficulty(model.pool.poolDifficulty),
                    id: "diagnostics.pool.difficulty"
                )
                if let info = model.pool.poolConnectionInfo {
                    diagRow("Address family", value: info, id: "diagnostics.pool.connInfo")
                }
            }

            if !model.pool.rejectionReasons.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Rejection reasons:")
                        .fleetFont(.caption, weight: .medium)
                        .foregroundStyle(FleetTheme.ink)
                    ForEach(model.pool.rejectionReasons, id: \.self) { reason in
                        HStack {
                            Text("• \(reason.message)")
                                .fleetFont(.caption)
                                .foregroundStyle(FleetTheme.warning)
                            Spacer()
                            Text("(\(reason.count.formatted()))")
                                .fleetFont(.caption, design: .monospaced).monospacedDigit()
                                .foregroundStyle(FleetTheme.secondary)
                                .fleetNumericUpdate("(\(reason.count.formatted()))", reduceMotion: reduceMotion)
                        }
                    }
                }
                .padding(.top, 4)
                .accessibilityIdentifier("diagnostics.pool.rejectionReasons")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("diagnostics.section.pool")
    }

    // MARK: - System & Firmware

    private var systemAndFirmwareSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("SYSTEM & FIRMWARE", symbol: "cpu")
            VStack(spacing: 7) {
                diagRow("Session uptime",
                    value: MinerDiagnosticsModel.formatDuration(model.system.sessionUptimeSeconds),
                    id: "diagnostics.system.sessionUptime")
                diagRow("Total uptime",
                    value: MinerDiagnosticsModel.formatDuration(model.system.totalUptimeSeconds),
                    id: "diagnostics.system.totalUptime")
                diagRow("Free heap",
                    value: MinerDiagnosticsModel.formatHeapBytes(model.system.freeHeapBytes),
                    id: "diagnostics.system.freeHeap")
                if let cpu = model.system.cpuUsagePercent {
                    diagRow("CPU usage",
                        value: MinerDiagnosticsModel.formatPercentage(cpu, decimals: 1),
                        id: "diagnostics.system.cpu")
                }
                if let reset = model.system.resetReason {
                    diagRow("Last reset reason", value: reset, id: "diagnostics.system.resetReason")
                }
                if let part = model.system.runningPartition {
                    diagRow("Running partition", value: part, id: "diagnostics.system.partition")
                }
                if let fw = model.system.firmwareVersion {
                    diagRow("Firmware version", value: fw, id: "diagnostics.system.firmware")
                }
                if let osVersion = model.system.axeOSVersion {
                    diagRow("AxeOS version", value: osVersion, id: "diagnostics.system.axeOS")
                }
                if let board = model.system.boardVersion {
                    diagRow("Board version", value: board, id: "diagnostics.system.board")
                }
                if let rssi = model.system.wifiRSSI {
                    diagRow("Wi-Fi signal",
                        value: "\(rssi.formatted(.number.precision(.fractionLength(0)))) dBm",
                        id: "diagnostics.system.wifiRSSI")
                }
                if let ssid = model.system.wifiSSID {
                    FleetSensitiveValue(
                        title: "Wi-Fi SSID",
                        value: ssid,
                        identifier: "diagnostics.system.wifiSSID"
                    )
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("diagnostics.section.system")
    }

    // MARK: - Common Row Builders

    @ViewBuilder func sectionHeader(_ title: String, symbol: String) -> some View {
        if page == nil {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .fleetFont(.caption2, weight: .bold)
                Text(title)
                    .font(FleetTheme.mono(10))
                    .tracking(1.5)
            }
            .foregroundStyle(FleetTheme.secondary)
            .padding(.bottom, 2)
        }
    }

    private var stacksRows: Bool { page != nil && dynamicTypeSize.isAccessibilitySize }
    private var rowLayout: AnyLayout {
        stacksRows ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .top))
    }

    func diagRow(_ title: String, value: String, id: String) -> some View {
        rowLayout {
            Text(title)
                .foregroundStyle(FleetTheme.secondary)
            if !stacksRows { Spacer(minLength: 16) }
            Text(value)
                .monospacedDigit()
                .foregroundStyle(FleetTheme.ink)
                .multilineTextAlignment(stacksRows ? .leading : .trailing)
                .textSelection(.enabled)
                .fleetNumericUpdate(value, reduceMotion: reduceMotion)
        }
        .fleetFont(page == nil ? .caption : .subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, page == nil ? 0 : 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    func diagURLRow(_ title: String, value: String, id: String) -> some View {
        rowLayout {
            Text(title)
                .fleetFont(page == nil ? .caption : .subheadline)
                .foregroundStyle(FleetTheme.secondary)
            if !stacksRows { Spacer(minLength: 16) }
            BrowserLink(label: value, rawValue: value, identifier: id,
                        font: page == nil ? .caption : .subheadline, alignment: stacksRows ? .leading : .trailing)
                .multilineTextAlignment(stacksRows ? .leading : .trailing)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, page == nil ? 0 : 4)
        .accessibilityElement(children: .contain)
    }
}

#Preview("Diagnostics") {
    MinerDiagnosticsView(model: MinerDiagnosticsModel(info: MinerInfo(raw: [
        "hostname": .string("Workshop Gamma"),
        "hashrate": .number(1_220_000_000_000),
        "power": .number(19.2),
        "temp": .number(53),
        "fanrpm": .number(2_860),
        "freeHeap": .number(184_320),
        "version": .string("2.12.0")
    ])))
    .padding()
}
