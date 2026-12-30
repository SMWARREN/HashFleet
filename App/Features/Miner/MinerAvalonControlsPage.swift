import HashFleetCore

private func avalonWorkModeName(_ mode: Int) -> String {
    switch mode {
    case 0: "Low"
    case 1: "Mid"
    default: "High"
    }
}

#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI

/// Displays the Canaan driver's reported work mode without providing a command sender.
struct MinerAvalonControlsPage: View {
    let device: MinerDevice
    let store: FleetStore

    static func isAvailable(device: MinerDevice, store: FleetStore) -> Bool {
        guard device.kind == .espMiner else { return false }
        let info = DesktopMinerSettingsSnapshot(device: device, store: store).info
        let family = (info?.raw["firmwareFamily"]?.stringValue ?? device.firmwareFamily)?.lowercased()
        return (family == "canaan" || family == "canaannano3")
            && MinerDriverCapabilities.forFamily(family, info: info).canSetWorkmode
    }

    static func reportedMode(in info: MinerInfo?) -> String? {
        // Only the canonical field emitted by the Canaan driver. Never infer mode from clock or power.
        guard case .integer(let mode)? = info?.raw["workmode"], (0...2).contains(mode) else { return nil }
        return avalonWorkModeName(Int(mode))
    }

    var body: some View {
        let snapshot = DesktopMinerSettingsSnapshot(device: device, store: store)
        let value = Self.reportedMode(in: snapshot.info) ?? "Not reported"
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Avalon controls")
                    .desktopTextAccessibility(id: "avalon.title", isHeading: true)
                    .fleetFont(.title2, weight: .bold)
                Text(device.name).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
                Text(snapshot.source)
                    .desktopTextAccessibility(id: "avalon.source")
                    .fleetFont(.footnote).fleetOverviewInk(FleetTheme.secondary)
                MinerControlsCard {
                    MinerControlsHeader(title: "Work mode", subtitle: "Reported mode only. Avalon commands are unavailable on Windows.", symbol: "slider.horizontal.3")
                    Text(value).desktopTextAccessibility(id: "avalon.reported.workmode", spokenText: "Work mode, \(value)")
                        .fleetFont(.body, weight: .semibold).fleetOverviewInk(FleetTheme.ink)
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
    }
}
#else
import SwiftUI

/// Canaan Avalon controls over the cgminer 4028 API.
///
/// Every control maps to a command documented in Canaan's Avalon API manual (A10 v0.4) or
/// implemented by MinerWatch's verified Canaan driver:
/// - Work mode: `ascset|0,workmode,set,<0-2>` (Nano 3s), falling back to `workmode,<n>` (A10).
///   The original Nano 3 uses `worklevel,set,<n>`.
/// - Front LED locator: `ascset|0,led,1-1` / `1-0` (A10 only; not in the Nano 3s table).
/// - Hash power off: `ascset|0,hashpower,0` (A10 only; a reboot resumes hashing).
/// Fan and frequency use the shared Cooling and Frequency pages like every other miner.
/// Changes use a fresh pre-read and identity check before sending.
struct MinerAvalonControlsPage: View {
    let device: MinerDevice
    @Bindable var store: FleetStore

    @State private var pending: PendingChange?
    @State private var confirmedChange: PendingChange?
    @State private var isSending = false
    @State private var message: String?
    @State private var failure: String?
    @Environment(\.dynamicTypeSize) private var textSize

    private var info: MinerInfo? { store.snapshot(for: device.id)?.info }
    /// Essentials applies each change immediately. Full mode keeps the confirmation step.
    private var confirmsChanges: Bool { store.preferences.dashboardMode != .essentials }
    private var family: String {
        (device.firmwareFamily ?? info?.raw["firmwareFamily"]?.stringValue ?? "canaan").lowercased()
    }
    private var capabilities: MinerDriverCapabilities { .forFamily(family, info: info) }
    private var isNano3: Bool { family == "canaannano3" }
    private var usesColumns: Bool { FleetLayout.isMac && !textSize.isAccessibilitySize }

    struct PendingChange: Identifiable {
        let id = UUID()
        let title: String
        let detail: String
        let command: String
        var fallbackCommand: String?
        let payload: [String: JSONValue]
        let destructive: Bool
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            pageContent.fixedSize(horizontal: false, vertical: true)
            ScrollView { pageContent }
                .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(FleetTheme.canvas)
        .navigationTitle("Avalon")
        .navigationBarTitleDisplayMode(.inline)
        .tint(FleetTheme.accent)
        .fleetPerformanceScreen("Avalon controls")
        .sheet(item: $pending, onDismiss: sendConfirmedChange) { change in
            MinerAvalonCommandReview(device: device, change: change) {
                confirmedChange = change
            }
        }
    }

