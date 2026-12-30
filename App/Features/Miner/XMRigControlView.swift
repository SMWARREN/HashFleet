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
    let fixtureTransport: XMRigAPIClient.FixtureTransport?
    @State var fixtureReview: FixtureReview?
    @State var fixtureReadback: MinerSnapshot?
    @State var fixtureStateUnverified = false
    @State private var isMounted = false
    @Environment(\.desktopTextScale) private var textScale

    init(device: MinerDevice, store: FleetStore, fixtureTransport: XMRigAPIClient.FixtureTransport? = nil) {
        self.device = device
        self.store = store
        self.fixtureTransport = fixtureTransport
    }

    struct FixtureReview {
        let id = UUID()
        let action: Action
        let worker: String
        let wasPaused: Bool
    }
    #else
    @State var pendingAction: Action?
    @State var confirmedAction: Action?
    @State var samplePaused: Bool?
    @State var now = Date()
    @Environment(\.dynamicTypeSize) private var textSize
    #endif
    @State var isSending = false
    @State var resultMessage: String?
    @State var errorMessage: String?
    @State var commandTask: Task<Void, Never>?

    #if HASHFLEET_DESKTOP_ADAPTER
    var now: Date { .now }
    var snapshot: MinerSnapshot? {
        guard !store.isDemo, store.devices.contains(device), !fixtureStateUnverified else { return nil }
        return fixtureReadback ?? store.snapshot(for: device.id)
    }
    var isPaused: Bool? { Self.fixturePaused(snapshot?.info) }
    var usesColumns: Bool { textScale < FleetTypography.expandedTextScale }
    #else
    var snapshot: MinerSnapshot? { store.snapshot(for: device.id) }
    var isPaused: Bool? { (store.isXMRigReviewFixture ? samplePaused : nil) ?? snapshot?.info?.miningPaused }
    var usesColumns: Bool { FleetLayout.isMac && !textSize.isAccessibilitySize }
    #endif
    var isCurrent: Bool { MinerWriteAvailability.allows(snapshot, now: now) }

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

    var canSend: Bool {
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

    var canReview: Bool {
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
