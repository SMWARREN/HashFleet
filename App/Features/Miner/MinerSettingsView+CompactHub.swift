#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

private struct MinerCompactSettingsEntry {
    let title: String
    let subtitle: String
    let symbol: String
    let id: String

    static let general = Self(title: "General", subtitle: "Hostname and on-device history",
                              symbol: "gearshape", id: "settings.preview.general")
    static let pools = Self(title: "Pools", subtitle: "Primary and fallback connections",
                            symbol: "network", id: "settings.preview.pools")
    static let display = Self(title: "Display", subtitle: "Rotation, colors and screen timeout",
                              symbol: "display", id: "settings.preview.display")
    static let cooling = Self(title: "Cooling", subtitle: "Fan mode, speed and temperature",
                              symbol: "fan", id: "settings.preview.cooling")
    static let tuning = Self(title: "Frequency & voltage", subtitle: "Board-wide tuning",
                             symbol: "gauge.with.dots.needle.67percent", id: "settings.preview.tuning")
}

#if HASHFLEET_DESKTOP_ADAPTER
enum DesktopMinerSettingsReading: CaseIterable, Hashable, Sendable {
    case cooling, tuning, avalon, firmwareSettings, firmwareUpdates, harloTools

    fileprivate var isTool: Bool { self == .firmwareUpdates || self == .harloTools }

    fileprivate var entry: MinerCompactSettingsEntry {
        switch self {
        case .cooling: .cooling
        case .tuning: .tuning
        case .avalon:
            .init(title: "Avalon controls", subtitle: "Reported work mode", symbol: "slider.horizontal.3", id: "settings.preview.avalon")
        case .firmwareSettings:
            .init(title: "Firmware settings", subtitle: "Reported options for this firmware", symbol: "cpu", id: "settings.preview.extras")
        case .firmwareUpdates:
            .init(title: "Firmware updates", subtitle: "Installed version and release information",
                  symbol: "arrow.down.circle", id: "settings.preview.firmware")
        case .harloTools:
            .init(title: "Harlo OS tools", subtitle: "Reported device and integration settings",
                  symbol: "square.grid.2x2", id: "settings.preview.harloTools")
        }
    }

    var title: String { entry.title }
}

