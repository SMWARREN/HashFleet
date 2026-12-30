import SwiftCrossUI

/// Windows keeps the original alert choices in app-local preferences. These switches are useful
/// because the activity history filters the same journal through FleetNotificationEvent.isEnabled;
/// they do not enable or imply Windows OS notification delivery.
struct FleetNotificationSettingsDesktopSections: View {
    let store: FleetStore
    @Bindable private var preferences: FleetPreferences
    @Environment(\.fleetGuidedDemo) private var guidedDemo

    init(store: FleetStore) {
        self.store = store
        self.preferences = store.preferences
    }

    private var isReadOnly: Bool {
        store.isDemo || store.isGuidedDemo || guidedDemo
    }

    var body: some View {
        FleetSettingsSection {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Fleet notifications")
                        .desktopTextAccessibility(id: "notifications.hero", isHeading: true)
                        .fleetFont(.title2, weight: .bold)
                        .fleetOverviewInk(FleetTheme.ink)
                    Text("Choose which mining events appear in Hash Fleet’s local activity history.")
                        .fleetFont(.callout)
                        .fleetOverviewInk(FleetTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                MonitoringNoteRow(
                    symbol: "bell.slash",
                    title: "Windows notification delivery is unavailable",
                    message: "These saved choices only filter Hash Fleet’s local activity history. No system notification will be sent.",
                    tint: FleetTheme.warning
                )
                .fleetOverviewID("notifications.deliveryUnavailable")
                if isReadOnly {
                    MonitoringNoteRow(symbol: "flask", title: "Read-only preview",
                        message: "Demo and guided-demo alert choices stay unchanged.", tint: FleetTheme.accent)
                        .fleetOverviewID("notifications.readOnly")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fleetCard(padding: 16, border: FleetTheme.controlBorder.opacity(0.55), cornerRadius: 18)
        }

        FleetSettingsSection("Choose your alerts", footer: FleetNotificationSettingsCopy.frequencyExplanation) {
            VStack(alignment: .leading, spacing: 10) {
                alertControl(
                    "Block-found alerts",
                    explanation: """
                    When a miner reports a block counter increase or a new block-found flag. \
                    A high-difficulty share alone does not qualify.
                    """,
                    id: "preferences.blockNotifications",
                    get: { preferences.blockNotificationsEnabled },
                    set: { preferences.blockNotificationsEnabled = $0 }
                )
                alertControl(
                    "Best-share alerts",
                    explanation: """
                    Controls all-time best-share alerts. The all-time record takes priority \
                    when both improve.
                    """,
                    id: "preferences.bestShareNotifications",
                    get: { preferences.bestShareNotificationsEnabled },
                    set: { preferences.bestShareNotificationsEnabled = $0 }
                )
                alertControl(
                    "Session-best alerts",
                    explanation: """
                    Show session-best events in activity history. Turn this off here or in Fleet activity \
                    to keep only all-time record alerts.
                    """,
                    id: "preferences.sessionBestNotifications",
                    get: { preferences.sessionBestNotificationsEnabled },
                    set: { preferences.sessionBestNotificationsEnabled = $0 },
                    canChange: { preferences.bestShareNotificationsEnabled }
                )
                alertControl(
                    "Disconnect alerts",
                    explanation: """
                    When a miner loses its connection and when it comes back online. \
                    Each outage alerts once.
                    """,
                    id: "preferences.disconnectNotifications",
                    get: { preferences.stateChangeNotificationsEnabled },
                    set: { preferences.stateChangeNotificationsEnabled = $0 }
                )
                alertControl(
                    "Metric-change alerts",
                    explanation: """
                    When hashrate, power, or efficiency moves outside its recent range, \
                    or a reachable miner stops hashing.
                    """,
                    id: "preferences.metricAlertNotifications",
                    get: { preferences.metricAlertNotificationsEnabled },
                    set: { preferences.metricAlertNotificationsEnabled = $0 }
                )
                alertControl(
                    "High-power alerts",
                    explanation: """
                    When power crosses a miner’s wattage limit in either direction. \
                    Set the limit in Power alerts.
                    """,
                    id: "preferences.powerAlertNotifications",
                    get: { preferences.powerAlertNotificationsEnabled },
                    set: { preferences.powerAlertNotificationsEnabled = $0 }
                )
            }
            .fleetCard(padding: 14, border: FleetTheme.controlBorder.opacity(0.55), cornerRadius: 18)
        }
        .fleetOverviewID("notifications.alertChoices")

        FleetSettingsSection("What to expect") {
            MonitoringNoteRow(symbol: "bell.badge", title: "On-screen events stay in Hash Fleet",
                message: "This Windows build records activity inside Hash Fleet. It does not send system notifications or show the Apple celebration banner.", tint: FleetTheme.accent)
            MonitoringNoteRow(
                symbol: "clock", title: "Event-based, not scheduled",
                message: """
                The first reading establishes a baseline and does not alert. Unchanged readings do not alert again. \
                Checks can miss events between readings, and alerts from several miners may arrive together after a gap.
                """,
                tint: FleetTheme.accent
            )
        }
        .fleetOverviewID("notifications.expectations")
    }

    private func alertControl(
        _ title: String,
        explanation: String,
        id: String,
        get: @escaping () -> Bool,
        set: @escaping (Bool) -> Void,
        canChange: @escaping () -> Bool = { true }
    ) -> some View {
        FleetSettingsRow {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 12) {
                    Text(title).fleetFont(.subheadline, weight: .semibold).fleetOverviewInk(FleetTheme.ink)
                    Spacer(minLength: 4)
                    DesktopLabeledSwitch(title: title, id: id, help: explanation, isOn: Binding(
                        get: get,
                        set: { enabled in
                            guard !isReadOnly, canChange() else { return }
                            set(enabled)
                        }
                    ))
                    .disabled(isReadOnly || !canChange())
                }
                Text(explanation).fleetFont(.caption).fleetOverviewInk(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fleetOverviewID("notifications.choice.\(id)")
    }
}
