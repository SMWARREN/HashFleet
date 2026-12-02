import SwiftUI
import HashFleetCore

/// Reviewed XMRig controls. This screen intentionally exposes only pause and resume.
struct XMRigControlView: View {
    let device: MinerDevice
    @Bindable var store: FleetStore

    @State private var pendingAction: Action?
    @State private var confirmedAction: Action?
    @State private var samplePaused: Bool?
    @State private var isSending = false
    @State private var resultMessage: String?
    @State private var errorMessage: String?
    @State private var now = Date()
    @State private var commandTask: Task<Void, Never>?
    @Environment(\.dynamicTypeSize) private var textSize

    private var snapshot: MinerSnapshot? { store.snapshot(for: device.id) }
    private var isPaused: Bool? { (store.isXMRigReviewFixture ? samplePaused : nil) ?? snapshot?.info?.miningPaused }
    private var isCurrent: Bool { MinerWriteAvailability.allows(snapshot, now: now) }
    private var usesColumns: Bool { FleetLayout.isMac && !textSize.isAccessibilitySize }

    private var statusDisplay: String {
        guard isCurrent else { return "Unavailable" }
        if store.isXMRigReviewFixture, let samplePaused { return samplePaused ? "Paused" : "Mining" }
        return Self.stateLabel(snapshot: snapshot, now: now)
    }

    static func stateLabel(snapshot: MinerSnapshot?, now: Date) -> String {
        guard MinerWriteAvailability.allows(snapshot, now: now) else { return "Offline or stale · last known state" }
        return snapshot?.info?.miningPaused == true ? "Paused" : "Mining"
    }

    private var canSend: Bool {
        FleetReleaseFeatures.includes(device.kind) && !store.isDemo
            && store.devices.contains { $0.id == device.id && $0.address == device.address && $0.kind == .xmrig }
            && MinerWriteAvailability.allows(snapshot)
    }

    private var canReview: Bool {
        canSend || (store.isXMRigReviewFixture && device.kind == .xmrig)
    }

    enum Action: String, Identifiable {
        case pause
        case resume

        var id: String { rawValue }
        var title: String { self == .pause ? "Pause mining" : "Resume mining" }
        var symbol: String { self == .pause ? "pause.fill" : "play.fill" }
        var summary: String {
            self == .pause ? "Pause hashing and keep XMRig running."
                : "Continue hashing with the current configuration."
        }
        var explanation: String {
            self == .pause
                ? "XMRig will stop hashing but the process stays running and can be resumed."
                : "XMRig will resume hashing with its existing local configuration."
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                statusPanel
                if !isCurrent {
                    MinerOfflineSettingsNotice(snapshot: snapshot)
                }
                if isCurrent && !canReview {
                    Label(store.isDemo ? "Demo controls are read only." : "Controls are unavailable for this connection.",
                          systemImage: "lock")
                        .fleetFont(.footnote)
                        .foregroundStyle(FleetTheme.secondary)
                }
                commands
                feedback
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
        .navigationTitle("XMRig Control")
        .navigationBarTitleDisplayMode(.inline)
        .tint(FleetTheme.accent)
        .fleetPerformanceScreen("XMRig Control")
        .task {
            while !Task.isCancelled {
                now = Date()
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
            }
        }
        .onDisappear { commandTask?.cancel() }
        .sheet(item: $pendingAction, onDismiss: sendConfirmedAction) { action in
            XMRigCommandReview(minerName: device.name, action: action, canConfirm: canReview && !isSending) {
                confirmedAction = action
            }
        }
    }

