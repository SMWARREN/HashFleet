#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

struct FleetTemperatureAlertsView: View {
    let devices: [MinerDevice]
    let preferences: FleetTemperatureAlertPreferences
    var isDemo = false
    var onOpenMiner: ((MinerDevice) -> Void)? = nil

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
                        message: demoNote,
                        tint: FleetTheme.accent)
                }
                #if !HASHFLEET_DESKTOP_ADAPTER
                .fleetSectionFullWidth()
                #endif
            }
            if showsSavedPolicies, let error = preferences.persistenceError {
                FleetMinerAlertStorageNotice(message: error, identifierPrefix: "temperatureAlerts")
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
        .navigationTitle("Temperature alerts")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("temperatureAlerts.fleetPage")
        #else
        .background(FleetTheme.canvas)
        #endif
    }

    private var roster: some View {
        FleetMinerAlertRoster(
            devices: devices,
            symbol: "thermometer.medium",
            unit: "°C",
            emptyMessage: "Add a miner to configure its temperature alert.",
            identifierPrefix: "temperatureAlerts",
            policy: { deviceID in
                let policy = showsSavedPolicies ? preferences.policy(for: deviceID) : MinerTemperatureAlertPolicy()
                return (policy.isEnabled, policy.thresholdCelsius)
            },
            onOpenMiner: onOpenMiner,
            destination: { device in
                MinerTemperatureAlertSettingsView(device: device, preferences: preferences)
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
        "Temperature alerts apply to saved miners. Demo telemetry never triggers them."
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
                    symbol: "shield.lefthalf.filled", title: "Best-effort warnings",
                    message: "Checks depend on fresh readings and notification delivery. Keep your miner’s own thermal protections enabled.",
                    tint: FleetTheme.warning
                )
                #endif
            }
        }
    }
}
