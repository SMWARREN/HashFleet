#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

extension MonitoringSettingsView {
    var dashboardSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            #if HASHFLEET_DESKTOP_ADAPTER
            HStack(spacing: 8) {
                FleetOverviewGlyph(kind: .columns)
                Text("Dashboard view").fleetFont(.headline).fleetOverviewInk(FleetTheme.ink)
                    .fleetOverviewID("settings.dashboardView.title", heading: true)
            }
            DesktopAdaptiveGrid(FleetPreferences.DashboardMode.allCases, minimumWidth: 125,
                                columnSpacing: 10, rowSpacing: 10, maximumColumns: 2) { mode in
                dashboardChoice(mode)
            }
            .fleetOverviewID("settings.dashboardView")
            .fleetTourTarget("guide.dashboardView")
            #else
            Label("Dashboard view", systemImage: "rectangle.2.swap")
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.ink)
                .accessibilityAddTraits(.isHeader)
            FleetMinerDetailGrid(maximumColumns: dynamicTypeSize.isAccessibilitySize ? 1 : 2,
                                 minimumColumnWidth: 125, spacing: 10) {
                ForEach(FleetPreferences.DashboardMode.allCases) { mode in
                    dashboardChoice(mode)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Dashboard view")
            .accessibilityIdentifier("settings.dashboardView")
            .fleetTourTarget("guide.dashboardView")
            #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 18)
    }

    private func dashboardChoice(_ mode: FleetPreferences.DashboardMode) -> some View {
        let selected = mode == store.preferences.dashboardMode
        let summary = mode == .essentials ? "Readings and quick controls" : "Comparisons and advanced tools"
        #if !HASHFLEET_DESKTOP_ADAPTER
        let shape = RoundedRectangle(cornerRadius: 13)
        #endif
        return Button {
            if !selected { store.preferences.dashboardMode = mode }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                #if HASHFLEET_DESKTOP_ADAPTER
                HStack(spacing: 5) {
                    Text(mode.title).fleetFont(.subheadline, weight: .semibold).fleetOverviewInk(FleetTheme.ink)
                    Spacer(minLength: 0)
                    if selected { FleetOverviewGlyph(kind: .check, tint: FleetTheme.accent) }
                }
                #else
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(mode.title)
                        .fleetFont(.subheadline, weight: .semibold)
                        .foregroundStyle(FleetTheme.ink)
                    Spacer(minLength: 0)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .fleetFont(.caption, weight: .semibold)
                            .foregroundStyle(FleetTheme.accent)
                            .accessibilityHidden(true)
                    }
                }
                #endif
                Text(summary)
                    .fleetFont(.caption)
                    .fleetOverviewInk(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(11)
            .frame(maxWidth: .infinity, minHeight: 64, maxHeight: .infinity, alignment: .topLeading)
            #if HASHFLEET_DESKTOP_ADAPTER
            .fleetCard(padding: 0, fill: selected ? FleetTheme.accent.opacity(0.09) : FleetTheme.canvas,
                       border: selected ? FleetTheme.accent.opacity(0.6) : FleetTheme.separator, cornerRadius: 13)
            #else
            .background(selected ? FleetTheme.accent.opacity(0.09) : FleetTheme.canvas, in: shape)
            .overlay { shape.strokeBorder(selected ? FleetTheme.accent.opacity(0.6) : FleetTheme.separator).allowsHitTesting(false) }
            .contentShape(shape)
            #endif
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .desktopSidebarControl(mode.title, id: "settings.dashboardView.\(mode.rawValue)",
                               help: summary, status: selected ? "Selected" : "")
        .buttonStyle(.plain)
        #else
        .buttonStyle(.plain)
        .fleetPointerHover()
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("settings.dashboardView.\(mode.rawValue)")
        #endif
    }

    var preferencesSection: some View {
        FleetSettingsSection("Preferences") {
            let fleetEntry = settingsEntry(.fleet, title: "Fleet", subtitle: "Appearance, miner order and live readings.",
                                           symbol: "square.grid.2x2", tint: .amber)
            fleetEntry.fleetTourTarget("guide.preferencesEntry")
            #if HASHFLEET_DESKTOP_ADAPTER
            if isGuided, store.isGuidedDemo, let onOpenGuidedNotifications {
                Button(action: onOpenGuidedNotifications) {
                    MonitoringDestinationLabel(title: "Notifications and banners", subtitle: "Alert choices and record popups.",
                                               symbol: "bell.badge.fill", tint: .pink)
                }
                .desktopSidebarControl("Notifications and banners", id: "monitoring.notifications")
                .fleetSettingsNavigationRow()
                .fleetTourTarget("guide.notificationsEntry")
            } else if allowsLocalNotificationPreferences {
                Button {
                    notificationsExpanded.toggle()
                } label: {
                    HStack(spacing: 8) {
                        MonitoringDestinationLabel(title: "Notifications and banners",
                            subtitle: "Alert choices and record popups.", symbol: "bell.badge.fill", tint: .pink)
                        Spacer(minLength: 0)
                        FleetOverviewGlyph(kind: notificationsExpanded ? .up : .down,
                                           tint: FleetTheme.secondary)
                    }
                }
                .desktopSidebarControl("Notifications and banners", id: "monitoring.notifications",
                    help: "Alert choices and record popups.")
                .fleetSettingsNavigationRow()
                .fleetTourTarget("guide.notificationsEntry")
            } else {
                unavailableSettingsItem("Notifications and banners", "Windows notifications are not available yet.",
                                        id: "monitoring.notificationsUnavailable", symbol: "bell.badge.fill", tint: .pink)
            }
            #else
            Button {
                notificationsExpanded.toggle()
            } label: {
                HStack {
                    MonitoringDestinationLabel(
                        title: "Notifications and banners", subtitle: "Alert choices and record popups.",
                        symbol: "bell.badge.fill", tint: .pink
                    )
                    Image(systemName: notificationsExpanded ? "chevron.up" : "chevron.down")
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(notificationsExpanded ? "Expanded" : "Collapsed")
            .fleetSettingsNavigationRow()
            .accessibilityIdentifier("monitoring.notifications")
            .fleetTourTarget("guide.notificationsEntry")
            #endif
        }
        .fleetSettingsSectionIdentifier("monitoring.preferencesGroup")
    }

    var alertsSection: some View {
        FleetSettingsSection("Alerts & achievements") {
            #if HASHFLEET_DESKTOP_ADAPTER
            settingsEntry(.fleetActivity, title: "Fleet activity", subtitle: "Session bests and recent alerts recorded by Hash Fleet.",
                          symbol: "bell.badge", tint: .orange)
            settingsEntry(.temperatureAlerts, title: "Temperature alerts", subtitle: "App-local temperature thresholds for each miner.",
                          symbol: "thermometer.high", tint: .pink)
            settingsEntry(.powerAlerts, title: "Power alerts", subtitle: "App-local wattage thresholds for each miner.",
                          symbol: "bolt.trianglebadge.exclamationmark", tint: .orange)
            #else
            settingsEntry(.temperatureAlerts, title: "Temperature alerts", subtitle: "Opt-in thresholds for each real miner.",
                          symbol: "thermometer.high", tint: .pink)
            settingsEntry(.powerAlerts, title: "Power alerts", subtitle: "High-wattage warnings and recovery notices.",
                          symbol: "bolt.trianglebadge.exclamationmark", tint: .orange)
            #endif
            settingsEntry(.achievements, title: "Mining achievements", subtitle: "Block finds and best share milestones.",
                          symbol: "trophy.fill", tint: .orange)
        }
        .fleetSettingsSectionIdentifier("monitoring.alertsGroup")
    }

    @ViewBuilder
    var deviceFeaturesSection: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        FleetSettingsSection("System integrations") {
            unavailableSettingsItem("Widgets, tray and shortcuts", "Native Windows integrations are not available yet.",
                                    id: "monitoring.systemIntegrationsUnavailable", symbol: "square.grid.2x2", tint: .blue)
        }
        #elseif os(macOS)
        FleetSettingsSection("Apple integrations") {
            settingsEntry(.widgets, title: "Widgets", subtitle: "Widget preview and Mac menu bar settings.",
                          symbol: "rectangle.3.group", tint: .blue)
            settingsEntry(.liveActivity, title: "Live Activity", subtitle: "Lock Screen preview and Mac fleet status.",
                          symbol: "waveform.path", tint: .green)
            settingsEntry(.systemFeatures, title: "Shortcuts & Controls", subtitle: "Open Shortcuts and review confirmed miner actions.",
                          symbol: "square.stack.3d.up", tint: .indigo)
        }
        .fleetSectionFullWidth()
        #else
        FleetSettingsSection("Across \(FleetDeviceCopy.current.systemName)") {
            settingsEntry(.widgets, title: "Widgets", subtitle: "Saved readings on your Home and Lock Screens.",
                          symbol: "rectangle.3.group", tint: .blue)
            settingsEntry(.liveActivity, title: "Live Activity", subtitle: "A Lock Screen overview while Hash Fleet is open.",
                          symbol: "waveform.path", tint: .green)
            settingsEntry(.appleWatch, title: "Apple Watch", subtitle: "Independent readings, even with your phone off.",
                          symbol: "applewatch", tint: .gray)
            settingsEntry(.systemFeatures, title: "Shortcuts & Controls", subtitle: "Siri actions and confirmed miner controls.",
                          symbol: "square.stack.3d.up", tint: .indigo)
        }
        #endif
    }

    var fleetToolsSection: some View {
        FleetSettingsSection("Fleet tools", footer: Self.toolsNote) {
            let energyEntry = settingsEntry(.energy, title: "Electricity estimates", subtitle: "Project running costs from measured power.",
                                            symbol: "bolt.fill", tint: .yellow)
            let reportEntry = settingsEntry(.reports, title: "Fleet reports", subtitle: "Private snapshot reports in PDF or CSV.",
                                            symbol: "doc.text.fill", tint: .green)
            energyEntry.fleetTourTarget("guide.energyEntry")
            reportEntry.fleetTourTarget("guide.reportEntry")
            settingsEntry(.backup, title: "Fleet backup", subtitle: "Export addresses and preview a safe restore.",
                          symbol: "arrow.triangle.2.circlepath", tint: .teal)
        }
    }

    var exploreSection: some View {
        FleetSettingsSection("Explore", footer: "Exit the pool icon demo to return to your fleet.") {
            #if HASHFLEET_DESKTOP_ADAPTER
            if !isGuided, !store.isGuidedDemo, let onOpenFeatureTour {
                let essentials = offersEssentialsWalkthrough
                let title = featureTourTitle(essentials: essentials)
                Button { onOpenFeatureTour(essentials) } label: { featureTourLabel }
                    .desktopSidebarControl(title, id: "monitoring.featureTour", help: featureTourSubtitle(essentials: essentials))
                    .fleetSettingsNavigationRow()
            }
            #else
            featureTourEntry
                .fleetSettingsNavigationRow()
                .accessibilityIdentifier("monitoring.featureTour")
            #endif
            Button {
                store.loadPoolIconDemo()
                #if HASHFLEET_DESKTOP_ADAPTER
                showPoolIconDemo()
                #else
                showPoolIconDemo?()
                #endif
            } label: {
                MonitoringDestinationLabel(
                    title: "Pool icon demo", subtitle: "Mock miners for each supported pool and coin.",
                    symbol: "sparkles", tint: .pink
                )
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            .desktopSidebarControl("Pool icon demo", id: "monitoring.poolIconDemo")
            .fleetSettingsNavigationRow()
            #else
            .buttonStyle(.plain)
            .fleetSettingsNavigationRow()
            .accessibilityIdentifier("monitoring.poolIconDemo")
            #endif
        }
    }
}
