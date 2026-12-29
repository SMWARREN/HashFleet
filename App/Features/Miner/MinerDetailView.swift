#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
import Foundation
import HashFleetCore

/// The desktop detail shares the original status, history and local inventory management.
/// It deliberately exposes no hardware-setting writes.
struct MinerDetailView: View {
    let device: MinerDevice
    @Bindable var store: FleetStore
    var insights: MiningInsightsStore?
    var liveConnectionError: String?
    var isLive: Bool
    let allowsSavedHistory: Bool
    let allowsExternalData: Bool
    let onOpenFirmwareTelemetry: (@MainActor @Sendable () -> Void)?
    let onOpenDiagnostics: (@MainActor @Sendable () -> Void)?
    let onOpenCompatibility: (@MainActor @Sendable () -> Void)?
    let onOpenGeneralSettings: (@MainActor @Sendable () -> Void)?
    let onOpenMinerSettings: (@MainActor @Sendable () -> Void)?
    let onOpenEndpointExplorer: (@MainActor @Sendable () -> Void)?
    let onOpenLocalManagement: (@MainActor @Sendable (MinerLocalManagementAction) -> Void)?
    @State var showsCooling = false
    @State private var singleColumn = false
    @Environment(\.desktopTextScale) private var textScale

    private var currentDevice: MinerDevice {
        store.devices.first(where: { $0.id == device.id }) ?? device
    }

    private var currentSnapshot: MinerSnapshot? {
        store.snapshot(for: device.id)
    }

    init(
        device: MinerDevice,
        store: FleetStore,
        insights: MiningInsightsStore? = nil,
        liveConnectionError: String? = nil,
        isLive: Bool = false,
        allowsSavedHistory: Bool = false,
        allowsExternalData: Bool = false,
        onOpenFirmwareTelemetry: (@MainActor @Sendable () -> Void)? = nil,
        onOpenDiagnostics: (@MainActor @Sendable () -> Void)? = nil,
        onOpenCompatibility: (@MainActor @Sendable () -> Void)? = nil,
        onOpenGeneralSettings: (@MainActor @Sendable () -> Void)? = nil,
        onOpenMinerSettings: (@MainActor @Sendable () -> Void)? = nil,
        onOpenEndpointExplorer: (@MainActor @Sendable () -> Void)? = nil,
        onOpenLocalManagement: (@MainActor @Sendable (MinerLocalManagementAction) -> Void)? = nil
    ) {
        self.device = device
        self.store = store
        self.insights = insights
        self.liveConnectionError = liveConnectionError
        self.isLive = isLive
        self.allowsSavedHistory = allowsSavedHistory
        self.allowsExternalData = allowsExternalData
        self.onOpenFirmwareTelemetry = onOpenFirmwareTelemetry
        self.onOpenDiagnostics = onOpenDiagnostics
        self.onOpenCompatibility = onOpenCompatibility
        self.onOpenGeneralSettings = onOpenGeneralSettings
        self.onOpenMinerSettings = onOpenMinerSettings
        self.onOpenEndpointExplorer = onOpenEndpointExplorer
        self.onOpenLocalManagement = onOpenLocalManagement
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if currentDevice.kind != .xmrig {
                    HStack {
                        if store.isDemo {
                            Text("Demo · read only").fleetFont(.caption, weight: .semibold).foregroundColor(FleetTheme.accent)
                        }
                        Spacer()
                        if textScale < 1.5 {
                            DesktopMinerPill(title: singleColumn ? "1 column" : "2 columns", id: "detail.macColumns", glyph: .columns) {
                                singleColumn.toggle()
                            }
                        }
                    }
                }
                MinerOverviewCard(
                    device: currentDevice,
                    snapshot: currentSnapshot,
                    isDemo: store.isDemo,
                    isLive: isLive,
                    liveConnectionError: liveConnectionError,
                    marketData: insights?.coinMarkets ?? [:],
                    detailHero: currentDevice.kind != .xmrig
                )
                .fleetOverviewID("detail.readings")

                FleetHistoryCard(
                    devices: [currentDevice],
                    snapshots: store.snapshots(for: [device.id]),
                    isDemo: store.isDemo,
                    initialDisplay: .miners,
                    isMinerDetail: true,
                    dashboardMode: store.preferences.dashboardMode,
                    numberFirst: currentDevice.kind != .xmrig,
                    allowsSavedHistory: allowsSavedHistory
                )
                .fleetOverviewID("detail.history")

                if let info = currentSnapshot?.info {
                    if currentDevice.kind != .xmrig {
                        DesktopMinerActivity(history: currentSnapshot?.history ?? [])
                        desktopReadingCards(info, columns: singleColumn || textScale >= 1.5 ? 1 : 2)
                    }
                    if let onOpenFirmwareTelemetry {
                        DesktopMinerLink(title: "Firmware telemetry", subtitle: "ASIC hashrate and pool connection",
                                         id: "detail.firmwareTelemetry.open", icon: .network, action: onOpenFirmwareTelemetry)
                    } else {
                        firmwareTelemetryView(info)
                    }
                    if let onOpenDiagnostics, currentDevice.kind != .xmrig {
                        DesktopMinerLink(title: "Diagnostics", subtitle: "Clocks, cooling, energy and pool state",
                                         id: "detail.diagnostics", icon: .controls, action: onOpenDiagnostics)
                    }
                    if currentDevice.kind != .xmrig {
                        coolingCard(info).fleetTourTarget("guide.cooling")
                    }
                    identity(info).fleetCard(padding: 16)
                    poolsSection
                } else {
                    Text("Firmware readings, identity, and pool configuration are unavailable until a snapshot is stored.")
                        .fleetOverviewID("detail.readOnlySectionsUnavailable")
                }

                #if DEBUG
                if let lab = store.virtualSettings, !store.isDemo, lab.permits(currentDevice) {
                    VirtualSettingsPanel(lab: lab, store: store, device: currentDevice)
                }
                #endif
                settingsLinks
                fleetManagementControls

                Text("Device-setting changes are not available on Windows yet.")
                    .fleetFont(.caption)
                    .foregroundColor(FleetTheme.secondary)
                    .desktopSidebarText(id: "detail.controlsUnavailable")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fleetPageContainer(compactMaxWidth: FleetLayout.compactDetailWidth)
        }
        .background(FleetTheme.canvas)
    }

    @ViewBuilder private var settingsLinks: some View {
        if let onOpenMinerSettings, currentDevice.kind == .espMiner {
            DesktopMinerLink(title: "Miner settings", subtitle: "Opens settings for review. No change is sent.",
                             id: "detail.previewControls.settings", icon: .settings, action: onOpenMinerSettings)
                .fleetTourTarget("guide.minerSettings")
        }
        if let onOpenGeneralSettings, MinerGeneralSettingsReadingsPage.isAvailable(for: currentDevice) {
            DesktopMinerLink(title: "General settings", subtitle: "Read the reported hostname and on-device history interval.",
                             id: "detail.generalSettings", icon: .settings, action: onOpenGeneralSettings)
        }
        if let onOpenCompatibility, currentDevice.kind == .espMiner {
            DesktopMinerLink(title: "Check compatibility", subtitle: "Review which read-only firmware endpoints are supported.",
                             id: "detail.compatibility", icon: .check, action: onOpenCompatibility)
        }
        if let onOpenEndpointExplorer, currentDevice.kind == .espMiner {
            DesktopMinerLink(title: "Endpoint explorer", subtitle: "Browse operations and inspect supported read-only firmware requests.",
                             id: "detail.endpointExplorer", icon: .find, action: onOpenEndpointExplorer)
        }
    }
}

