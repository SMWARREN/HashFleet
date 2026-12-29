#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

struct MinerTemperatureAlertSettingsView: View {
    let device: MinerDevice
    @State private var model: MinerTemperatureAlertSettingsModel
    #if HASHFLEET_DESKTOP_ADAPTER
    let isDemo: Bool
    let allowsPreferenceChanges: Bool
    let canSave: (@MainActor @Sendable () -> Bool)?
    var onCancel: (@MainActor @Sendable () -> Void)? = nil

    init(
        device: MinerDevice, preferences: FleetTemperatureAlertPreferences,
        isDemo: Bool = false, allowsPreferenceChanges: Bool = true,
        canSave: (@MainActor @Sendable () -> Bool)? = nil,
        onCancel: (@MainActor @Sendable () -> Void)? = nil
    ) {
        self.device = device
        self.isDemo = isDemo
        self.allowsPreferenceChanges = allowsPreferenceChanges && !isDemo
        self.canSave = canSave
        self.onCancel = onCancel
        _model = State(wrappedValue: MinerTemperatureAlertSettingsModel(
            deviceID: device.id, preferences: preferences,
            allowsPreferenceChanges: allowsPreferenceChanges && !isDemo, loadsSavedPolicy: !isDemo,
            canSave: canSave,
            requestAuthorization: { true }
        ))
    }
    #else
    @FocusState private var editingThreshold: Bool
    private let thresholdAnchor = "temperatureAlerts.threshold"

    init(device: MinerDevice, preferences: FleetTemperatureAlertPreferences) {
        self.device = device
        _model = State(initialValue: MinerTemperatureAlertSettingsModel(deviceID: device.id, preferences: preferences))
    }
    #endif

    var body: some View {
#if HASHFLEET_DESKTOP_ADAPTER
        desktopBody
#else
        FleetSettingsForm(minimumRows: 1) {
            FleetMinerAlertHero(
                title: device.name,
                message: "Watch for high temperatures on this miner’s primary chip.",
                identifier: "temperatureAlerts.minerHero",
                symbol: "thermometer.high"
            )
            policySection
            behaviorSection
            deliverySection
        }
        .fleetRevealEditingField(editingThreshold ? thresholdAnchor : nil)
        .scrollContentBackground(.hidden)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .navigationTitle("Temperature alert")
        .navigationBarTitleDisplayMode(.inline)
        .fleetEditingDone(editingThreshold, identifier: "temperatureAlerts.keyboardDone") { editingThreshold = false }
        .accessibilityIdentifier("temperatureAlerts.minerPage")
#endif
    }

#if HASHFLEET_DESKTOP_ADAPTER
    private var desktopBody: some View {
        FleetSettingsForm(minimumRows: 1) {
            FleetMinerAlertHero(title: device.name,
                message: "Watch for high temperatures on this miner’s primary chip.",
                identifier: "temperatureAlerts.minerHero", symbol: "thermometer.high")
            FleetSettingsSection("Alert settings") {
                Toggle("Enable temperature alerts", isOn: $model.isEnabled)
                    .disabled(!allowsPreferenceChanges || model.isSaving)
                    .fleetOverviewID("temperatureAlerts.enabled")
                FleetMinerAlertThresholdInput(
                    title: "Alert threshold", unit: "°C", text: $model.thresholdText,
                    isDisabled: !allowsPreferenceChanges || model.isSaving,
                    accessibilityIdentifier: "temperatureAlerts.threshold")
                if model.proposedPolicy == nil {
                    Text(MinerTemperatureAlertPolicy.ValidationError.invalidThreshold.localizedDescription)
                }
                if !allowsPreferenceChanges {
                    Text(isDemo ? "Demo/sample alert settings are read-only." : "Alert preferences are read-only in the offline workspace.")
                }
                Button("Save alert settings") {
                    guard allowsPreferenceChanges, canSave?() ?? true, model.proposedPolicy != nil, model.hasChanges else { return }
                    Task { await model.save() }
                }
                .desktopSidebarControl("Save alert settings", id: "temperatureAlerts.save")
                .disabled(!allowsPreferenceChanges || !(canSave?() ?? true) || model.isSaving || model.proposedPolicy == nil || !model.hasChanges)
                if let onCancel {
                    Button("Cancel") { onCancel() }
                        .desktopSidebarControl("Cancel", id: "temperatureAlerts.cancel")
                }
                if let message = model.savedMessage { Text(message) }
                if let issue = model.saveIssue { Text(issue.message) }
            }
            FleetSettingsSection("Notification delivery") {
                Text("Windows notification delivery is unavailable. Saved thresholds are app-local preferences only.")
            }
        }
    }
#endif

#if !HASHFLEET_DESKTOP_ADAPTER
    private var policySection: some View {
        FleetSettingsSection("Alert settings", footer: "Settings are stored in Hash Fleet for this miner.") {
            FleetSettingsRow(showsSeparator: false) {
                VStack(alignment: .leading, spacing: 11) {
                    Toggle("Enable temperature alerts", isOn: $model.isEnabled)
                        .fleetFont(.subheadline, weight: .semibold)
                        .frame(minHeight: 44)
                        .disabled(model.isSaving)
                        .accessibilityIdentifier("temperatureAlerts.enabled")
                    Divider().accessibilityHidden(true)
                    FleetMinerAlertThresholdField(
                        unit: "°C", range: MinerTemperatureAlertPolicy.thresholdRange,
                        accessibilityLabel: "Alert threshold in degrees Celsius", identifierPrefix: "temperatureAlerts",
                        validationError: model.proposedPolicy == nil
                            ? MinerTemperatureAlertPolicy.ValidationError.invalidThreshold.localizedDescription : nil,
                        isSaving: model.isSaving, text: $model.thresholdText, isEditing: $editingThreshold
                    )
                    if let issue = model.saveIssue {
                        FleetMinerAlertSaveNotice(issue: issue, identifierPrefix: "temperatureAlerts")
                    }
                    Button("Save alert settings") {
                        editingThreshold = false
                        Task { await model.save() }
                    }
                    .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
                    .disabled(model.isSaving || model.proposedPolicy == nil || !model.hasChanges)
                    .accessibilityIdentifier("temperatureAlerts.save")
                    saveFeedback
                }
            }
            .id(thresholdAnchor)
        }
    }

