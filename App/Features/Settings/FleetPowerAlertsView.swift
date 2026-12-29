#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

struct FleetPowerAlertsView: View {
    let devices: [MinerDevice]
    let preferences: FleetPowerAlertPreferences
    var isDemo = false
    var onOpenMiner: ((MinerDevice) -> Void)? = nil

    var body: some View {
        FleetSettingsForm(minimumRows: 1) {
            FleetMinerAlertHero(
                title: "Power alerts",
                message: heroMessage,
                identifier: "powerAlerts.fleetHero",
                symbol: "bolt.trianglebadge.exclamationmark.fill"
            )
            if isDemo {
                FleetSettingsSection {
                    MonitoringNoteRow(symbol: "flask", title: "Demo fleet",
                        message: demoNote,
                        tint: FleetTheme.accent)
                }
                #if !HASHFLEET_DESKTOP_ADAPTER
                .fleetSectionFullWidth()
                #endif
            }
            if showsSavedPolicies, let error = preferences.persistenceError {
                FleetMinerAlertStorageNotice(message: error, identifierPrefix: "powerAlerts")
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopSettingsPair { roster } second: { guidanceSection }
            #else
            roster
            guidanceSection
            #endif
        }
        #if !HASHFLEET_DESKTOP_ADAPTER
        .scrollContentBackground(.hidden)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .navigationTitle("Power alerts")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("powerAlerts.fleetPage")
        #else
        .background(FleetTheme.canvas)
        #endif
    }

    private var heroMessage: String {
        #if HASHFLEET_DESKTOP_ADAPTER
        "Set a wattage threshold for each miner. Saved thresholds stay on this device."
        #else
        "Set a wattage threshold for high-power and recovery notifications."
        #endif
    }

    private var roster: some View {
        FleetMinerAlertRoster(
            devices: devices,
            symbol: "bolt.fill",
            unit: "W",
            emptyMessage: "Add a miner to configure its power alert.",
            identifierPrefix: "powerAlerts",
            policy: { deviceID in
                let policy = showsSavedPolicies ? preferences.policy(for: deviceID) : MinerPowerAlertPolicy()
                return (policy.isEnabled, policy.thresholdWatts)
            },
            onOpenMiner: onOpenMiner,
            destination: { device in
                MinerPowerAlertSettingsView(device: device, preferences: preferences)
            }
        )
    }

    private var showsSavedPolicies: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        !isDemo
        #else
        true
        #endif
    }

    private var demoNote: String {
        #if HASHFLEET_DESKTOP_ADAPTER
        "Demo alert preferences are read-only and do not modify saved miners."
        #else
        "Power alerts apply to saved miners. Demo telemetry never triggers them."
        #endif
    }

    private var guidanceSection: some View {
        FleetSettingsSection("About these alerts") {
            VStack(alignment: .leading, spacing: 10) {
                MonitoringNoteRow(
                    symbol: "slider.horizontal.3", title: "Opt in per miner",
                    message: "Alerts start off. Each miner’s threshold is saved in Hash Fleet.",
                    tint: FleetTheme.accent
                )
                Divider().accessibilityHidden(true)
                #if HASHFLEET_DESKTOP_ADAPTER
                MonitoringNoteRow(
                    symbol: "bell.badge", title: "Notification delivery",
                    message: "Windows notification delivery is unavailable. Saved thresholds remain app-local preferences only.",
                    tint: FleetTheme.warning
                )
                #else
                MonitoringNoteRow(
                    symbol: "bell.badge", title: "Enable fleet notifications",
                    message: "Turn on High-power alerts in Notifications and banners for high-power and recovery notices.",
                    tint: FleetTheme.accent
                )
                #endif
            }
        }
    }
}