struct DesktopMinerActivity: View {
    let history: [HashratePoint]

    /// The most recent 24 clock hours, based only on retained readings. An empty
    /// hour isn't evidence that the miner was off or running at zero.
    static func buckets(_ points: [HashratePoint], now: Date, calendar: Calendar = .current) -> [Int] {
        var result = Array(repeating: -1, count: 24)
        guard let hour = calendar.dateInterval(of: .hour, for: now) else { return result }
        let start = hour.start.addingTimeInterval(-23 * 3600)
        for point in points where point.date >= start && point.date <= now && point.value.isFinite && point.value >= 0 {
            let index = Int(point.date.timeIntervalSince(start) / 3600)
            guard result.indices.contains(index) else { continue }
            result[index] = max(result[index], point.value > 0 ? 1 : 0)
        }
        return result
    }

    var body: some View {
        let hours = Self.buckets(history, now: Date())
        let hashing = hours.filter { $0 > 0 }.count
        let zero = hours.filter { $0 == 0 }.count
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mining activity").fleetFont(.headline, weight: .semibold)
                    Text("Last 24 hours").fleetFont(.caption).foregroundColor(FleetTheme.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(hashing) / 24").fleetFont(.headline, weight: .semibold, design: .monospaced)
                    Text("Hours hashing").fleetFont(.caption).foregroundColor(FleetTheme.secondary)
                }
            }
            HStack(spacing: 3) {
                ForEach(Array(hours.indices), id: \.self) { index in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(hours[index] > 0 ? FleetTheme.positive : hours[index] == 0 ? FleetTheme.accent : FleetTheme.ink.opacity(0.10))
                        .frame(maxWidth: .infinity, minHeight: 17, maxHeight: 17)
                }
            }
            Text("Hashing · \(hashing)    Zero hashrate · \(zero)    No readings · \(24 - zero - hashing)")
                .fleetFont(.caption).foregroundColor(FleetTheme.secondary)
        }
        .fleetCard(padding: 16, cornerRadius: 20)
        .fleetOverviewID("detail.uptimeHeatmap")
    }
}

