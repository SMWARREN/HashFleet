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

struct MinerFirmwareUpdatesPage: View {
    #if HASHFLEET_DESKTOP_ADAPTER
    let device: MinerDevice
    let store: FleetStore

    private var deviceName: String { device.name }
    private var isDemo: Bool { store.isDemo }
    private var snapshot: DesktopMinerSettingsSnapshot { .init(device: device, store: store) }
    private var installedVersion: String? { Self.displayVersion(FirmwareUpdateStore.currentVersion(from: snapshot.info)) }
    private var notice: FirmwareUpdateNotice? {
        guard !isDemo, let installedVersion, let family = MinerFirmwareFamily.identify(from: snapshot.info),
              let cached = store.firmwareUpdates.notice(for: device.id), !cached.checkFailed,
              cached.currentVersion == installedVersion,
              let release = cached.latestRelease, Self.displayVersion(release.version) != nil,
              let url = release.url, Self.matchesReleaseSource(url, family: family) else { return nil }
        return cached
    }
    private var availableVersion: String { notice?.latestVersion ?? "Not checked" }
    private var releaseStatus: String {
        if isDemo { return "Demo · no install" }
        guard let notice else { return "No matching release result saved" }
        return notice.isUpdateAvailable ? "Update available at last check" : "Saved release check"
    }

