import Foundation
#if HASHFLEET_DESKTOP_ADAPTER
@_spi(Backends) import SwiftCrossUI
#if os(Windows)
import WinUI
#endif
#else
import SwiftUI
#endif
import HashFleetCore

/// Reviewed XMRig controls. This screen intentionally exposes only pause and resume.
struct XMRigControlView: View {
    let device: MinerDevice
    @Bindable var store: FleetStore

    #if HASHFLEET_DESKTOP_ADAPTER
    private let fixtureTransport: XMRigAPIClient.FixtureTransport?
    @State private var fixtureReview: FixtureReview?
    @State private var fixtureReadback: MinerSnapshot?
    @State private var fixtureStateUnverified = false
    @State private var isMounted = false
    @Environment(\.desktopTextScale) private var textScale

    init(device: MinerDevice, store: FleetStore, fixtureTransport: XMRigAPIClient.FixtureTransport? = nil) {
        self.device = device
        self.store = store
        self.fixtureTransport = fixtureTransport
    }

    private struct FixtureReview {
        let id = UUID()
        let action: Action
        let worker: String
        let wasPaused: Bool
    }
    #else
    @State private var pendingAction: Action?
    @State private var confirmedAction: Action?
    @State private var samplePaused: Bool?
    @State private var now = Date()
    @Environment(\.dynamicTypeSize) private var textSize
    #endif
    @State private var isSending = false
    @State private var resultMessage: String?
    @State private var errorMessage: String?
    @State private var commandTask: Task<Void, Never>?

    #if HASHFLEET_DESKTOP_ADAPTER
    private var now: Date { .now }
    private var snapshot: MinerSnapshot? {
        guard !store.isDemo, store.devices.contains(device), !fixtureStateUnverified else { return nil }
        return fixtureReadback ?? store.snapshot(for: device.id)
    }
    private var isPaused: Bool? { Self.fixturePaused(snapshot?.info) }
    private var usesColumns: Bool { textScale < FleetTypography.expandedTextScale }
    #else
    private var snapshot: MinerSnapshot? { store.snapshot(for: device.id) }
    private var isPaused: Bool? { (store.isXMRigReviewFixture ? samplePaused : nil) ?? snapshot?.info?.miningPaused }
    private var usesColumns: Bool { FleetLayout.isMac && !textSize.isAccessibilitySize }
    #endif
    private var isCurrent: Bool { MinerWriteAvailability.allows(snapshot, now: now) }

    private var statusDisplay: String {
        #if HASHFLEET_DESKTOP_ADAPTER
        if fixtureStateUnverified { return "Not verified" }
        #endif
        guard isCurrent else { return "Unavailable" }
        #if HASHFLEET_DESKTOP_ADAPTER
        if isPaused == nil { return "Not reported" }
        #else
        if store.isXMRigReviewFixture, let samplePaused { return samplePaused ? "Paused" : "Mining" }
        #endif
        return Self.stateLabel(snapshot: snapshot, now: now)
    }

    static func stateLabel(snapshot: MinerSnapshot?, now: Date) -> String {
        guard MinerWriteAvailability.allows(snapshot, now: now) else { return "Offline or stale · last known state" }
        return snapshot?.info?.miningPaused == true ? "Paused" : "Mining"
    }