/// A single native button and focus stop for the entire navigation surface.
struct DesktopMinerLink: View {
    let title: String
    let subtitle: String
    let id: String
    let icon: FleetOverviewGlyph.Kind
    var expanded: Bool? = nil
    let action: @MainActor @Sendable () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                FleetOverviewGlyph(kind: icon, tint: FleetTheme.accent, size: 20)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).fleetFont(.headline, weight: .semibold).foregroundColor(FleetTheme.ink)
                    Text(subtitle).fleetFont(.caption).foregroundColor(FleetTheme.secondary)
                }
                Spacer(minLength: 8)
                if let expanded {
                    FleetOverviewGlyph(kind: expanded ? .up : .down, tint: FleetTheme.secondary)
                } else {
                    DetailChevron().stroke(FleetTheme.secondary, style: .init(width: 1.6, cap: .round, join: .round))
                        .frame(width: 12, height: 12).desktopDecorativeArtwork()
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .fleetCard(padding: 14, cornerRadius: 20)
        }
        .desktopSidebarControl(title, id: id, help: subtitle,
                               status: expanded.map { $0 ? "Expanded" : "Collapsed" } ?? "")
        .buttonStyle(.plain)
    }

    private struct DetailChevron: Shape {
        func path(in rect: Path.Rect) -> Path {
            Path().move(to: .init(rect.x + 3, rect.y + 1))
                .addLine(to: .init(rect.x + 8, rect.y + 6))
                .addLine(to: .init(rect.x + 3, rect.y + 11))
        }
    }
}

struct DesktopMinerPill: View {
    let title: String
    let id: String
    var primary = false
    var glyph: FleetOverviewGlyph.Kind? = nil
    let action: @MainActor @Sendable () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let glyph { FleetOverviewGlyph(kind: glyph, size: 14) }
                Text(title).fleetFont(.caption, weight: .semibold)
                    .foregroundColor(primary ? FleetTheme.canvas : FleetTheme.ink)
            }
            .padding(.horizontal, 12).frame(minHeight: 30)
            .background { Capsule().fill(primary ? FleetTheme.accent : FleetTheme.ink.opacity(0.09)) }
            .frame(minWidth: 44, minHeight: 44)
        }
        .desktopSidebarControl(title, id: id).buttonStyle(.plain)
    }
}

#if DEBUG
struct VirtualSettingsPanel: View {
    let lab: VirtualMinerSettings
    let store: FleetStore
    let device: MinerDevice
    @State var draft: VirtualMinerSettings.Value?
    @State var prior = VirtualMinerSettings.Value()
    @State var message = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Virtual miner settings").fleetFont(.headline, weight: .semibold)
            Text("Simulator only. No hardware changes or pool connections.").fleetFont(.caption)
            Text("Saved: " + lab.current.summary).desktopSidebarText(id: "virtual.saved")
            if let value = draft {
                Text("Proposed: " + value.summary).desktopSidebarText(id: "virtual.proposed")
                HStack {
                    DesktopMinerPill(title: "−1 °C", id: "virtual.lower") { draft?.target = max(35, value.target - 1) }
                    DesktopMinerPill(title: "+1 °C", id: "virtual.raise") { draft?.target = min(66, value.target + 1) }
                    DesktopMinerPill(title: "Switch pool", id: "virtual.pool") { draft?.backup.toggle() }
                }
                HStack {
                    DesktopMinerPill(title: "Cancel", id: "virtual.cancel") { draft = nil }
                    DesktopMinerPill(title: "Apply to simulator", id: "virtual.apply", primary: true) {
                        if !store.isDemo, store.devices.contains(device), store.virtualSettings === lab,
                           lab.apply(value, replacing: prior, for: device) {
                            message = "Saved to the simulator."
                            Task { await store.refresh() }
                        } else { message = "Settings changed. Reopen the editor." }
                        draft = nil
                    }
                }
            } else {
                DesktopMinerPill(title: "Edit virtual settings", id: "virtual.edit", glyph: .controls) {
                    prior = lab.current
                    draft = lab.current
                    message = ""
                }
                if !message.isEmpty { Text(message).fleetFont(.caption) }
            }
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background { RoundedRectangle(cornerRadius: 16).fill(FleetTheme.surface) }
    }
}
#endif
#else
import SwiftUI
import HashFleetCore

