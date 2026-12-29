#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif

private enum FleetNotificationSettingsCopy {
    static let deliveryCardTitle = "Check delivery"
    static let testActionTitle = "Send a local test notification"
    static let testActionDescription = "Send a local test to this device. Your saved alert choices stay unchanged."
    static let frequencyExplanation = "Event-based, not scheduled. The first reading establishes a baseline and does not alert. Unchanged readings do not alert again. Checks can miss events between readings, and alerts from several miners may arrive together after a gap."
}

#if !HASHFLEET_DESKTOP_ADAPTER
struct FleetNotificationSettingsView: View {
    let preferences: FleetPreferences
    var onPreviewCelebration: ((FleetCelebration.Kind) -> Void)?

    var body: some View {
        FleetSettingsForm {
            FleetNotificationSettingsSections(
                preferences: preferences,
                onPreviewCelebration: onPreviewCelebration
            )
        }
        .scrollContentBackground(.hidden)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Shared with Preferences so existing navigation paths and automation identifiers keep working.
struct FleetNotificationSettingsSections: View {
    private let onPreviewCelebration: ((FleetCelebration.Kind) -> Void)?
    @State private var model: FleetNotificationSettingsModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.fleetGuidedDemo) private var guidedDemo
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        preferences: FleetPreferences,
        onPreviewCelebration: ((FleetCelebration.Kind) -> Void)? = nil
    ) {
        self.onPreviewCelebration = onPreviewCelebration
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        let blocked = arguments.contains("--ui-test-notification-delivery=blocked")
        if arguments.contains("--ui-testing"),
           blocked || arguments.contains("--ui-test-notification-delivery=failed") {
            _model = State(initialValue: FleetNotificationSettingsModel(
                preferences: preferences,
                readAccess: { .init(authorization: blocked ? .denied : .authorized) },
                postTestNotification: { throw CocoaError(.fileWriteUnknown) }
            ))
            return
        }
        #endif
        _model = State(initialValue: FleetNotificationSettingsModel(preferences: preferences))
    }