    private var canSend: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        guard fixtureTransport != nil, !fixtureStateUnverified, device.address == "xmrig-fixture.invalid",
              device.kind == .xmrig, device.keychainCredentialReference == nil else { return false }
        // XMRig remains release-hidden. Only an explicitly injected synthetic host can bypass its UI projection.
        return isMounted && !store.isDemo && store.devices.contains(device)
            && MinerWriteAvailability.allows(store.snapshot(for: device.id))
        #else
        FleetReleaseFeatures.includes(device.kind) && !store.isDemo
            && store.devices.contains { $0.id == device.id && $0.address == device.address && $0.kind == .xmrig }
            && MinerWriteAvailability.allows(snapshot)
        #endif
    }

    private var canReview: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        canSend && isCurrent && isPaused != nil && Self.fixtureWorker(snapshot?.info) != nil
        #else
        canSend || (store.isXMRigReviewFixture && device.kind == .xmrig)
        #endif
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
                    #if HASHFLEET_DESKTOP_ADAPTER
                    if !fixtureStateUnverified && !store.isDemo {
                        Text("Offline or stale. No command can be sent.")
                            .fleetOverviewID("xmrig.control.offline")
                            .fleetFont(.footnote).fleetOverviewInk(FleetTheme.secondary)
                    }
                    #else
                    MinerOfflineSettingsNotice(snapshot: snapshot)
                    #endif
                }
                #if HASHFLEET_DESKTOP_ADAPTER
                if store.isDemo || (isCurrent && !canReview) {
                    Text(store.isDemo ? "Demo controls are read only." : "Controls are unavailable for this connection.")
                        .fleetOverviewID("xmrig.control.readOnly")
                        .fleetFont(.footnote).fleetOverviewInk(FleetTheme.secondary)
                }
                #else
                if isCurrent && !canReview {
                    Label(store.isDemo ? "Demo controls are read only." : "Controls are unavailable for this connection.",
                          systemImage: "lock")
                        .fleetFont(.footnote)
                        .foregroundStyle(FleetTheme.secondary)
                }
                #endif
                commands
                feedback
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
        #if HASHFLEET_DESKTOP_ADAPTER
        .onAppear { isMounted = true }
        .onDisappear {
            isMounted = false
            fixtureReview = nil
            commandTask?.cancel()
        }
        .sheet(isPresented: Binding(get: { fixtureReview != nil }, set: { if !$0 { fixtureReview = nil } })) {
            if let review = fixtureReview {
                XMRigCommandReview(minerName: device.name, action: review.action, canConfirm: matchesReview(review) && !isSending) {
                    guard fixtureReview?.id == review.id else { return }
                    fixtureReview = nil
                    sendFixtureCommand(review)
                }
            }
        }
        #else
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
        #endif
    }

    private var statusPanel: some View {
        let info = snapshot?.info
        let hashrate = info.flatMap { FleetFormat.sensor($0, keys: "hashRate", "hashrate") }
            .map { FleetFormat.hashrateWithUnit(hashesPerSecond: HashrateUnit.hashesPerSecond.value(fromGHs: $0)) }
        #if HASHFLEET_DESKTOP_ADAPTER
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("XMRig controller").fleetOverviewID("xmrig.control.title", heading: true)
                        .fleetFont(.title2, weight: .bold).fleetOverviewInk(FleetTheme.ink)
                    Text(device.name).fleetFont(.subheadline, weight: .semibold)
                    if let version = info?.version, !version.isEmpty {
                        Text("XMRig \(version)").fleetOverviewID("xmrig.control.version")
                            .fleetFont(.footnote, design: .monospaced).fleetOverviewInk(FleetTheme.secondary)
                    }
                }
                Spacer()
                FleetSidebarIconTile(style: .init(symbol: "cpu", tint: .amber), size: 42)
            }
            DesktopOverviewAxis(stacked: !usesColumns, rowSpacing: 10, stackSpacing: 10) {
                statusValues(hashrate: hashrate)
            }
        }
        .fleetCard(padding: 16, border: FleetTheme.separator, cornerRadius: 18)
        #else
        let shape = RoundedRectangle(cornerRadius: 22)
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
                statusValues(hashrate: hashrate)
            }
        }
        .padding(FleetLayout.isMac ? 20 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
        #endif
    }

    @ViewBuilder private func statusValues(hashrate: String?) -> some View {
        statusValue("Mining status", value: statusDisplay,
                    symbol: !isCurrent ? "wifi.slash" : isPaused == true ? "pause.circle.fill" : "bolt.circle.fill",
                    tint: !isCurrent || isPaused != false ? FleetTheme.warning : FleetTheme.positive, id: "status")
        statusValue(!isCurrent && hashrate != nil ? "Last reported hashrate" : "Hashrate",
                    value: hashrate ?? "Not reported", symbol: "speedometer", tint: FleetTheme.accent, id: "hashrate")
    }

    private func statusValue(_ label: String, value: String, symbol: String, tint: Color, id: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            #if HASHFLEET_DESKTOP_ADAPTER
            Text(label).fleetFont(.caption, weight: .semibold).fleetOverviewInk(tint)
            #else
            Label(label, systemImage: symbol)
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(tint)
            #endif
            Text(value)
                .fleetOverviewID("xmrig.control.\(id)")
                .fleetFont(.headline, weight: .semibold, design: .monospaced)
                .fleetOverviewInk(FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 11, border: FleetTheme.separator, cornerRadius: 12)
        #else
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(11)
        .background(FleetTheme.surface.opacity(0.76), in: RoundedRectangle(cornerRadius: 12))
        #endif
    }

    private var commands: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Mining commands")
                .fleetOverviewID("xmrig.control.commands", heading: true)
                .fleetFont(.headline)
                .fleetOverviewInk(FleetTheme.ink)
            Text("Review the command before sending it to this miner.")
                .fleetFont(.footnote)
                .fleetOverviewInk(FleetTheme.secondary)
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopOverviewAxis(stacked: !usesColumns, rowSpacing: 12, stackSpacing: 12, rowAlignment: .top) {
                actionCard(.pause, applies: isPaused == false)
                actionCard(.resume, applies: isPaused == true)
            }
            #else
            FleetMinerDetailGrid(maximumColumns: usesColumns ? 2 : 1, minimumColumnWidth: 250, spacing: 12) {
                actionCard(.pause, applies: isPaused != true)
                actionCard(.resume, applies: isPaused != false)
            }
            #endif
        }
    }

    private func actionCard(_ action: Action, applies: Bool) -> some View {
        let enabled = applies && !isSending && canReview && isCurrent
        #if HASHFLEET_DESKTOP_ADAPTER
        return VStack(alignment: .leading, spacing: 6) {
            Text(action.summary).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(action.title) { stageFixtureReview(action) }
                .desktopSidebarControl(action.title, id: "xmrig.control.\(action.rawValue)", help: action.summary)
                .disabled(!enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 12)
        #else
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
        #endif
    }

    @ViewBuilder private var feedback: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        if isSending {
            Text("Sending fixture command…").fleetOverviewID("xmrig.control.sending").fleetFont(.footnote)
        }
        if let resultMessage {
            Text(resultMessage).fleetOverviewID("xmrig.control.result")
                .fleetFont(.footnote).fleetOverviewInk(FleetTheme.positive)
        }
        if let errorMessage {
            Text(errorMessage).fleetOverviewID("xmrig.control.error")
                .fleetFont(.footnote).fleetOverviewInk(FleetTheme.warning)
        }
        #else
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
        #endif
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    private static func fixtureWorker(_ info: MinerInfo?) -> String? {
        guard let worker = info?.raw["hostname"]?.stringValue, !worker.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        return worker
    }

    private static func fixturePaused(_ info: MinerInfo?) -> Bool? {
        guard case .bool(let paused) = info?.raw["miningPaused"] else { return nil }
        return paused
    }

    private func stageFixtureReview(_ action: Action) {
        guard canReview, !isSending, fixtureReview == nil,
              let paused = isPaused, paused != (action == .pause), let worker = Self.fixtureWorker(snapshot?.info)
        else { return }
        fixtureReview = FixtureReview(action: action, worker: worker, wasPaused: paused)
    }

    private func matchesReview(_ review: FixtureReview) -> Bool {
        canReview && isPaused == review.wasPaused && Self.fixtureWorker(snapshot?.info) == review.worker
            && Self.fixtureWorker(store.snapshot(for: device.id)?.info) == review.worker
    }

    private func sendFixtureCommand(_ review: FixtureReview) {
        guard matchesReview(review), !isSending, let fixtureTransport else { return }
        isSending = true
        resultMessage = nil
        errorMessage = nil
        let client = XMRigAPIClient(fixtureDevice: device, fixtureTransport: fixtureTransport)
        commandTask = Task {
            defer { isSending = false }
            var attempted = false
            do {
                let fresh = try await client.summary()
                guard !Task.isCancelled else { return }
                guard matchesReview(review), Self.fixtureWorker(fresh) == review.worker,
                      Self.fixturePaused(fresh) == review.wasPaused else {
                    errorMessage = "The fixture's identity or mining state changed. Nothing was sent."
                    return
                }
                try Task.checkCancellation()
                attempted = true
                try await Self.execute(review.action, using: client)
                try Task.checkCancellation()
                let readback = try await client.summary()
                guard !Task.isCancelled, matchesReview(review) else {
                    fixtureStateUnverified = true
                    return
                }
                guard Self.fixtureWorker(readback) == review.worker,
                      Self.fixturePaused(readback) == (review.action == .pause) else {
                    fixtureStateUnverified = true
                    errorMessage = "Fixture command accepted, but the new state was not verified. No retry was sent."
                    return
                }
                fixtureReadback = MinerSnapshot(info: readback, updatedAt: .now)
                resultMessage = "Fixture \(review.action.rawValue) verified by a fresh read."
            } catch {
                if attempted { fixtureStateUnverified = true }
                if !Task.isCancelled {
                    errorMessage = attempted ? "Fixture command or readback failed. No retry was sent."
                        : "The fixture could not be refreshed. Nothing was sent."
                }
            }
        }
    }
    #else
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
                try await Self.execute(action, using: client)
                let refreshed = await store.refreshAfterWrite(for: device)
                guard !Task.isCancelled else { return }
                resultMessage = "XMRig accepted the \(action.rawValue) command."
                    + (refreshed ? "" : " Fresh state is unavailable. Refresh before another command.")
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
    #endif

    private static func execute(_ action: Action, using client: XMRigAPIClient) async throws {
        switch action {
        case .pause: try await client.pause()
        case .resume: try await client.resume()
        }
    }
}