    private var pageContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            masthead
            feedback
            controls
                .disabled(isSending || confirmedChange != nil || store.isDemo)
        }
        .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
    }

    // MARK: Cards

    private var masthead: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Avalon controls")
                    .fleetFont(.title2, weight: .bold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("avalon.title")
                Text(device.name)
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                if let model = info?.raw["deviceModel"]?.stringValue,
                   !model.isEmpty, model.caseInsensitiveCompare(device.name) != .orderedSame {
                    Text(model)
                        .fleetFont(.footnote, design: .monospaced)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityIdentifier("avalon.model")
                }
                Text(modeDetail)
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("avalon.modeDetail")
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !textSize.isAccessibilitySize {
                Image(systemName: "slider.horizontal.3")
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

    private var modeDetail: String {
        if store.isDemo { return "Demo controls are read only." }
        return confirmsChanges ? "Review each change before sending it to the miner."
            : "Controls send changes to the miner immediately."
    }

    @ViewBuilder private var feedback: some View {
        if isSending {
            ProgressView("Sending command…")
                .fleetFont(.footnote)
        }
        if let message {
            Label(message, systemImage: "checkmark.circle.fill")
                .fleetFont(.footnote).foregroundStyle(FleetTheme.positive)
                .accessibilityIdentifier("avalon.result")
        }
        if let failure {
            Label(failure, systemImage: "exclamationmark.triangle.fill")
                .fleetFont(.footnote).foregroundStyle(FleetTheme.warning)
                .accessibilityIdentifier("avalon.error")
        }
        if let fault = info?.raw["power_fault"]?.stringValue, !fault.isEmpty {
            Label(fault, systemImage: "bolt.trianglebadge.exclamationmark")
                .fleetFont(.footnote, weight: .semibold).foregroundStyle(FleetTheme.warning)
                .accessibilityIdentifier("avalon.powerFault")
        }
    }

    @ViewBuilder private var controls: some View {
        if capabilities.canSetWorkmode || capabilities.canIdentify {
            FleetMinerDetailGrid(maximumColumns: usesColumns ? 2 : 1, minimumColumnWidth: 285, spacing: 14) {
                if capabilities.canSetWorkmode { workModeCard }
                if capabilities.canIdentify { locatorCard }
            }
        }
        if capabilities.canShutdown {
            stopHashingCard
        }
        if !capabilities.canSetWorkmode && !capabilities.canIdentify && !capabilities.canShutdown {
            MinerControlsCard {
                Label("This model reports no Avalon controls.", systemImage: "cpu")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
            }
        }
    }

    private var workModeCard: some View {
        let current = info?.raw["workmode"]?.intValue.flatMap { (0...2).contains($0) ? $0 : nil }
        return card("Work mode", subtitle: isNano3
                    ? "Low saves power. High maximizes hashrate."
                    : "Choose a performance preset. It takes effect after the miner restarts.",
                    symbol: "speedometer") {
            if textSize.isAccessibilitySize {
                workModePicker(current: current).pickerStyle(.menu)
            } else {
                workModePicker(current: current)
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func workModePicker(current: Int?) -> some View {
        Picker("Work mode", selection: Binding(
            get: { current ?? -1 },
            set: { mode in
                guard mode != current, (0...2).contains(mode) else { return }
                FleetHaptics.light()
                reviewOrSend(PendingChange(
                    title: "Set work mode to \(Self.modeName(mode))?",
                    detail: isNano3
                        ? "Changes the miner’s performance preset."
                        : "Restart the miner to apply the new performance preset.",
                    command: "ascset|0,\(isNano3 ? "worklevel" : "workmode"),set,\(mode)",
                    fallbackCommand: isNano3 ? nil : "ascset|0,workmode,\(mode)",
                    payload: ["workmode": .integer(Int64(mode))],
                    destructive: false
                ))
            }
        )) {
            if current == nil { Text("Not reported").tag(-1) }
            ForEach(0...2, id: \.self) { Text(Self.modeName($0)).tag($0) }
        }
        .accessibilityLabel("Work mode")
        .accessibilityIdentifier("avalon.workmode")
    }

    private var locatorCard: some View {
        card("Locator light", subtitle: "Use the front LED to identify this miner in your fleet.",
             symbol: "lightbulb") {
            let layout = textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 8))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                ledButton(isOn: true)
                ledButton(isOn: false)
            }
        }
    }

    private func ledButton(isOn: Bool) -> some View {
        Button(isOn ? "LED on" : "LED off") {
            FleetHaptics.light()
            let value: Int64 = isOn ? 1 : 0
            reviewOrSend(PendingChange(
                title: isOn ? "Turn the front LED on?" : "Turn the front LED off?",
                detail: isOn ? "The front LED lights up so you can identify this miner." : "The front LED turns off.",
                command: "ascset|0,led,1-\(value)", payload: ["led": .integer(value)], destructive: false
            ))
        }
        .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
        .accessibilityIdentifier(isOn ? "avalon.ledOn" : "avalon.ledOff")
    }

    private var stopHashingCard: some View {
        MinerControlsCard {
            let layout = usesColumns ? AnyLayout(HStackLayout(spacing: 20))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            layout {
                MinerControlsHeader(title: "Hash power",
                                    subtitle: "The controller and fans stay on. Restart the miner to resume hashing.",
                                    symbol: "power")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Stop hashing", role: .destructive) {
                    FleetHaptics.medium()
                    reviewOrSend(PendingChange(
                        title: "Turn hash power off?",
                        detail: "The hash boards stop while the controller and fans stay on. Restart the miner to resume hashing.",
                        command: "ascset|0,hashpower,0",
                        payload: ["hashpower": .integer(0)], destructive: true
                    ))
                }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: !usesColumns))
                .accessibilityIdentifier("avalon.hashpowerOff")
            }
        }
    }

    // MARK: Helpers

    static func modeName(_ mode: Int) -> String {
        avalonWorkModeName(mode)
    }

    private func card<Content: View>(
        _ title: String, subtitle: String, symbol: String, @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        MinerControlsCard(fillsHeight: usesColumns) {
            MinerControlsHeader(title: title, subtitle: subtitle, symbol: symbol)
                .frame(maxHeight: usesColumns ? .infinity : nil, alignment: .topLeading)
            Divider().accessibilityHidden(true)
            content().frame(minHeight: 44)
        }
    }

    private var canWrite: Bool {
        !store.isDemo && MinerWriteAvailability.allows(
            store.snapshot(for: device.id), device: device, currentDevices: store.visibleDevices, isDemo: store.isDemo
        )
    }

    private func reviewOrSend(_ change: PendingChange) {
        guard !isSending, pending == nil, confirmedChange == nil else { return }
        if confirmsChanges {
            pending = change
        } else {
            send(change)
        }
    }

    private func sendConfirmedChange() {
        guard let change = confirmedChange else { return }
        send(change)
        confirmedChange = nil
    }

    private func send(_ change: PendingChange) {
        message = nil
        failure = nil
        guard canWrite, let identity = info.flatMap(MinerInlineActionState.identity(from:)) else {
            failure = "Miner offline or stale. Refresh first. Nothing was sent."
            return
        }
        guard let body = try? JSONEncoder().encode(JSONValue.object(change.payload)) else { return }
        isSending = true
        Task { @MainActor in
            defer { isSending = false }
            let operation = MinerOperationModel(session: store.session)
            await operation.execute(
                device: device, endpoint: .settings, body: body, query: [], isDemo: store.isDemo,
                validatePreflight: { fresh in
                    guard MinerInlineActionState.identity(from: fresh) == identity else {
                        throw MinerToolError.message("The miner identity changed. Nothing was sent.")
                    }
                },
                writeAuthorized: { canWrite }
            )
            if let error = operation.error {
                failure = "Not applied: \(error)"
                FleetHaptics.error()
                return
            }
            _ = await store.refreshAfterWrite(for: device)
            message = "\(change.title.replacingOccurrences(of: "?", with: "")) · sent"
            FleetHaptics.success()
        }
    }
}