    private var statusPanel: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        let info = snapshot?.info
        let hashrate = info.flatMap { FleetFormat.sensor($0, keys: "hashRate", "hashrate") }
            .map { FleetFormat.hashrateWithUnit(hashesPerSecond: HashrateUnit.hashesPerSecond.value(fromGHs: $0)) }
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("XMRig controller")
                        .fleetFont(.title2, weight: .bold)
                        .foregroundStyle(FleetTheme.ink)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("xmrig.control.title")
                    Text(device.name)
                        .fleetFont(.subheadline, weight: .semibold)
                        .foregroundStyle(FleetTheme.ink)
                    if let version = info?.version, !version.isEmpty {
                        Text("XMRig \(version)")
                            .fleetFont(.footnote, design: .monospaced)
                            .foregroundStyle(FleetTheme.secondary)
                            .accessibilityIdentifier("xmrig.control.version")
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !textSize.isAccessibilitySize {
                    Image(systemName: "cpu")
                        .fleetFont(.title2, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                        .frame(width: 52, height: 52)
                        .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                        .accessibilityHidden(true)
                }
            }
            FleetMinerDetailGrid(maximumColumns: textSize.isAccessibilitySize ? 1 : 2,
                                 minimumColumnWidth: 128, spacing: 10) {
                statusValue("Mining status",
                            value: statusDisplay,
                            symbol: !isCurrent ? "wifi.slash" : isPaused == true ? "pause.circle.fill" : "bolt.circle.fill",
                            tint: !isCurrent || isPaused == true ? FleetTheme.warning : FleetTheme.positive,
                            id: "status")
                statusValue(!isCurrent && hashrate != nil ? "Last reported hashrate" : "Hashrate",
                            value: hashrate ?? "Not reported",
                            symbol: "speedometer", tint: FleetTheme.accent, id: "hashrate")
            }
        }
        .padding(FleetLayout.isMac ? 20 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private func statusValue(_ label: String, value: String, symbol: String, tint: Color, id: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(label, systemImage: symbol)
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(tint)
            Text(value)
                .fleetFont(.headline, weight: .semibold, design: .monospaced)
                .foregroundStyle(FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("xmrig.control.\(id)")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(11)
        .background(FleetTheme.surface.opacity(0.76), in: RoundedRectangle(cornerRadius: 12))
    }

    private var commands: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Mining commands")
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Review the command before sending it to this miner.")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
            FleetMinerDetailGrid(maximumColumns: usesColumns ? 2 : 1, minimumColumnWidth: 250, spacing: 12) {
                actionCard(.pause, applies: isPaused != true)
                actionCard(.resume, applies: isPaused != false)
            }
        }
    }

    private func actionCard(_ action: Action, applies: Bool) -> some View {
        let enabled = applies && !isSending && canReview && isCurrent
        return MinerControlsCard(fillsHeight: usesColumns) {
            Text(action.summary)
                .fleetFont(.subheadline)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, maxHeight: usesColumns ? .infinity : nil, alignment: .topLeading)
            Button {
                pendingAction = action
            } label: {
                Label(action.title, systemImage: action.symbol)
            }
            .buttonStyle(FleetPrimaryButtonStyle(tone: enabled ? .accent : .secondary, size: .compact, fullWidth: true))
            .disabled(!enabled)
            .accessibilityIdentifier("xmrig.control.\(action.rawValue)")
        }
    }

    @ViewBuilder private var feedback: some View {
        if isSending {
            ProgressView("Sending command…")
                .fleetFont(.footnote)
                .accessibilityIdentifier("xmrig.control.sending")
        }
        if let resultMessage {
            Label(resultMessage, systemImage: "checkmark.circle.fill")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.positive)
                .accessibilityIdentifier("xmrig.control.result")
        }
        if let errorMessage {
            Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.warning)
                .accessibilityIdentifier("xmrig.control.error")
        }
    }

    private func sendConfirmedAction() {
        guard let action = confirmedAction else { return }
        confirmedAction = nil
        if store.isXMRigReviewFixture {
            samplePaused = action == .pause
        } else {
            send(action)
        }
    }

    private func send(_ action: Action) {
        guard canSend, !isSending else {
            errorMessage = "Controls are read only. Reconnect and refresh the saved miner first."
            return
        }
        isSending = true
        resultMessage = nil
        errorMessage = nil
        commandTask = Task {
            defer { isSending = false }
            do {
                // Re-read after confirmation. Cached UI state never authorizes a command.
                guard await store.refreshAfterWrite(for: device), canSend, !Task.isCancelled else {
                    errorMessage = "No current connection confirmed. Nothing was sent."
                    return
                }
                let token = MinerCredentialStore.token(for: device.keychainCredentialReference)
                let client = XMRigAPIClient(device: device, bearerToken: token, session: store.session)
                try Task.checkCancellation()
                switch action {
                case .pause: try await client.pause()
                case .resume: try await client.resume()
                }
                let refreshed = await store.refreshAfterWrite(for: device)
                guard !Task.isCancelled else { return }
                resultMessage = "XMRig accepted the \(action.rawValue) command."
                    + (refreshed ? "" : " Fresh state is unavailable. Refresh before another command.")
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct XMRigCommandReview: View {
    let minerName: String
    let action: XMRigControlView.Action
    let canConfirm: Bool
    let onConfirm: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "\(action.title)?", deviceName: minerName,
                                  symbol: action.symbol, identifier: "xmrig.review.title")
                Text(action.explanation)
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 14)
                    .accessibilityIdentifier("xmrig.review.effect")
                actions
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 510, height: 310, startsCompactOnPhone: true, compactPhoneHeight: 320)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityIdentifier("xmrig.review.sheet")
    }

    private var actions: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button("Cancel", role: .cancel) { dismiss() }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("xmrig.review.cancel")
            Button(action.title) {
                onConfirm()
                dismiss()
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .disabled(!canConfirm)
            .accessibilityIdentifier("xmrig.review.confirm")
        }
    }
}