    var body: some View {
        Group {
            deliveryCheckSection
                .task { if !guidedDemo { await model.refresh() } }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active && !guidedDemo {
                        Task { await model.refresh() }
                    }
                }
            celebrationPreviewSection
            alertsSection
#if os(iOS)
            FleetRemotePushSettingsSection()
#endif
            deliverySection
        }
    }

    private var deliveryCheckSection: some View {
        FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            VStack(alignment: .leading, spacing: 12) {
                notificationHero
                FleetMinerDetailGrid(maximumColumns: 2, minimumColumnWidth: deliveryColumnWidth, spacing: 10) {
                    deliveryCard("Notification access", symbol: "bell.badge") {
                        permissionControls
                    }
                    deliveryCard(FleetNotificationSettingsCopy.deliveryCardTitle, symbol: "paperplane") {
                        testNotificationControls
                    }
                }
            }
            .fleetTourTarget("guide.notificationCheckRow")
        }
        .fleetSectionFullWidth()
    }

    private var deliveryColumnWidth: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 460 : 290
    }

    private var notificationHero: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return HStack(alignment: .top, spacing: 13) {
            Image(systemName: "bell.badge.fill")
                .fleetFont(.title3, weight: .semibold)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 44, height: 44)
                .background(FleetWelcomeLighting.amber.opacity(0.16), in: RoundedRectangle(cornerRadius: 13))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text("Fleet notifications")
                    .fleetFont(.title2, weight: .bold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("notifications.hero")
                supportingText("Get alerts about your miners and preview the banners for mining milestones.")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.32)).allowsHitTesting(false) }
    }

    private func deliveryCard<Content: View>(
        _ title: String,
        symbol: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            cardHeading(title, symbol: symbol)
            VStack(alignment: .leading, spacing: 6) { content() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: 14, border: FleetTheme.controlBorder.opacity(0.55), cornerRadius: 18)
    }

    @ViewBuilder
    private var permissionControls: some View {
        permissionStatus
            .frame(maxHeight: .infinity, alignment: .topLeading)
        openNotificationSettings
    }

    @ViewBuilder
    private var permissionStatus: some View {
        if guidedDemo {
            MonitoringNoteRow(
                symbol: "flask", title: "Sample permission state",
                message: "System notification permission stays unchanged during the guided demo.",
                tint: FleetTheme.accent
            )
        } else if let access = model.access {
            MonitoringNoteRow(
                symbol: access.permitsNotifications ? "checkmark.circle" : "bell.slash",
                title: access.title,
                message: access.explanation,
                tint: access.authorization == .denied ? FleetTheme.warning : FleetTheme.accent
            )
            .accessibilityIdentifier("notifications.permissionStatus")
        } else {
            ProgressView("Checking notification permission…")
                .accessibilityIdentifier("notifications.checkingPermission")
        }
    }

    @ViewBuilder
    private var openNotificationSettings: some View {
        Button {
            Task { @MainActor in
                let success = await FleetExternalURL.open(FleetNotificationSettingsModel.settingsURL, using: openURL)
                guard !Task.isCancelled else { return }
                model.settingsDidOpen(success)
            }
        } label: {
            Label(FleetDeviceCopy.hostNotificationSettingsButtonTitle, systemImage: "arrow.up.forward.app")
        }
        .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
        .accessibilityHint("Opens system settings to manage Hash Fleet notifications")
        .accessibilityIdentifier("notifications.openSettings")
        if let error = model.error {
            MonitoringNoteRow(symbol: "exclamationmark.triangle", message: error, tint: FleetTheme.warning)
                .accessibilityIdentifier("notifications.error")
        }
    }

    @ViewBuilder
    private var testNotificationControls: some View {
        supportingText(FleetNotificationSettingsCopy.testActionDescription)
            .frame(maxHeight: .infinity, alignment: .topLeading)
        if let message = model.testNotificationState.message, model.testNotificationState != .queued {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: model.testNotificationState == .blocked ? "bell.slash" : "exclamationmark.triangle")
                    .foregroundStyle(FleetTheme.warning)
                    .accessibilityHidden(true)
                Text(message)
                    .foregroundStyle(FleetTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("notifications.testResult")
            }
            .fleetFont(.subheadline)
            .fleetCard(padding: 10, fill: FleetTheme.raised,
                       border: FleetTheme.warning.opacity(0.38), cornerRadius: 11)
        }
        Button {
            Task { await model.sendTestNotification() }
        } label: {
            Label(FleetNotificationSettingsCopy.testActionTitle, systemImage: "bell.badge")
        }
        .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
        .disabled(model.isRequesting)
        .accessibilityIdentifier("preferences.sendTestNotification")
        .fleetTourTarget("guide.notificationTest")
        .accessibilityHint("Checks local notification delivery on this device.")
        if model.testNotificationState == .sending {
            ProgressView("Requesting test notification…")
                .accessibilityIdentifier("notifications.testSending")
        }
        if let message = model.testNotificationState.message, model.testNotificationState == .queued {
            MonitoringNoteRow(symbol: "info.circle", message: message, tint: FleetTheme.accent)
                .accessibilityIdentifier("notifications.testResult")
        }
    }

    private var celebrationPreviewSection: some View {
        FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    BitsyView(mood: .wave, size: 52)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Celebration previews")
                            .fleetFont(.headline)
                            .foregroundStyle(FleetTheme.ink)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("notifications.bitsy")
                        supportingText("Replay an illustrated banner inside Hash Fleet.")
                    }
                }
                FleetMinerDetailGrid(maximumColumns: 3,
                                     minimumColumnWidth: dynamicTypeSize.isAccessibilitySize ? 350 : 195,
                                     spacing: 8) {
                    previewButton(.bestShareAllTime, title: "Preview high-score celebration",
                                  symbol: "trophy.fill", identifier: "notifications.previewBestShare")
                    previewButton(.bestShareSession, title: "Preview session-best popup",
                                  symbol: "trophy", identifier: "notifications.previewSessionBest")
                    previewButton(.blockFound, title: "Preview block-found celebration",
                                  symbol: "cube.fill", identifier: "notifications.previewBlock")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fleetCard(padding: 14, border: FleetTheme.controlBorder.opacity(0.55), cornerRadius: 18)
        }
        .fleetSectionFullWidth()
    }

    private func previewButton(
        _ kind: FleetCelebration.Kind,
        title: String,
        symbol: String,
        identifier: String
    ) -> some View {
        Button {
            previewCelebration(kind)
        } label: {
            Label(title, systemImage: symbol)
        }
        .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
        .accessibilityIdentifier(identifier)
    }

    /// The app-wide notification window presents above Settings without navigating away.
    /// Use one owner only so a preview cannot be requested twice.
    private func previewCelebration(_ kind: FleetCelebration.Kind) {
        if let onPreviewCelebration {
            onPreviewCelebration(kind)
        } else {
            FleetCelebrationPreview.request(kind: kind)
        }
    }

    private var alertsSection: some View {
        FleetSettingsSection(
            "Choose your alerts",
            footer: FleetNotificationSettingsModel.frequencyExplanation,
            surface: nil,
            contentInsets: EdgeInsets(),
            listRowInsets: EdgeInsets()
        ) {
            FleetMinerDetailGrid(maximumColumns: 2, minimumColumnWidth: deliveryColumnWidth, spacing: 10) {
                alertGroup("Mining milestones", symbol: "trophy",
                           alerts: [.blockFound, .bestShare, .sessionBestShare])
                alertGroup("Miner health", symbol: "waveform.path.ecg",
                           alerts: [.disconnect, .metricChange, .power])
            }
            if model.isRequesting, model.testNotificationState != .sending {
                ProgressView("Updating notification permission…")
            }
        }
        .fleetSectionFullWidth()
    }

    private func alertGroup(
        _ title: String,
        symbol: String,
        alerts: [FleetNotificationSettingsModel.Alert]
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            cardHeading(title, symbol: symbol)
            ForEach(alerts, id: \.self) { alert in
                Rectangle()
                    .fill(FleetTheme.separator)
                    .frame(height: 1)
                    .accessibilityHidden(true)
                alertToggle(alert)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: 14, border: FleetTheme.controlBorder.opacity(0.55), cornerRadius: 18)
    }

    private func alertToggle(_ alert: FleetNotificationSettingsModel.Alert) -> some View {
        Toggle(isOn: Binding(
            get: { model.isSelected(alert) },
            set: { enabled in Task { await model.setEnabled(enabled, for: alert) } }
        )) {
            VStack(alignment: .leading, spacing: 4) {
                Text(alert.title)
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                supportingText(alert.explanation)
                if let deliveryNote = model.deliveryNote(for: alert) {
                    Text(deliveryNote)
                        .fleetFont(.footnote, weight: .semibold)
                        .foregroundStyle(FleetTheme.warning)
                }
            }
            .frame(minHeight: 44, alignment: .leading)
        }
        .disabled(model.isRequesting || model.access == nil
            || (alert == .sessionBestShare && !model.isSelected(.bestShare)))
        .accessibilityIdentifier(alert.identifier)
        .accessibilityHint("Record popups stay in the app until dismissed. Background notification delivery is best effort.")
    }

    private func cardHeading(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .fleetFont(.headline)
            .foregroundStyle(FleetTheme.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private func supportingText(_ message: String) -> some View {
        Text(message)
            .fleetFont(.subheadline)
            .foregroundStyle(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var deliverySection: some View {
        FleetSettingsSection {
#if os(iOS)
            MonitoringNoteRow(
                symbol: "clock",
                title: model.backgroundTitle,
                message: model.backgroundDetail,
                tint: model.backgroundRefreshStatus == .available ? FleetTheme.accent : FleetTheme.warning
            )
            .accessibilityIdentifier("notifications.backgroundStatus")
            DisclosureGroup("Local refresh details") {
                if let request = model.backgroundDiagnostics.refresh {
                    MonitoringNoteRow(symbol: "clock.arrow.circlepath", title: "Refresh request",
                        message: "\(request.requestedAt.formatted(date: .abbreviated, time: .shortened)): \(request.submission.explanation).")
                }
                if let request = model.backgroundDiagnostics.processing {
                    MonitoringNoteRow(symbol: "clock.arrow.circlepath", title: "Processing request",
                        message: "\(request.requestedAt.formatted(date: .abbreviated, time: .shortened)): \(request.submission.explanation).")
                }
                if let started = model.backgroundDiagnostics.startedAt {
                    MonitoringNoteRow(symbol: "wifi", title: "Last background check",
                        message: "\(started.formatted(date: .abbreviated, time: .shortened)): \(model.backgroundDiagnostics.outcome?.explanation ?? "Started; completion has not been recorded").")
                } else {
                    Text("No background check has been recorded yet. Opening Hash Fleet still refreshes local readings. A scheduled request is not proof that iOS ran it.")
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("These details stay on this device. Local checks need access to the miner network and do not require APNs. Widget display updates remain controlled by iOS.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityIdentifier("notifications.localRefreshDetails")
#endif
            DisclosureGroup("Why didn’t I receive an alert?") {
#if os(macOS)
                let deliverySettingsMessage = "Allow notifications for Hash Fleet in System Settings. Focus and notification settings may "
                    + "delay or silence alerts. Hash Fleet continues monitoring after its window closes; quitting "
                    + "the app stops local checks."
#else
                let deliverySettingsMessage = "Allow Notifications must be on for Hash Fleet. Check banners, sounds, Focus and Scheduled "
                    + "Summary. Force-quitting Hash Fleet prevents background checks until you open it again."
#endif
                MonitoringNoteRow(
                    symbol: "wifi",
                    title: "Your miner must be reachable",
                    message: FleetNotificationSettingsModel.connectionExplanation
                )
                MonitoringNoteRow(
                    symbol: "bell.badge",
                    title: "On-screen events stay in the app",
                    message: FleetNotificationSettingsModel.foregroundExplanation
                )
                MonitoringNoteRow(
                    symbol: "moon",
                    title: "Check notification delivery options",
                    message: deliverySettingsMessage
                )
            }
            .accessibilityIdentifier("notifications.troubleshooting")
        } header: {
            Text("What to expect")
        } footer: {
#if os(macOS)
            Text("""
                Event alerts use local monitoring and notifications. The workspace and menu bar are one app; \
                closing the window does not stop monitoring, while quitting does. No miner hardware settings \
                are changed.
                """)
#else
            Text("Event alerts use local monitoring. Scheduled internet push summaries are a separate, optional service above. Neither changes miner hardware.")
#endif
        }
        .listRowBackground(FleetTheme.surface)
    }
}
#endif

#if HASHFLEET_DESKTOP_ADAPTER
/// Static, non-actionable rendering of the original delivery-test card for its guided lesson only.
/// It owns no notification model or service and fails closed outside the active lesson target.
struct FleetNotificationSettingsLessonSections: View {
    let isGuidedLesson: Bool
    @Environment(\.fleetGuidedDemo) private var guidedDemo
    @Environment(\.fleetGuidedTargetID) private var requestedTarget

    init(isGuidedLesson: Bool) {
        self.isGuidedLesson = isGuidedLesson
    }

    var body: some View {
        if isGuidedLesson && guidedDemo && requestedTarget == "guide.notificationTest" {
            FleetSettingsSection {
                VStack(alignment: .leading, spacing: 10) {
                    Text(FleetNotificationSettingsCopy.deliveryCardTitle)
                        .fleetFont(.headline)
                        .fleetOverviewInk(FleetTheme.ink)
                    Text(FleetNotificationSettingsCopy.testActionTitle)
                        .fleetFont(.subheadline, weight: .semibold)
                        .fleetOverviewInk(FleetTheme.ink)
                        .fleetOverviewID("preferences.sendTestNotification")
                        .fleetTourTarget("guide.notificationTest")
                    Text("Lesson preview only. The original control sends a local test notification; this Windows preview does not request permission or send anything. Saved alert choices stay unchanged.")
                        .fleetFont(.subheadline)
                        .fleetOverviewInk(FleetTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .fleetCard(padding: 14, border: FleetTheme.controlBorder.opacity(0.55), cornerRadius: 18)
            }
        } else {
            EmptyView()
        }
    }
}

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
                alertControl("Block-found alerts", explanation: "When a miner reports a block counter increase or a new block-found flag. A high-difficulty share alone does not qualify.", id: "preferences.blockNotifications",
                    get: { preferences.blockNotificationsEnabled }, set: { preferences.blockNotificationsEnabled = $0 })
                alertControl("Best-share alerts", explanation: "Controls all-time best-share alerts. The all-time record takes priority when both improve.", id: "preferences.bestShareNotifications",
                    get: { preferences.bestShareNotificationsEnabled }, set: { preferences.bestShareNotificationsEnabled = $0 })
                alertControl("Session-best alerts", explanation: "Show session-best events in activity history. Turn this off here or in Fleet activity to keep only all-time record alerts.", id: "preferences.sessionBestNotifications",
                    get: { preferences.sessionBestNotificationsEnabled }, set: { preferences.sessionBestNotificationsEnabled = $0 },
                    canChange: { preferences.bestShareNotificationsEnabled })
                alertControl("Disconnect alerts", explanation: "When a miner loses its connection and when it comes back online. Each outage alerts once.", id: "preferences.disconnectNotifications",
                    get: { preferences.stateChangeNotificationsEnabled }, set: { preferences.stateChangeNotificationsEnabled = $0 })
                alertControl("Metric-change alerts", explanation: "When hashrate, power, or efficiency moves outside its recent range, or a reachable miner stops hashing.", id: "preferences.metricAlertNotifications",
                    get: { preferences.metricAlertNotificationsEnabled }, set: { preferences.metricAlertNotificationsEnabled = $0 })
                alertControl("High-power alerts", explanation: "When power crosses a miner’s wattage limit in either direction. Set the limit in Power alerts.", id: "preferences.powerAlertNotifications",
                    get: { preferences.powerAlertNotificationsEnabled }, set: { preferences.powerAlertNotificationsEnabled = $0 })
            }
            .fleetCard(padding: 14, border: FleetTheme.controlBorder.opacity(0.55), cornerRadius: 18)
        }
        .fleetOverviewID("notifications.alertChoices")

        FleetSettingsSection("What to expect") {
            MonitoringNoteRow(symbol: "bell.badge", title: "On-screen events stay in Hash Fleet",
                message: "This Windows build records activity inside Hash Fleet. It does not send system notifications or show the Apple celebration banner.", tint: FleetTheme.accent)
            MonitoringNoteRow(symbol: "clock", title: "Event-based, not scheduled",
                message: "The first reading establishes a baseline and does not alert. Unchanged readings do not alert again. Checks can miss events between readings, and alerts from several miners may arrive together after a gap.", tint: FleetTheme.accent)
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
#endif