/// The original compact hub exposes only the categories whose views support this backend.
struct MinerCompactSettingsReadingsHub: View {
    let device: MinerDevice
    let isDemo: Bool
    let onOpenGeneral: (@MainActor @Sendable () -> Void)?
    let onOpenPools: @MainActor @Sendable () -> Void
    let onOpenDisplay: (@MainActor @Sendable () -> Void)?
    let readings: [DesktopMinerSettingsReading]
    let onOpenReading: @MainActor @Sendable (DesktopMinerSettingsReading) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 5) {
                    if isDemo {
                        Text("DEMO · READ ONLY").fleetFont(.caption, weight: .semibold, design: .monospaced)
                            .fleetOverviewInk(FleetTheme.accent)
                    }
                    Text("Miner settings").desktopTextAccessibility(id: "settings.hubTitle", isHeading: true)
                        .fleetFont(.largeTitle, weight: .bold)
                    Text(device.name).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
                    Text("Read only on Windows").fleetFont(.caption).fleetOverviewInk(FleetTheme.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .background { FleetWelcomeLighting(placement: .wideHero) }
                VStack(alignment: .leading, spacing: 9) {
                    Text("Controls").desktopTextAccessibility(id: "settings.preview.controls", isHeading: true)
                        .fleetFont(.headline)
                    if let onOpenGeneral { category(.general, action: onOpenGeneral) }
                    category(.pools, action: onOpenPools)
                    if let onOpenDisplay { category(.display, action: onOpenDisplay) }
                    ForEach(readings.filter { !$0.isTool }, id: \.self) { reading in
                        category(reading.entry) { onOpenReading(reading) }
                    }
                }
                if readings.contains(where: \.isTool) {
                    VStack(alignment: .leading, spacing: 9) {
                        Text("Tools & firmware").desktopTextAccessibility(id: "settings.preview.tools", isHeading: true)
                            .fleetFont(.headline)
                        ForEach(readings.filter(\.isTool), id: \.self) { reading in
                            category(reading.entry) { onOpenReading(reading) }
                        }
                    }
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
        .fleetOverviewID("settings.preview.hub")
    }

    private func category(_ entry: MinerCompactSettingsEntry, action: @escaping @MainActor @Sendable () -> Void) -> some View {
        let icon: FleetOverviewGlyph.Kind = switch entry.symbol {
        case "network": .network
        case "gearshape", "cpu": .settings
        case "display", "square.grid.2x2": .columns
        case "fan", "arrow.down.circle": .refreshing
        default: .controls
        }
        return DesktopMinerLink(title: entry.title, subtitle: entry.subtitle, id: entry.id, icon: icon, action: action)
    }
}
#else
extension MinerSettingsView {
    /// Existing editors own edit state in both the design fixture and phone review build.
    func compactSettingsHub(_ availability: MinerNumberFirstAvailability) -> some View {
        let mode = store.preferences.dashboardMode
        let categories = availability.settingsCategories(usesEssentialsPools: usesEssentialsPools)
        let canRestart = availability.quickActions.contains(.restart) && !liveRestart.unsupported.contains(.restart)
        let showsControls = !categories.isEmpty || canRestart || liveRestart.receipt != nil
            || availability.offersAvalonSettings || availability.offersFirmwareSettings
        let showsTools = mode == .full && availability.rawAPI
        let isReadOnly = offlineReadOnly

        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                settingsMasthead(showsEditingNote: showsControls)
                if isReadOnly {
                    settingsConnectionCard(snapshot: store.snapshot(for: device.id))
                }
                if showsControls {
                    settingsHubGroup("Controls") {
                        ForEach(categories) { category in
                            compactCategory(category)
                        }
                        if availability.offersAvalonSettings {
                            compactHubLink("Avalon controls", subtitle: avalonControlsSubtitle, icon: "slider.horizontal.3",
                                           id: "settings.preview.avalon") {
                                MinerAvalonControlsPage(device: device, store: store)
                            }
                        }
                        if availability.offersFirmwareSettings {
                            compactHubLink("Firmware settings", subtitle: firmwareExtrasSubtitle, icon: "cpu",
                                           id: "settings.preview.firmwareExtras") {
                                MinerFirmwareExtrasPage(device: device, store: store)
                            }
                            if availability.driverCapabilities.family == "harloOS" {
                                compactHubLink("Harlo OS tools",
                                               subtitle: "Updates, time, schedules, lighting, alerts, smart plug",
                                               icon: "square.grid.2x2", id: "settings.preview.harloTools") {
                                    MinerHarloToolsPage(device: device, store: store)
                                }
                            }
                        }
                        if canRestart {
                            if mode == .essentials {
                                compactPreviewRestart
                            } else {
                                compactHubLink("Restart device", subtitle: "Review before restarting", icon: "arrow.clockwise",
                                               id: "settings.preview.restart") {
                                    MinerEndpointView(device: device, store: store, endpoint: .restart, insights: insights)
                                }
                            }
                        }
                    }
                    if mode == .essentials {
                        if store.isDemo, previewRestartApplied {
                            MinerQuickActionPreviewResult(action: .restart)
                                .accessibilityIdentifier("settings.preview.restartResult")
                        } else if !store.isDemo {
                            MinerInlineActionFeedback(state: liveRestart)
                                .accessibilityIdentifier("settings.preview.restartResult")
                        }
                    }
                } else if !isReadOnly {
                    noEditableControls(showsDiagnostics: showsTools)
                }

                if showsTools {
                    settingsHubGroup("Tools") {
                        if !showsControls { compactDiagnosticsLink }
                        compactHubLink("Tools & firmware", subtitle: "Request JSON, run checks, or update firmware",
                                       icon: "wrench.and.screwdriver", id: "settings.preview.tools") {
                            categoryDestination(.advanced)
                        }
                        if showsControls { compactDiagnosticsLink }
                        compactHubLink("Check compatibility", subtitle: "See what the firmware reports", icon: "checkmark.seal",
                                       id: "settings.preview.compatibility") {
                            MinerCompatibilityView(device: device, store: store, insights: insights)
                        }
                        if let notice = compactFirmwareNotice(availability),
                           let latest = notice.latestRelease {
                            compactHubLink("Firmware updates", subtitle: "Installed and available versions",
                                           icon: "arrow.down.circle", id: "settings.preview.firmware") {
                                MinerFirmwareUpdatesPage(deviceName: device.name, notice: notice,
                                                         release: latest, isDemo: store.isDemo)
                            }
                        }
                    }
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .accessibilityIdentifier("settings.preview.hub")
    }

    private func settingsConnectionCard(snapshot: MinerSnapshot?) -> some View {
        let title: LocalizedStringKey
        let symbol: String
        if snapshot?.isReconnecting == true {
            title = "Reconnecting to miner"
            symbol = "arrow.triangle.2.circlepath"
        } else if snapshot?.error != nil {
            title = "Miner is unreachable"
            symbol = "wifi.slash"
        } else {
            title = "Fresh reading required"
            symbol = "clock.badge.exclamationmark"
        }
        let refreshing = store.isRefreshing

        return MinerToolCommand {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: symbol)
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.warning)
                    .frame(width: 44, height: 44)
                    .background(FleetTheme.warning.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .fleetFont(.title3, weight: .bold)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("settings.connection.title")
                    Text("Settings stay read only until Hash Fleet gets a fresh reading.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityIdentifier("settings.connection.guidance")
                    if let lastReading = snapshot?.completeSnapshotAt ?? snapshot?.updatedAt {
                        Text("Last reading \(lastReading.formatted(date: .abbreviated, time: .shortened))")
                            .fleetFont(.caption)
                            .foregroundStyle(FleetTheme.secondary)
                            .accessibilityIdentifier("settings.connection.lastReading")
                    }
                    if snapshot?.isCached == true {
                        Text("The cache excludes passwords and wallet credentials.")
                            .fleetFont(.caption)
                            .foregroundStyle(FleetTheme.secondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                Task { await store.refresh() }
            } label: {
                FleetPendingButtonLabel(title: "Refresh connection", pendingTitle: "Refreshing…", isPending: refreshing)
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: !FleetLayout.isMac))
            .disabled(refreshing)
            .accessibilityIdentifier("settings.connection.refresh")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(FleetTheme.ink)
        .fleetCard(padding: 18, border: FleetTheme.warning.opacity(0.32), cornerRadius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("miner.offlineReadOnly")
    }

    func noEditableControls(showsDiagnostics: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "lock")
                .fleetFont(.title3, weight: .semibold)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 44, height: 44)
                .background(FleetTheme.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text("No editable controls")
                    .fleetFont(.title3, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("settings.controlsUnavailable.title")
                Text(showsDiagnostics
                     ? "Editable controls depend on what the miner’s firmware reports. Open Diagnostics to see its readings."
                     : "Editable controls depend on what the miner’s firmware reports.")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("settings.controlsUnavailable.guidance")
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(FleetTheme.ink)
        .fleetCard(padding: 18, border: FleetTheme.accent.opacity(0.26), cornerRadius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings.controlsUnavailable")
    }

    private var compactDiagnosticsLink: some View {
        compactHubLink("Diagnostics", subtitle: "Readings reported by this miner", icon: "stethoscope",
                       id: "settings.preview.diagnostics") {
            compactToolPage("Diagnostics") { settingsDiagnosticsOverview }
        }
    }

    private func compactFirmwareNotice(_ availability: MinerNumberFirstAvailability) -> FirmwareUpdateNotice? {
        if store.isDemo { return availability.firmwareUpdate(NumberFirstPreview.minerFirmwareNotice) }
        guard let notice = store.firmwareUpdates.notice(for: device.id),
              store.firmwareUpdates.shouldShow(notice, for: device.id) else { return nil }
        return notice
    }

    @ViewBuilder private func compactCategory(_ category: MinerSettingsCategory) -> some View {
        switch category {
        case .general:
            compactHubLink(.general) { generalSettingsDestination }
        case .pools:
            compactHubLink(.pools) { categoryDestination(.pools) }
        case .display:
            compactHubLink(.display) { displaySettingsDestination }
        case .cooling:
            compactHubLink(.cooling) { categoryDestination(.cooling) }
        case .tuning:
            compactHubLink(.tuning) { categoryDestination(.tuning) }
        case .advanced:
            EmptyView()
        }
    }

    private var compactPreviewRestart: some View {
        Button {
            guard usesCompactSettingsHubPreview, store.preferences.dashboardMode == .essentials,
                  let info, NumberFirstPreview.minerAvailability(info, device: device, store: store)
                    .quickActions.contains(.restart) else { return }
            FleetHaptics.heavy()
            if store.isDemo {
                previewRestartApplied = true
                MinerQuickActionPreviewResult.announce(.restart)
                FleetHaptics.success()
            } else {
                Task { await liveRestart.send(.restart, device: device, store: store) }
            }
        } label: {
            settingsHubTile(
                "Restart device",
                subtitle: store.isDemo ? "Simulate a restart" : "Restarts now and briefly stops mining",
                symbol: "arrow.clockwise",
                showsChevron: false
            )
        }
        .buttonStyle(.plain)
        .fleetPointerHover()
        .disabled(!store.isDemo && liveRestart.isSending)
        .accessibilityLabel("Restart device")
        .accessibilityHint(store.isDemo ? "Simulates a restart without contacting a miner." : "Sends restart now.")
        .accessibilityIdentifier("settings.preview.restart")
    }

    private func compactHubLink<Destination: View>(
        _ entry: MinerCompactSettingsEntry,
        @ViewBuilder destination: @escaping () -> Destination
    ) -> some View {
        compactHubLink(entry.title, subtitle: entry.subtitle, icon: entry.symbol, id: entry.id, destination: destination)
    }

    private func compactHubLink<Destination: View>(
        _ title: String, subtitle: String, icon: String, id: String,
        @ViewBuilder destination: @escaping () -> Destination
    ) -> some View {
        let link = NavigationLink(destination: destination) {
            settingsHubTile(title, subtitle: subtitle, symbol: icon)
        }
        .buttonStyle(.plain)
        .fleetPointerHover()
        .accessibilityLabel(title)
        .accessibilityHint(subtitle)
        .accessibilityIdentifier(id)
        #if os(macOS)
        return AnyView(link)
        #else
        return link
        #endif
    }

    private func compactToolPage<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            content().fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
#endif
