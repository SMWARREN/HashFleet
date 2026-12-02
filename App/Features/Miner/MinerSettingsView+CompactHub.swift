import SwiftUI
import HashFleetCore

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
            compactHubLink("General", subtitle: "Hostname and on-device history", icon: "gearshape",
                           id: "settings.preview.general") { generalSettingsDestination }
        case .pools:
            compactHubLink("Pools", subtitle: "Primary and fallback connections", icon: "network",
                           id: "settings.preview.pools") { categoryDestination(.pools) }
        case .display:
            compactHubLink("Display", subtitle: "Rotation, colors and screen timeout", icon: "display",
                           id: "settings.preview.display") {
                displaySettingsDestination
            }
        case .cooling:
            compactHubLink("Cooling", subtitle: "Fan mode, speed and temperature", icon: "fan",
                           id: "settings.preview.cooling") { categoryDestination(.cooling) }
        case .tuning:
            compactHubLink("Frequency & voltage", subtitle: "Board-wide tuning", icon: "gauge.with.dots.needle.67percent",
                           id: "settings.preview.tuning") { categoryDestination(.tuning) }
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

private struct MinerFirmwareUpdatesPage: View {
    let deviceName: String
    let notice: FirmwareUpdateNotice
    let release: FirmwareRelease
    let isDemo: Bool
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                masthead
                FleetMinerDetailGrid(maximumColumns: textSize.isAccessibilitySize ? 1 : 2,
                                     minimumColumnWidth: 132, spacing: 12) {
                    versionCard("Installed version", version: notice.currentVersion, symbol: "cpu",
                                tint: FleetTheme.secondary, id: "installed")
                    versionCard("Available release", version: release.version, symbol: "arrow.down.circle",
                                tint: FleetTheme.accent, id: "available")
                }
                if !isDemo {
                    releaseInformation
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
        .navigationTitle("Firmware updates")
        .navigationBarTitleDisplayMode(.inline)
        .tint(FleetTheme.accent)
        .fleetPerformanceScreen("Firmware updates")
    }

    private var masthead: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Firmware updates")
                    .fleetFont(.title2, weight: .bold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("settings.firmwareUpdate.title")
                Text(deviceName)
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                HStack(spacing: 5) {
                    Image(systemName: isDemo ? "sparkles" : "arrow.down.circle.fill")
                        .accessibilityHidden(true)
                    Text(isDemo ? "Demo release example · no install" : "Update available")
                }
                .fleetFont(.footnote, weight: .medium)
                .foregroundStyle(isDemo ? FleetTheme.secondary : FleetTheme.accent)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !textSize.isAccessibilitySize {
                Image(systemName: "arrow.down.to.line")
                    .fleetFont(.title2, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 52, height: 52)
                    .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
            }
        }
        .padding(FleetLayout.isMac ? 20 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private func versionCard(_ title: String, version: String, symbol: String, tint: Color, id: String) -> some View {
        MinerControlsCard(fillsHeight: true) {
            Label(title, systemImage: symbol)
                .fleetFont(.footnote, weight: .semibold)
                .foregroundStyle(tint)
                .fixedSize(horizontal: false, vertical: true)
            Text(version)
                .fleetFont(.title3, weight: .semibold, design: .monospaced)
                .foregroundStyle(FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .accessibilityIdentifier("settings.firmwareUpdate.\(id)")
        }
    }

    private var releaseInformation: some View {
        MinerControlsCard {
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
        }
    }
}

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