/// The per-device workspace. Opening this screen never changes miner settings.
///
/// Layout intent: the readings a person opened the miner for come first and stay within the initial
/// viewport on a phone. Explanations, identifiers and every existing tool are still present, moved
/// into collapsed sections rather than deleted, so nothing that was reachable before became
/// unreachable and no safety wording was dropped.
struct MinerDetailView: View {
    @Environment(\.fleetGuidedDemo) private var guidedDemo
    @Environment(\.fleetGuidedEssentials) var guidedEssentials
    let device: MinerDevice
    @Bindable var store: FleetStore
    // No @Environment(\.dismiss) here. Its value changes whenever this page's stack pushes or pops a
    // child, so reading it in this large body re-rendered the whole detail page in a loop with the
    // pushed child (Raw API froze the Mac app at 100% CPU, 2026-11-06). Removal reads it in
    // the local management presentation modifier only.
    /// Shared public-data store, passed through to settings. Optional so existing call sites keep
    /// working and so this screen never creates its own network-capable store.
    var insights: MiningInsightsStore?
    /// Non-fatal live-stream failure while the last HTTP snapshot remains usable.
    var liveConnectionError: String?
    /// True when this detail view is backed by the miner's foreground WebSocket stream.
    var isLive: Bool = false
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    #if !os(macOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif
    var usesCompactHorizontalLayout: Bool {
        #if os(macOS)
        false
        #else
        horizontalSizeClass == .compact
        #endif
    }
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @ScaledMetric(relativeTo: .caption) var coolingComparisonLabelWidth: CGFloat = 96
    @ScaledMetric(relativeTo: .title3) var detailIconColumnWidth: CGFloat = 30
    @State var showsCooling = true
    @State var showsTuning = true
    @State var showsAdvancedTools = false
    @State var showsSecondaryReadings = false
    @State var showsIdentity = false
    @State var showsPools = false
    @State var isNoticeSilenced = false
    @State var showsRemoveConfirmation = false
    @State var showsRenamePrompt = false
    @State var previewQuickActionResult: MinerDetailQuickAction?
    @State var liveQuickAction = MinerInlineActionState()
    #if !os(macOS)
    @State var tuningSessionRoute: MinerDevice?
    @State var compactEndpointRoute: MinerEndpoint?
    #endif
    private static let macDetailColumnLimitKey = "detail.responsiveColumnLimit"
    @AppStorage(MinerDetailView.macDetailColumnLimitKey) private var macDetailColumns = 0
    /// Measured content width. Drives the adaptive arrangement on iPad and Mac windows.
    @State var contentWidth: CGFloat = 0

    /// Observes only this miner, so other miners' live frames do not rebuild this page.
    var snapshot: MinerSnapshot? { store.snapshot(for: device.id) }
    var info: MinerInfo? { snapshot?.info }
    var currentDevice: MinerDevice { store.devices.first(where: { $0.id == device.id }) ?? device }
    var isXMRig: Bool { currentDevice.kind == .xmrig }
    var dashboardMode: FleetPreferences.DashboardMode { guidedDemo && !guidedEssentials ? .full : store.preferences.dashboardMode }
    var usesNumberFirstDetail: Bool {
        #if os(macOS)
        !store.isPoolIconDemo && (!guidedDemo || guidedEssentials) && !isXMRig
            && !showsClassicDetailForTesting
        #else
        (guidedEssentials || (store.isDemo ? NumberFirstPreview.minerDetail : NumberFirstPreview.usesLivePhoneLayouts))
            && !store.isPoolIconDemo && (!guidedDemo || guidedEssentials)
            && usesCompactHorizontalLayout && !isXMRig
        #endif
    }

    var miningCoin: MiningPoolCoin? {
        MinerMiningContext.resolve(info: info).pool?.coin
    }

    var miningMarket: CoinGeckoMarket? {
        miningCoin.flatMap { insights?.coinMarkets[$0] }
    }

    var navigationIdentity: MinerNavigationIdentity {
        // One pool resolution per body pass (previously three: here, miningCoin, miningMarket).
        let context = MinerMiningContext.resolve(info: info)
        let coin = context.pool?.coin
        return MinerNavigationIdentity(
            deviceName: currentDevice.name,
            poolName: context.pool == nil ? nil : context.providerLabel,
            coin: coin,
            market: coin.flatMap { insights?.coinMarkets[$0] }
        )
    }

