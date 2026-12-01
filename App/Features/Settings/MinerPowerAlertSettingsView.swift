import SwiftUI
import HashFleetCore

struct MinerPowerAlertSettingsView: View {
    let device: MinerDevice
    @State private var model: MinerPowerAlertSettingsModel
    @FocusState private var editingThreshold: Bool
    private let thresholdAnchor = "powerAlerts.threshold"

    init(device: MinerDevice, preferences: FleetPowerAlertPreferences) {
        self.device = device
        _model = State(initialValue: MinerPowerAlertSettingsModel(deviceID: device.id, preferences: preferences))
    }

    var body: some View {
        FleetSettingsForm(minimumRows: 1) {
            FleetMinerAlertHero(
                title: device.name,
                message: "Get notified when this miner reaches its wattage threshold and when power recovers.",
                identifier: "powerAlerts.minerHero",
                symbol: "bolt.trianglebadge.exclamationmark.fill"
            )
            policySection
            behaviorSection
            deliverySection
        }
        .fleetRevealEditingField(editingThreshold ? thresholdAnchor : nil)
        .scrollContentBackground(.hidden)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .navigationTitle("Power alert")
        .navigationBarTitleDisplayMode(.inline)
        .fleetEditingDone(editingThreshold, identifier: "powerAlerts.keyboardDone") { editingThreshold = false }
        .accessibilityIdentifier("powerAlerts.minerPage")
    }

    private var policySection: some View {
        FleetSettingsSection("Alert settings", footer: "Settings are stored in Hash Fleet for this miner.") {
            FleetSettingsRow(showsSeparator: false) {
                VStack(alignment: .leading, spacing: 11) {
                    Toggle("Enable power alerts", isOn: $model.isEnabled)
                        .fleetFont(.subheadline, weight: .semibold)
                        .frame(minHeight: 44)
                        .disabled(model.isSaving)
                        .accessibilityIdentifier("powerAlerts.enabled")
                    Divider().accessibilityHidden(true)
                    FleetMinerAlertThresholdField(
                        unit: "W", range: MinerPowerAlertPolicy.thresholdRange,
                        accessibilityLabel: "Alert threshold in watts", identifierPrefix: "powerAlerts",
                        validationError: model.proposedPolicy == nil
                            ? MinerPowerAlertPolicy.ValidationError.invalidThreshold.localizedDescription : nil,
                        isSaving: model.isSaving, text: $model.thresholdText, isEditing: $editingThreshold
                    )
                    if let issue = model.saveIssue {
                        FleetMinerAlertSaveNotice(issue: issue, identifierPrefix: "powerAlerts")
                    }
                    Button("Save alert settings") {
                        editingThreshold = false
                        Task { await model.save() }
                    }
                    .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
                    .disabled(model.isSaving || model.proposedPolicy == nil || !model.hasChanges)
                    .accessibilityIdentifier("powerAlerts.save")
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
                .accessibilityIdentifier("powerAlerts.saved")
        } else if model.saveIssue == nil && model.hasChanges {
            Text("Changes are not applied until you save.")
                .foregroundStyle(FleetTheme.secondary)
        }
    }

    private var behaviorSection: some View {
        let recoveryMargin = MinerPowerAlertPolicy.hysteresisWatts.formatted()
        let cooldown = Int(MinerPowerAlertPolicy.cooldown / 60)
        return FleetSettingsSection("When power changes") {
            VStack(alignment: .leading, spacing: 8) {
                MonitoringNoteRow(symbol: "bolt.fill", title: "High-power warning",
                    message: "The first fresh reading at or above the threshold can trigger a warning.",
                    tint: FleetTheme.accent)
                Divider().accessibilityHidden(true)
                MonitoringNoteRow(symbol: "arrow.down.circle", title: "Recovery notice",
                    message: "After an alert, a fresh reading at least \(recoveryMargin) W below the threshold can send a recovery notice.")
                Divider().accessibilityHidden(true)
                MonitoringNoteRow(symbol: "clock", title: "\(cooldown)-minute cooldown",
                    message: "The wait between high-power warnings applies across settings changes and app restarts.")
            }
        }
    }

    private var deliverySection: some View {
        FleetSettingsSection("Notification delivery") {
            VStack(alignment: .leading, spacing: 10) {
                MonitoringNoteRow(
                    symbol: "bell.badge",
                    title: "High-power and recovery notifications",
                    message: deliveryDetail,
                    tint: FleetTheme.accent
                )
                MonitoringNoteRow(
                    symbol: "exclamationmark.shield",
                    title: "Follow the manufacturer’s limits",
                    message: "Hash Fleet provides best-effort warnings. Use any built-in safeguards for hardware protection.",
                    tint: FleetTheme.warning
                )
                if model.saveIssue != .permissionDenied {
                    FleetMinerAlertNotificationSettingsButton(identifierPrefix: "powerAlerts")
                }
            }
        }
        .fleetSectionFullWidth()
    }

    private var deliveryDetail: String {
        let requirement = "Turn on High-power alerts in Notifications and banners. Notices appear in the app while you use Hash Fleet. "
            + "Local notifications away from the app require system permission. "
        #if os(macOS)
        return requirement + "Hash Fleet checks reachable miners while its window is closed, until you quit the app. "
            + "Focus and notification settings can delay delivery."
        #else
        return requirement + "\(FleetDeviceCopy.current.systemName) schedules background checks. "
            + "Force-quitting stops them until you reopen Hash Fleet. Focus and Scheduled Summary can delay delivery."
        #endif
    }
}