    static func displayVersion(_ value: String?) -> String? {
        guard let value, !value.isEmpty, value.utf8.count <= 80,
              value.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0)
                  || (97...122).contains($0) || [43, 45, 46, 95].contains($0) }) else { return nil }
        return value
    }

    static func matchesReleaseSource(_ url: URL, family: MinerFirmwareFamily) -> Bool {
        guard url.scheme == "https", url.user == nil, url.password == nil, url.port == nil else { return false }
        if let manifest = family.updateManifestURL { return url == manifest }
        let path = family.releaseFeedURL.pathComponents
        let releasePath = url.pathComponents
        guard url.host == "github.com", path.count == 5, releasePath.count >= 4 else { return false }
        return releasePath[1].lowercased() == path[2].lowercased()
            && releasePath[2].lowercased() == path[3].lowercased() && releasePath[3] == "releases"
    }

    private var provenance: String { snapshot.source }
    #else
    let deviceName: String
    let notice: FirmwareUpdateNotice
    let release: FirmwareRelease
    let isDemo: Bool
    @Environment(\.dynamicTypeSize) private var textSize
    private var installedVersion: String? { notice.currentVersion }
    private var availableVersion: String { release.version }
    private var releaseStatus: String { isDemo ? "Demo release example · no install" : "Update available" }
    #endif

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                masthead
                #if HASHFLEET_DESKTOP_ADAPTER
                DesktopAdaptiveGrid(VersionField.allCases, minimumWidth: 200,
                                    columnSpacing: 12, rowSpacing: 12, maximumColumns: 2) { field in
                    versionField(field)
                }
                #else
                FleetMinerDetailGrid(maximumColumns: textSize.isAccessibilitySize ? 1 : 2,
                                     minimumColumnWidth: 132, spacing: 12) {
                    versionField(.installed)
                    versionField(.available)
                }
                #endif
                if !isDemo {
                    releaseInformation
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .navigationTitle("Firmware updates")
        .navigationBarTitleDisplayMode(.inline)
        .tint(FleetTheme.accent)
        .fleetPerformanceScreen("Firmware updates")
        #endif
    }

    private var masthead: some View {
        #if !HASHFLEET_DESKTOP_ADAPTER
        let shape = RoundedRectangle(cornerRadius: 22)
        #endif
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Firmware updates")
                    #if HASHFLEET_DESKTOP_ADAPTER
                    .desktopTextAccessibility(id: "settings.firmwareUpdate.title", isHeading: true)
                    #endif
                    .fleetFont(.title2, weight: .bold)
                    .fleetOverviewInk(FleetTheme.ink)
                    #if !HASHFLEET_DESKTOP_ADAPTER
                    .fleetOverviewID("settings.firmwareUpdate.title", heading: true)
                    #endif
                Text(deviceName)
                    .fleetFont(.subheadline, weight: .semibold)
                    .fleetOverviewInk(FleetTheme.ink)
                HStack(spacing: 5) {
                    #if !HASHFLEET_DESKTOP_ADAPTER
                    Image(systemName: isDemo ? "sparkles" : "arrow.down.circle.fill")
                        .accessibilityHidden(true)
                    #endif
                    Text(releaseStatus)
                }
                .fleetFont(.footnote, weight: .medium)
                .fleetOverviewInk(isDemo ? FleetTheme.secondary : FleetTheme.accent)
                #if HASHFLEET_DESKTOP_ADAPTER
                Text(provenance).desktopTextAccessibility(id: "settings.firmwareUpdate.source")
                    .fleetFont(.footnote).fleetOverviewInk(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                #endif
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            #if !HASHFLEET_DESKTOP_ADAPTER
            if !textSize.isAccessibilitySize {
                Image(systemName: "arrow.down.to.line")
                    .fleetFont(.title2, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 52, height: 52)
                    .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
            }
            #endif
        }
        .padding(FleetLayout.isMac ? 20 : 16)
        #if HASHFLEET_DESKTOP_ADAPTER
        .background { FleetWelcomeLighting(placement: .wideHero) }
        #else
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
        #endif
    }

    private enum VersionField: String, Identifiable, CaseIterable {
        case installed, available
        var id: Self { self }
    }

    private func versionField(_ field: VersionField) -> some View {
        switch field {
        case .installed:
            versionCard("Installed version", version: installedVersion ?? "Not reported", symbol: "cpu",
                        tint: FleetTheme.secondary, id: field.rawValue)
        case .available:
            versionCard("Available release", version: availableVersion, symbol: "arrow.down.circle",
                        tint: FleetTheme.accent, id: field.rawValue)
        }
    }

    private func versionCard(_ title: String, version: String, symbol: String, tint: Color, id: String) -> some View {
        MinerControlsCard(fillsHeight: true) {
            #if HASHFLEET_DESKTOP_ADAPTER
            MinerControlsHeader(title: title, subtitle: "", symbol: symbol)
            #else
            Label(title, systemImage: symbol)
                .fleetFont(.footnote, weight: .semibold)
                .foregroundStyle(tint)
                .fixedSize(horizontal: false, vertical: true)
            #endif
            Text(version)
                #if HASHFLEET_DESKTOP_ADAPTER
                .desktopTextAccessibility(id: "settings.firmwareUpdate.\(id)", spokenText: "\(title), \(version)")
                #endif
                .fleetFont(.title3, weight: .semibold, design: .monospaced)
                .fleetOverviewInk(FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .textSelection(.enabled)
                .fleetOverviewID("settings.firmwareUpdate.\(id)")
                #endif
        }
    }

    private var releaseInformation: some View {
        MinerControlsCard {
            #if HASHFLEET_DESKTOP_ADAPTER
            MinerControlsHeader(title: "Release information",
                subtitle: notice.map { "Last checked \($0.checkedAt.formatted(date: .abbreviated, time: .shortened))" }
                    ?? "No matching release check is available for this miner.", symbol: "doc.text")
            Text("This page does not check for or install updates.").fleetFont(.footnote)
                .fleetOverviewInk(FleetTheme.secondary).fixedSize(horizontal: false, vertical: true)
            #else
            MinerControlsHeader(title: "Release information",
                                subtitle: "Last checked \(notice.checkedAt.formatted(date: .abbreviated, time: .shortened))",
                                symbol: "doc.text")
            if let url = release.url, url.scheme == "https", url.host != nil, url.user == nil, url.password == nil {
                Link(destination: url) {
                    Label("Open release link", systemImage: "arrow.up.right")
                }
                .buttonStyle(FleetPrimaryButtonStyle(size: .compact))
                    .accessibilityIdentifier("settings.firmwareUpdate.releaseLink")
            }
            #endif
        }
    }
}

#if !HASHFLEET_DESKTOP_ADAPTER
extension MinerSettingsView {
    var firmwareExtrasSubtitle: String {
        MinerFirmwareExtras.controls(for: device.firmwareFamily ?? "bitaxe").prefix(3).map(\.title).joined(separator: ", ")
    }

    var avalonControlsSubtitle: String {
        let caps = MinerDriverCapabilities.forFamily(device.firmwareFamily, info: info)
        if device.firmwareFamily == "canaannano3" { return "Work level" }
        return caps.canIdentify ? "Work mode, LED, hash power" : "Work mode"
    }
}
#endif