private struct MinerAvalonCommandReview: View {
    let device: MinerDevice
    let change: MinerAvalonControlsPage.PendingChange
    let onConfirm: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ViewThatFits(in: .vertical) {
            pageContent.fixedSize(horizontal: false, vertical: true)
            ScrollView { pageContent }
                .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(FleetTheme.ink)
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 530, height: 370, startsCompactOnPhone: true, compactPhoneHeight: 450)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("avalon.review")
    }

    private var pageContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            MinerToolMasthead(title: change.title, deviceName: device.name,
                              symbol: change.destructive ? "power" : "slider.horizontal.3",
                              identifier: "avalon.review.title")
            VStack(alignment: .leading, spacing: 7) {
                Label(device.address, systemImage: "cpu")
                    .fleetFont(.caption, design: .monospaced)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("avalon.review.address")
                Text(change.detail)
                    .fleetFont(.subheadline)
                    .foregroundStyle(change.destructive ? FleetTheme.warning : FleetTheme.ink)
                    .accessibilityIdentifier("avalon.review.detail")
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 14)
            commandCard
            actions
        }
        .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
    }

    private var commandCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("cgminer command", systemImage: "terminal")
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityAddTraits(.isHeader)
            Text(change.command)
                .fleetFont(.subheadline, design: .monospaced)
                .textSelection(.enabled)
                .accessibilityIdentifier("avalon.review.command")
            if let fallback = change.fallbackCommand {
                Text("Fallback if rejected: \(fallback)")
                    .fleetFont(.caption, design: .monospaced)
                    .foregroundStyle(FleetTheme.secondary)
                    .textSelection(.enabled)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 14)
    }

    private var actions: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button("Cancel", role: .cancel) { dismiss() }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("avalon.review.cancel")
            Button(change.destructive ? "Stop hashing" : "Apply change", role: change.destructive ? .destructive : nil) {
                onConfirm()
                dismiss()
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .accessibilityIdentifier("avalon.review.send")
        }
    }
}
#endif