private struct XMRigCommandReview: View {
    let minerName: String
    let action: XMRigControlView.Action
    let canConfirm: Bool
    let onConfirm: () -> Void
    @Environment(\.dismiss) private var dismiss
    #if HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.desktopTextScale) private var textScale
    #if os(Windows)
    @Environment(\.window) private var window
    #endif
    #else
    @Environment(\.dynamicTypeSize) private var textSize
    #endif

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        let size = desktopSize
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("\(action.title)?").fleetOverviewID("xmrig.review.title", heading: true)
                        .fleetFont(.title2, weight: .semibold)
                    Text(minerName).fleetOverviewID("xmrig.review.miner").fleetFont(.subheadline)
                    effect
                }
                .padding(16)
            }
            actions.padding(.horizontal, 16).padding(.vertical, 12).layoutPriority(1)
        }
        .frame(width: size.width, height: size.height)
        .fleetOverviewInk(FleetTheme.ink)
        .background(FleetTheme.canvas)
        #else
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "\(action.title)?", deviceName: minerName,
                                  symbol: action.symbol, identifier: "xmrig.review.title")
                effect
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
        #endif
    }

    private var effect: some View {
        Text(action.explanation)
            #if HASHFLEET_DESKTOP_ADAPTER
            .fleetOverviewID("xmrig.review.effect")
            #endif
            .fleetFont(.subheadline)
            .fleetOverviewInk(FleetTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 14)
            #if !HASHFLEET_DESKTOP_ADAPTER
            .accessibilityIdentifier("xmrig.review.effect")
            #endif
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    private var desktopSize: (width: Double, height: Double) {
        #if os(Windows)
        if let window = window as? WinUI.Window, let root = window.content?.xamlRoot,
           root.size.width > 0, root.size.height > 0 {
            return DesktopScrollableSheet<EmptyView>.fittingDimensions(
                height: 310, textScale: textScale, availableWidth: Double(root.size.width),
                availableHeight: Double(root.size.height)
            )
        }
        #endif
        return (510, 310)
    }
    #endif

    private var actions: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopOverviewAxis(stacked: textScale >= FleetTypography.expandedTextScale) {
            Button("Cancel") { dismiss() }
                .desktopSidebarControl("Cancel", id: "xmrig.review.cancel")
            Button(action.title) { onConfirm() }
                .desktopSidebarControl(action.title, id: "xmrig.review.confirm")
                .disabled(!canConfirm)
        }
        #else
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
        #endif
    }
}
