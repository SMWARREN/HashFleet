import SwiftUI
import HashFleetCore

struct FleetPowerAlertsView: View {
    let devices: [MinerDevice]
    let preferences: FleetPowerAlertPreferences
    var isDemo = false

    var body: some View {
        FleetSettingsForm(minimumRows: 1) {
            FleetMinerAlertHero(
                title: "Power alerts",
                message: "Set a wattage threshold for high-power and recovery notifications.",
                identifier: "powerAlerts.fleetHero",
                symbol: "bolt.trianglebadge.exclamationmark.fill"
            )
            if isDemo {
                FleetSettingsSection {
                    MonitoringNoteRow(symbol: "flask", title: "Demo fleet",
                        message: "Power alerts apply to saved miners. Demo telemetry never triggers them.",
                        tint: FleetTheme.accent)
                }
                .fleetSectionFullWidth()
            }
            if let error = preferences.persistenceError {
                FleetMinerAlertStorageNotice(message: error, identifierPrefix: "powerAlerts")
            }
            FleetMinerAlertRoster(
                devices: devices,
                symbol: "bolt.fill",
                unit: "W",
                emptyMessage: "Add a miner to configure its power alert.",
                identifierPrefix: "powerAlerts",
                policy: { deviceID in
                    let policy = preferences.policy(for: deviceID)
                    return (policy.isEnabled, policy.thresholdWatts)
                },
                destination: { device in
                    MinerPowerAlertSettingsView(device: device, preferences: preferences)
                }
            )
            guidanceSection
        }
        .scrollContentBackground(.hidden)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .navigationTitle("Power alerts")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("powerAlerts.fleetPage")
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
                MonitoringNoteRow(
                    symbol: "bell.badge", title: "Enable fleet notifications",
                    message: "Turn on High-power alerts in Notifications and banners for high-power and recovery notices.",
                    tint: FleetTheme.accent
                )
            }
        }
    }
}
