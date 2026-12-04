import SwiftUI
import HashFleetCore

struct FleetTemperatureAlertsView: View {
    let devices: [MinerDevice]
    let preferences: FleetTemperatureAlertPreferences
    var isDemo = false

    var body: some View {
        FleetSettingsForm(minimumRows: 1) {
            FleetMinerAlertHero(
                title: "Temperature alerts",
                message: "Set an optional warning for the primary chip on each saved miner.",
                identifier: "temperatureAlerts.fleetHero",
                symbol: "thermometer.high"
            )
            if isDemo {
                FleetSettingsSection {
                    MonitoringNoteRow(symbol: "flask", title: "Demo fleet",
                        message: "Temperature alerts apply to saved miners. Demo telemetry never triggers them.",
                        tint: FleetTheme.accent)
                }
                .fleetSectionFullWidth()
            }
            if let error = preferences.persistenceError {
                FleetMinerAlertStorageNotice(message: error, identifierPrefix: "temperatureAlerts")
            }
            FleetMinerAlertRoster(
                devices: devices,
                symbol: "thermometer.medium",
                unit: "°C",
                emptyMessage: "Add a miner to configure its temperature alert.",
                identifierPrefix: "temperatureAlerts",
                policy: { deviceID in
                    let policy = preferences.policy(for: deviceID)
                    return (policy.isEnabled, policy.thresholdCelsius)
                },
                destination: { device in
                    MinerTemperatureAlertSettingsView(device: device, preferences: preferences)
                }
            )
            guidanceSection
        }
        .scrollContentBackground(.hidden)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .navigationTitle("Temperature alerts")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("temperatureAlerts.fleetPage")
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
                    symbol: "shield.lefthalf.filled", title: "Best-effort warnings",
                    message: "Checks depend on fresh readings and notification delivery. Keep your miner’s own thermal protections enabled.",
                    tint: FleetTheme.warning
                )
            }
        }
    }
}