    init(
        device: MinerDevice,
        store: FleetStore,
        insights: MiningInsightsStore? = nil,
        liveConnectionError: String? = nil,
        isLive: Bool = false
    ) {
        self.device = device
        self.store = store
        self.insights = insights
        self.liveConnectionError = liveConnectionError
        self.isLive = isLive
        _macDetailColumns = AppStorage(wrappedValue: 0, Self.macDetailColumnLimitKey, store: store.defaults)
    }

    #if DEBUG
    /// Seeds the identity disclosure for offline evaluation.
    init(device: MinerDevice, store: FleetStore, showsIdentity: Bool) {
        self.init(device: device, store: store)
        _showsIdentity = State(initialValue: showsIdentity)
    }
    #endif

    var body: some View {
        if FleetReleaseFeatures.includes(currentDevice.kind) || store.isXMRigReviewFixture {
            releasedContent
        } else {
            ContentUnavailableView(
                "Miner unavailable in this release",
                systemImage: "cpu",
                description: Text("Your saved configuration is retained for a future release.")
            )
        }
    }

    /// Retained implementation is testable independently of the shipping release gate.
    var releasedContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: usesNumberFirstDetail ? 10 : 14) {
                detailStatusHeader
                #if os(macOS)
                if usesNumberFirstDetail && canShowReadingStatus {
                    desktopReadingStatusCard
                }
                #endif
                if showsLiveMonitoringFallback {
                    #if os(macOS)
                    liveMonitoringFallbackCard
                    #else
                    if !usesNumberFirstDetail { liveMonitoringFallbackCard }
                    #endif
                }
                if usesNumberFirstDetail && (!store.isDemo || dashboardMode == .full) {
                    minerFirmwareUpdateCard
                }
                if showsCachedReadOnlyNotice {
                    #if os(macOS)
                    cachedReadOnlyNotice
                    #else
                    if !usesNumberFirstDetail { cachedReadOnlyNotice }
                    #endif
                } else if !usesNumberFirstDetail, !store.isDemo, info != nil,
                   !MinerWriteAvailability.allows(snapshot) {
                    MinerOfflineSettingsNotice(snapshot: snapshot)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fleetCard(padding: FleetSurfaceSpacing.cardInset)
                        .fleetStaggeredEntrance(index: 1, reduceMotion: reduceMotion)
                }
                if store.isPoolIconDemo {
                    MinerDetailSection { poolIconDemoControls }
                        .fleetStaggeredEntrance(index: 1, reduceMotion: reduceMotion)
                }
                if !usesNumberFirstDetail, let notice = store.firmwareUpdates.notice(for: device.id),
                   store.firmwareUpdates.shouldShow(notice, for: device.id) {
                    firmwareUpdateSection(notice)
                        .fleetStaggeredEntrance(index: 2, reduceMotion: reduceMotion)
                }
                if !usesNumberFirstDetail, info != nil, let error = snapshot?.error, snapshot?.isReconnecting != true {
                    Label(error, systemImage: "wifi.exclamationmark")
                        .fleetFont(.footnote).foregroundStyle(FleetTheme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fleetCard(padding: FleetSurfaceSpacing.cardInset)
                        .accessibilityIdentifier("detail.telemetryError")
                        .fleetStaggeredEntrance(index: 2, reduceMotion: reduceMotion)
                }
                if usesNumberFirstDetail || snapshot?.isReconnecting != true,
                   let info, let alerts = MinerReportedAlerts(info: info, includesPause: !usesNumberFirstDetail || store.isDemo) {
                    faultBanner(alerts)
                        .fleetStaggeredEntrance(index: 3, reduceMotion: reduceMotion)
                }
                if let info {
                    MinerDetailSection { telemetrySections(info) }
                        .fleetStaggeredEntrance(index: 3, reduceMotion: reduceMotion)
                } else {
                    if snapshot?.isReconnecting == true || MinerLoadingPolicy.shouldShowSkeleton(info: nil, error: snapshot?.error, isDemo: store.isDemo) {
                        MinerTelemetryLoadingCard()
                            .fleetStaggeredEntrance(index: 3, reduceMotion: reduceMotion)
                    } else {
                        MinerTelemetryUnavailableCard(error: snapshot?.error, isRefreshing: store.isRefreshing) {
                            Task { await store.refresh() }
                        }
                        .fleetStaggeredEntrance(index: 3, reduceMotion: reduceMotion)
                    }
                    if usesNumberFirstDetail || dashboardMode == .essentials {
                        minerHistoryCard
                    }
                    if !usesNumberFirstDetail {
                        if isXMRig {
                            xmrigControlLink
                                .fleetStaggeredEntrance(index: 4, reduceMotion: reduceMotion)
                        } else if dashboardMode == .essentials {
                            controlMinerCard
                        } else {
                            quickControls
                                .fleetStaggeredEntrance(index: 4, reduceMotion: reduceMotion)
                            poolsSection
                                .fleetStaggeredEntrance(index: 5, reduceMotion: reduceMotion)
                        }
                    }
                }
                if !usesNumberFirstDetail, !embedsControlsInWideTelemetry {
                    controls
                        .fleetStaggeredEntrance(index: 6, reduceMotion: reduceMotion)
                }
                if !usesNumberFirstDetail {
                    Text(isXMRig
                        ? "XMRig control is limited to reviewed pause and resume commands. Hash Fleet never stops the process or rewrites its configuration."
                        : "Every write requires explicit review. Endpoint availability depends on the installed firmware, not this app.")
                        .fleetFont(.footnote).foregroundStyle(FleetTheme.secondary)
                        .fleetStaggeredEntrance(index: 7, reduceMotion: reduceMotion)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fleetPageContainer(
                compactMaxWidth: usesWideDetail ? FleetLayout.wideDetailWidth : FleetLayout.compactDetailWidth
            )
        }
        .fleetPauseUpdatesOnScroll(store: store)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { measured in
            // Only a width that changes the column arrangement may re-render this page. Writing
            // every point of width forced the whole detail tree (charts included) to rebuild
            // repeatedly inside one AppKit layout pass, which hung the native window.
            let settled = MinerDetailWidthPolicy.settledWidth(
                previous: contentWidth, measured: measured, isMac: FleetLayout.isMac, regularSizeClass: !usesCompactHorizontalLayout
            )
            #if os(macOS)
            FleetMacNavigationTrace.record(
                "detail.width", "previous=\(contentWidth) measured=\(measured) settled=\(settled)"
            )
            #endif
            if settled != contentWidth { contentWidth = settled }
        }
        .background(FleetTheme.canvas)
        .fleetAppNavigation { $0.navigationTitle(currentDevice.name) }
        .fleetPerformanceScreen("Miner")
        .navigationBarTitleDisplayMode(.inline)
        .tint(FleetTheme.accent)
        .sheet(item: $liveQuickAction.failureResult) { result in
            MinerCommandResultSheet(device: device, result: result, identifierPrefix: "detail.commandFailure")
        }
        .fleetAppNavigation { base in
            base.navigationDestination(for: MinerEndpoint.self) { endpoint in
                MinerEndpointView(device: device, store: store, endpoint: endpoint, insights: insights)
            }
        }
        #if !os(macOS)
        .navigationDestination(item: $tuningSessionRoute) { route in
            MinerTuningSessionView(device: route, store: store, insights: insights)
        }
        .navigationDestination(item: $compactEndpointRoute) { endpoint in
            MinerEndpointView(device: device, store: store, endpoint: endpoint, insights: insights)
        }
        #endif
        .refreshable { await store.refresh() }
        .task(id: FirmwareCheckIdentity(deviceID: device.id, updatedAt: snapshot?.updatedAt)) {
            guard !store.isDemo, device.kind == .espMiner else { return }
            await store.firmwareUpdates.checkIfNeeded(device: device, info: snapshot?.info)
        }
        .onAppear {
            isNoticeSilenced = MinerNoticeSnoozeStore.isSnoozed(for: device.id, defaults: store.defaults)
            if store.isPoolIconDemo { showsPools = true }
        }
        .task(id: isNoticeSilenced) {
            isNoticeSilenced = MinerNoticeSnoozeStore.isSnoozed(for: device.id, defaults: store.defaults)
            while !Task.isCancelled {
                guard let until = MinerNoticeSnoozeStore.snoozedUntil(for: device.id, defaults: store.defaults) else {
                    isNoticeSilenced = false
                    return
                }
                let remaining = until.timeIntervalSinceNow
                guard remaining > 0 else {
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.2)) {
                        isNoticeSilenced = false
                    }
                    return
                }
                let sleepNanoseconds = UInt64(min(remaining, 60) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: sleepNanoseconds)
                if !MinerNoticeSnoozeStore.isSnoozed(for: device.id, defaults: store.defaults) {
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.2)) {
                        isNoticeSilenced = false
                    }
                    return
                }
            }
        }
        .toolbar {
            if !guidedDemo {
            #if !os(macOS)
            ToolbarItem(placement: .principal) {
                minerTitle
            }
            #endif
            ToolbarItem(placement: FleetToolbarLocation.trailing) {
                #if os(iOS)
                if usesNumberFirstDetail && !store.isDemo {
                    compactMinerRefreshButton
                } else {
                    standardMinerRefreshButton
                }
                #else
                standardMinerRefreshButton
                #endif
            }
            .fleetUnadornedToolbarBackground()
            ToolbarItem(placement: FleetToolbarLocation.trailing) {
                Menu("Manage miner", systemImage: "ellipsis") {
                    Button("Rename in app", systemImage: "pencil", action: promptToRenameMiner)
                        .accessibilityIdentifier("detail.rename.menu")
                    Button("Remove from fleet", systemImage: "trash", role: .destructive) {
                        showsRemoveConfirmation = true
                    }
                    .accessibilityIdentifier("detail.removeFromFleet.menu")
                }
                .fleetToolbarMenu()
                .disabled(store.isDemo)
                .accessibilityIdentifier("detail.manageMiner")
            }
            .fleetUnadornedToolbarBackground()
            }
        }
        .environment(\.minerNavigationIdentity, navigationIdentity)
        .modifier(MinerLocalManagementDialogs(
            device: currentDevice, store: store, showsRename: $showsRenamePrompt,
            showsRemoval: $showsRemoveConfirmation
        ))
    }

    var minerTitle: some View {
        MinerNavigationTitle(pageTitle: nil, identifier: "detail.minerTitle")
    }

    private var standardMinerRefreshButton: some View {
        Button("Refresh", systemImage: "arrow.triangle.2.circlepath") { Task { await store.refresh() } }
            .fleetToolbarButton()
            .accessibilityIdentifier("detail.refresh")
    }

    private var paddedDetailWidth: CGFloat { max(0, contentWidth - (FleetLayout.pagePadding * 2)) }

    private var detailColumnControl: some View {
        FleetMacColumnPicker(scope: .detail,
                             fittingColumns: FleetLayout.macDetailColumns(for: paddedDetailWidth, preferred: 0),
                             columns: detailColumnCount, preferred: $macDetailColumns)
    }

    var detailColumnCount: Int {
        if FleetLayout.isMac {
            return FleetLayout.macDetailColumns(for: paddedDetailWidth, preferred: macDetailColumns)
        }
        return FleetLayout.usesTwoColumns(width: contentWidth, regularSizeClass: !usesCompactHorizontalLayout) ? 2 : 1
    }

    var usesWideDetail: Bool {
        detailColumnCount >= 2 && !dynamicTypeSize.isAccessibilitySize
    }

    /// Tests set this to render the classic detail sections, which the Mac layout otherwise skips.
    var showsClassicDetailForTesting = false

    var embedsControlsInWideTelemetry: Bool {
        (dashboardMode == .essentials || usesWideDetail) && info != nil && !isXMRig
    }

    /// True when the latest snapshot reads as connected or live. Drives the one-shot
    /// badge pulse when the miner crosses a connection boundary.
    var isDetailOnline: Bool {
        snapshot?.isReconnecting != true && snapshot?.error == nil && info != nil
    }

    var readingsObservedAt: Date? {
        guard let snapshot else { return nil }
        guard let updated = snapshot.updatedAt else { return snapshot.completeSnapshotAt }
        return max(updated, snapshot.completeSnapshotAt ?? updated)
    }

    var canShowReadingStatus: Bool {
        !store.isDemo && isDetailOnline && snapshot?.isCached != true
    }

    func staleReadingsSummary(_ freshness: MinerSnapshotFreshness) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Readings may be stale")
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(FleetTheme.warning)
            Text(freshness.summary)
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityLabel(freshness.accessibilityLabel)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func staleReadingsLabel(_ freshness: MinerSnapshotFreshness) -> some View {
        Label {
            staleReadingsSummary(freshness)
        } icon: {
            Image(systemName: "clock.badge.exclamationmark")
                .foregroundStyle(FleetTheme.warning)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("detail.staleReadings")
    }

    func pausedMiningSummary(_ freshness: MinerSnapshotFreshness) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Mining paused")
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(FleetTheme.warning)
            Text(MinerReportedAlerts.pausedMiningMessage)
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.ink)
            Text(freshness.summary)
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var desktopReadingStatusCard: some View {
        TimelineView(.periodic(from: .now, by: MinerSnapshotFreshness.refreshInterval)) { context in
            if let freshness = MinerSnapshotFreshness(updatedAt: readingsObservedAt, now: context.date),
               freshness.isStale || info?.miningPaused == true {
                Group {
                    if freshness.isStale {
                        staleReadingsLabel(freshness)
                    } else {
                        Label {
                            pausedMiningSummary(freshness)
                        } icon: {
                            Image(systemName: "pause.circle")
                                .foregroundStyle(FleetTheme.warning)
                                .accessibilityHidden(true)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("detail.miningPaused")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .fleetCard(padding: 12, fill: FleetTheme.raised, border: FleetTheme.warning.opacity(0.30), cornerRadius: 14)
            }
        }
    }

    var showsCachedReadOnlyNotice: Bool {
        guard !store.isDemo, let snapshot, snapshot.isCached, info != nil else { return false }
        return snapshot.isReconnecting || snapshot.error != nil
    }

    var cachedReadOnlyTint: Color {
        snapshot?.isReconnecting == true ? FleetTheme.accent : FleetTheme.warning
    }

    var showsLiveMonitoringFallback: Bool {
        isDetailOnline && snapshot?.isCached != true && liveConnectionError != nil
    }

    var liveMonitoringFallbackLabel: some View {
        Label("Live monitoring unavailable · using HTTP refresh", systemImage: "wifi.exclamationmark")
            .fleetFont(.footnote, weight: .semibold)
            .foregroundStyle(FleetTheme.warning)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("detail.liveError")
    }

    private var liveMonitoringFallbackCard: some View {
        liveMonitoringFallbackLabel
            .fleetCard(padding: 12, fill: FleetTheme.raised, border: FleetTheme.warning.opacity(0.30), cornerRadius: 14)
    }

    private var cachedReadOnlyNotice: some View {
        VStack(alignment: .leading, spacing: 8) {
            MinerOfflineSettingsNotice(snapshot: snapshot, emphasizesStatus: true)
            if usesNumberFirstDetail, snapshot?.isReconnecting != true, let error = snapshot?.error {
                Divider().accessibilityHidden(true)
                Label(error, systemImage: "wifi.exclamationmark")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.warning)
                    .accessibilityIdentifier("detail.telemetryError")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 14, fill: FleetTheme.raised, border: cachedReadOnlyTint.opacity(0.30), cornerRadius: 16)
    }
}

extension MinerDetailView {
    @ViewBuilder var detailStatusHeader: some View {
        #if os(macOS)
        HStack(spacing: 12) {
            detailStatusContent
                .frame(maxWidth: .infinity, alignment: .leading)
            if dashboardMode == .full, !dynamicTypeSize.isAccessibilitySize, !isXMRig {
                detailColumnControl
            }
        }
        #else
        detailStatusContent
        #endif
    }

    @ViewBuilder private var detailStatusContent: some View {
        if usesNumberFirstDetail && store.isDemo {
            numberFirstDemoNotice
        } else if !usesNumberFirstDetail {
            statusStrip
                .fleetStaggeredEntrance(index: 0, reduceMotion: reduceMotion)
        } else {
            #if os(iOS)
            compactMinerStatus
            #endif
        }
    }

    var statusStrip: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
        return layout {
            VStack(alignment: .leading, spacing: 4) {
                if store.isDemo {
                    numberFirstDemoNotice
                } else {
                    detailConnectionBadge
                }
                TimelineView(.periodic(from: .now, by: MinerSnapshotFreshness.refreshInterval)) { context in
                    if let freshness = MinerSnapshotFreshness(updatedAt: readingsObservedAt, now: context.date) {
                        if canShowReadingStatus && freshness.isStale {
                            staleReadingsLabel(freshness)
                        } else {
                            Label(freshness.summary, systemImage: freshness.isStale ? "clock.badge.exclamationmark" : "clock")
                                .fleetFont(.caption2)
                                .foregroundStyle(freshness.isStale ? FleetTheme.warning : FleetTheme.secondary)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(freshness.accessibilityLabel)
                                .accessibilityIdentifier("detail.snapshotFreshness")
                        }
                    }
                }
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 4) }
            BrowserLink(
                label: device.address,
                rawValue: device.address,
                identifier: "detail.address",
                font: FleetTheme.mono(12),
                defaultScheme: "http",
                alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing
            )
            .frame(maxWidth: 220, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
        }
        .foregroundStyle(FleetTheme.ink)
    }

    private var detailConnectionBadge: some View {
        let reconnecting = snapshot?.isReconnecting == true
        let title = isLive ? "LIVE" : "CONNECTED"
        return FleetStatusBadge(
            title: reconnecting ? "RECONNECTING…" : (isDetailOnline ? title : "UNAVAILABLE"),
            color: reconnecting ? FleetTheme.secondary : (isDetailOnline ? FleetTheme.positive : FleetTheme.warning)
        )
        .fleetStatusTransitionPulse(isOnline: isDetailOnline, color: FleetTheme.positive, reduceMotion: reduceMotion)
    }

    var expansionAnimation: Animation? {
        reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.18)
    }

    var expansionTransition: AnyTransition {
        reduceMotion ? .identity : .opacity.combined(with: .move(edge: .top))
    }
}
#endif