    @ViewBuilder
    private var saveFeedback: some View {
        if model.isSaving {
            ProgressView("Checking notification permission…")
        } else if let message = model.savedMessage {
            Label(message, systemImage: "checkmark.circle")
                .foregroundStyle(FleetTheme.positive)
                .accessibilityIdentifier("temperatureAlerts.saved")
        } else if model.saveIssue == nil && model.hasChanges {
            Text("Changes are not applied until you save.")
                .foregroundStyle(FleetTheme.secondary)
        }
    }

    private var behaviorSection: some View {
        let rearm = MinerTemperatureAlertPolicy.hysteresisCelsius.formatted()
        let cooldown = Int(MinerTemperatureAlertPolicy.cooldown / 60)
        return FleetSettingsSection("When an alert is detected") {
            VStack(alignment: .leading, spacing: 8) {
                MonitoringNoteRow(symbol: "thermometer.high", title: "Trigger at the threshold",
                    message: "The first fresh chip reading at or above your threshold can send a warning.", tint: FleetTheme.accent)
                Divider().accessibilityHidden(true)
                MonitoringNoteRow(symbol: "arrow.counterclockwise", title: "Rearm after cooling",
                    message: "One warning per hot episode. A fresh reading at least \(rearm) °C below the threshold rearms the alert.")
                Divider().accessibilityHidden(true)
                MonitoringNoteRow(symbol: "clock", title: "\(cooldown)-minute cooldown",
                    message: "The cooldown still applies after a settings change or app restart.")
            }
        }
    }

    private var deliverySection: some View {
        FleetSettingsSection("Notification delivery") {
            VStack(alignment: .leading, spacing: 10) {
                MonitoringNoteRow(
                    symbol: "bell.badge",
                    title: "Local delivery",
                    message: deliveryDetail,
                    tint: FleetTheme.accent
                )
                MonitoringNoteRow(
                    symbol: "exclamationmark.shield",
                    title: "Follow your miner’s thermal limits",
                    message: "This is a best-effort warning. Rely on the miner’s hardware protections for automatic shutdown.",
                    tint: FleetTheme.warning
                )
                if model.saveIssue != .permissionDenied {
                    FleetMinerAlertSettingsButton(identifierPrefix: "temperatureAlerts")
                }
            }
        }
        .fleetSectionFullWidth()
    }

    private var deliveryDetail: String {
        #if os(macOS)
        "Notifications require permission, a reachable miner and fresh readings. Hash Fleet keeps checking while its window is closed, until you quit the app."
        #else
        "Warnings appear in Hash Fleet while it’s open. Away from the app, delivery needs permission, fresh readings and a reachable miner. "
            + "\(FleetDeviceCopy.current.systemName) schedules background checks. Force-quitting stops these checks until you reopen Hash Fleet. "
            + "Focus and Scheduled Summary can delay delivery."
        #endif
    }
#endif
}
