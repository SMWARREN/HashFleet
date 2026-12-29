#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

/// The compact Essentials route lets people choose a connection by purpose, not by firmware ID.
struct MinerEssentialsPoolsView: View {
    let device: MinerDevice
    let store: FleetStore

    #if HASHFLEET_DESKTOP_ADAPTER

    var body: some View {
        // Unlike the cached telemetry keyed only by UUID, this report verifies the exact endpoint.
        let report = store.isDemo ? nil : store.capabilities.report(for: device)
        let checked = report.flatMap { $0.infoStatus == .supported && $0.info != nil ? $0 : nil }
        let info = store.isDemo ? store.snapshot(for: device.id)?.info : checked?.info
        let resolved = info.map { ConfiguredMiningPool.resolve(info: $0) } ?? []
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerPoolsMasthead(minerName: device.name, isDemo: store.isDemo, showsReviewNote: false)
                MinerPoolsFallbackNotice(info: info)
                if !store.isDemo {
                    Text(checked.map { "Last checked: \($0.checkedAt.formatted(date: .abbreviated, time: .standard))" }
                         ?? "No reading from this endpoint. Use Check compatibility from the miner page when available.")
                        .fleetFont(.subheadline)
                        .fleetOverviewInk(FleetTheme.secondary)
                        .fleetOverviewID("settings.pools.source")
                    Text("Pool editing is not available on Windows yet.")
                        .fleetFont(.caption)
                        .fleetOverviewInk(FleetTheme.secondary)
                        .fleetOverviewID("settings.pools.readOnly")
                }
                Text("Connections")
                    .fleetFont(.headline)
                    .fleetOverviewInk(FleetTheme.ink)
                    .fleetOverviewID("settings.pools.essentials", heading: true)
                DesktopAdaptiveGrid(MinerPoolRole.allCases, minimumWidth: 300, columnSpacing: 12, rowSpacing: 12,
                                    maximumColumns: 2) { role in
                    poolRow(role, info: info, resolved: resolved)
                }
                .fleetTourTarget("guide.ordinaryPools")
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
        .fleetOverviewInk(FleetTheme.ink)
    }

    private func poolRow(_ role: MinerPoolRole, info: MinerInfo?,
                         resolved: [ConfiguredMiningPool]) -> some View {
        let reading = MinerPoolRoleReading(role: role, info: info, resolved: resolved)
        let card = MinerPoolRoleCard(
            reading: reading,
            showsChevron: false,
            showsActivity: store.isDemo
        )
        return DesktopMinerCardAccessibility(content: card, hint: "")
            .desktopMinerCardIdentifier("settings.pools.\(role.rawValue)")
    }

    #else
    @State private var editorRoute: EditorRoute?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var snapshot: MinerSnapshot? { store.snapshot(for: device.id) }
    private var canWrite: Bool {
        MinerWriteAvailability.allows(snapshot, device: device, currentDevices: store.visibleDevices, isDemo: store.isDemo)
    }

    private struct EditorRoute: Hashable {
        let id = UUID()
        let baseline: MinerEssentialsPoolBaseline
        let identity: MinerInlineActionState.Identity

        static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    var body: some View {
        let snapshot = snapshot
        let info = snapshot?.info
        let resolved = info.map { ConfiguredMiningPool.resolve(info: $0) } ?? []
        let canWrite = canWrite
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerPoolsMasthead(minerName: device.name, isDemo: store.isDemo, showsReviewNote: canWrite)
                MinerPoolsFallbackNotice(info: info)
                if !store.isDemo && !canWrite {
                    MinerOfflineSettingsNotice(snapshot: snapshot)
                }
                Text("Connections")
                    .fleetFont(.headline)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("settings.pools.essentials")
                FleetMinerDetailGrid(
                    maximumColumns: FleetLayout.isMac && !dynamicTypeSize.isAccessibilitySize ? 2 : 1,
                    minimumColumnWidth: 300
                ) {
                    poolRow(.primary, info: info, resolved: resolved, canWrite: canWrite)
                    poolRow(.fallback, info: info, resolved: resolved, canWrite: canWrite)
                }
                .fleetTourTarget("guide.ordinaryPools")
                Text("Full View includes presets and slot assignments.")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .navigationTitle("Pools")
        .navigationBarTitleDisplayMode(.inline)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .navigationDestination(item: $editorRoute) { route in
            MinerEssentialsPoolEditor(device: device, store: store, initial: route.baseline, identity: route.identity)
        }
    }

    @ViewBuilder
    private func poolRow(_ role: MinerPoolRole, info: MinerInfo?,
                         resolved: [ConfiguredMiningPool], canWrite: Bool) -> some View {
        let reading = MinerPoolRoleReading(role: role, info: info, resolved: resolved)
        let id = "settings.pools.\(role.rawValue)"
        if canWrite, let info, let identity = MinerInlineActionState.identity(from: info),
           let baseline = MinerEssentialsPoolBaseline(role: role, raw: info.raw) {
            Button {
                editorRoute = .init(baseline: baseline, identity: identity)
            } label: {
                MinerPoolRoleCard(reading: reading, showsChevron: true)
            }
            .buttonStyle(.plain)
            .fleetPointerHover()
            .accessibilityIdentifier(id)
        } else {
            MinerPoolRoleCard(
                reading: reading,
                showsChevron: false,
                note: !store.isDemo && canWrite ? "Not editable in Essentials" : nil,
                showsActivity: store.isDemo
            )
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(id)
        }
    }
    #endif
}

#if !HASHFLEET_DESKTOP_ADAPTER
struct MinerEssentialsPoolEditor: View {
    private enum Field: String, Hashable { case server, port, worker, password }

    let device: MinerDevice
    let store: FleetStore
    let identity: MinerInlineActionState.Identity
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var baseline: MinerEssentialsPoolBaseline
    @State private var draft: MinerPoolConnection
    @State private var password = ""
    @State private var review: MinerEssentialsPoolChange?
    @State private var failure: String?
    @State private var receipt: String?
    @State private var isSaving = false
    @State private var requiresReopen = false
    @FocusState private var focused: Field?

    init(device: MinerDevice, store: FleetStore, initial: MinerEssentialsPoolBaseline,
         identity: MinerInlineActionState.Identity) {
        self.device = device
        self.store = store
        self.identity = identity
        _baseline = State(initialValue: initial)
        _draft = State(initialValue: initial.connection)
    }

    private var currentInfo: MinerInfo? {
        let snapshot = store.snapshot(for: device.id)
        guard MinerWriteAvailability.allows(snapshot, device: device, currentDevices: store.visibleDevices, isDemo: store.isDemo),
              let info = snapshot?.info, MinerInlineActionState.identity(from: info) == identity else { return nil }
        return info
    }

    private var usesColumns: Bool { FleetLayout.isMac && !textSize.isAccessibilitySize }
    private var needsPassword: Bool { baseline.needsPassword(for: draft.server) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FleetLayout.sectionSpacing) {
                masthead
                FleetMinerDetailGrid(maximumColumns: usesColumns ? 2 : 1, minimumColumnWidth: 285, spacing: 14) {
                    endpointCard
                    signInCard
                }
                .disabled(isSaving)
                if FleetLayout.isMac {
                    Divider().accessibilityHidden(true)
                    actions
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
        .fleetRevealEditingField(focused)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !FleetLayout.isMac && focused == nil {
                actions
                    .fleetReadableWidth()
                    .padding(.horizontal, FleetLayout.pagePadding)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                    .background(FleetTheme.canvas)
                    .overlay(alignment: .top) { Divider() }
            }
        }
        .background(FleetTheme.canvas)
        .foregroundStyle(FleetTheme.ink)
        .navigationTitle(baseline.role.title)
        .navigationBarTitleDisplayMode(.inline)
        .tint(FleetTheme.accent)
        .fleetPerformanceScreen(baseline.role.title)
        .fleetEditingDone(focused != nil, identifier: "settings.pool.keyboardDone") { focused = nil }
        .sheet(item: $review) { change in
            MinerPoolChangeReview(
                device: device, change: change, canSave: currentInfo != nil && !requiresReopen,
                isSaving: isSaving, failure: failure, onCancel: { review = nil }, onSave: { save(change) }
            )
        }
    }

    private var masthead: some View {
        let isPrimary = baseline.role == .primary
        let tint = isPrimary ? FleetTheme.accent : FleetTheme.chartThird
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text(device.name)
                    .fleetFont(.title2, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("settings.pool.miner")
                Text(isPrimary ? "The miner connects to this pool first."
                     : "Used if the primary pool is unavailable.")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !textSize.isAccessibilitySize {
                Image(systemName: isPrimary ? "network" : "arrow.triangle.branch")
                    .fleetFont(.title2, weight: .semibold)
                    .foregroundStyle(tint)
                    .frame(width: 52, height: 52)
                    .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
            }
        }
        .padding(FleetLayout.isMac ? 20 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private var endpointCard: some View {
        MinerControlsCard(fillsHeight: usesColumns) {
            cardHeading("Pool address", symbol: "network")
            field(.server, title: "Server") {
                TextField("pool.example.com", text: $draft.server)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    #endif
                    .submitLabel(.next)
                    .onSubmit { focused = .port }
            }
            field(.port, title: "Port") {
                TextField("Enter port", text: $draft.port)
                    #if os(iOS)
                    .keyboardType(.numberPad)
                    #endif
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var signInCard: some View {
        MinerControlsCard(fillsHeight: usesColumns) {
            cardHeading("Pool credentials", symbol: "key")
            field(.worker, title: "Worker or wallet") {
                TextField("As provided by your pool", text: $draft.worker)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .submitLabel(.next)
                    .onSubmit { focused = .password }
            }
            field(.password, title: "Pool password") {
                SecureField("Pool password", text: $password,
                            prompt: Text(needsPassword ? "Enter new password" : "Leave blank to keep it")
                                .foregroundStyle(FleetTheme.secondary))
                    .submitLabel(.done)
                    .onSubmit { focused = nil }
            }
            if needsPassword {
                Label("Use the new pool’s password or the placeholder it provides.", systemImage: "lock")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func cardHeading(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .fleetFont(.headline)
            .accessibilityAddTraits(.isHeader)
            .padding(.bottom, 4)
    }

    private func field<Input: View>(_ field: Field, title: String, @ViewBuilder input: () -> Input) -> some View {
        let border = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .fleetFont(.subheadline, weight: .semibold)
                .accessibilityHidden(true)
            input()
                .textFieldStyle(.plain)
                .fleetFont(.body)
                .focused($focused, equals: field)
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(FleetTheme.canvas, in: border)
                .overlay {
                    border.strokeBorder(focused == field ? FleetTheme.accent : FleetTheme.controlBorder)
                        .allowsHitTesting(false)
                }
                .accessibilityLabel(title)
                .accessibilityIdentifier("settings.pool.\(field.rawValue)")
        }
        .id(field)
    }

    private var actions: some View {
        let layout = usesColumns
            ? AnyLayout(HStackLayout(alignment: .center, spacing: 16))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        return layout {
            actionStatus
                .fleetFont(.footnote)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: buildReview) {
                FleetPendingButtonLabel(title: "Review changes", pendingTitle: "Saving…", isPending: isSaving)
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: usesColumns ? .compact : .comfortable, fullWidth: !usesColumns))
            .disabled(currentInfo == nil || isSaving || requiresReopen || (draft == baseline.connection && password.isEmpty))
            .accessibilityIdentifier("settings.pool.review")
        }
    }

    @ViewBuilder private var actionStatus: some View {
        if let failure {
            Label(failure, systemImage: "exclamationmark.circle")
                .foregroundStyle(FleetTheme.warning)
                .accessibilityIdentifier("settings.pool.error")
        } else if let receipt {
            Label(receipt, systemImage: "checkmark.circle.fill")
                .foregroundStyle(FleetTheme.positive)
                .accessibilityIdentifier("settings.pool.saved")
        } else if currentInfo == nil && !isSaving {
            Text("Reconnect and refresh the miner to edit this connection.")
                .foregroundStyle(FleetTheme.secondary)
        } else {
            Text("The miner may reconnect after you confirm a pool change.")
                .foregroundStyle(FleetTheme.secondary)
        }
    }

    func buildReview() {
        focused = nil
        failure = nil
        receipt = nil
        do {
            guard let change = try baseline.plan(for: draft, password: password) else {
                failure = "Nothing to save."
                return
            }
            review = change
        } catch {
            failure = error.localizedDescription
        }
    }

    func save(_ change: MinerEssentialsPoolChange) {
        guard !isSaving, !requiresReopen else { return }
        guard currentInfo != nil else {
            failure = "The miner connection changed. Nothing was sent. Reopen Pools to try again."
            requiresReopen = true
            return
        }
        guard let body = try? JSONEncoder().encode(change.payload) else {
            failure = "The pool request couldn’t be prepared. Nothing was sent."
            return
        }
        isSaving = true
        Task { @MainActor in
            defer { isSaving = false }
            let operation = MinerOperationModel(session: store.session)
            let role = change.baseline.role
            var changedDuringReview = false
            await operation.execute(device: device, endpoint: .settings, body: body, query: [], isDemo: store.isDemo,
                validatePreflight: { info in
                    guard MinerInlineActionState.identity(from: info) == identity,
                          MinerEssentialsPoolBaseline(role: role, raw: info.raw) == change.baseline else {
                        changedDuringReview = true
                        throw MinerToolError.message("Pool settings changed during review. Nothing was sent.")
                    }
                }, writeAuthorized: { currentInfo != nil })
            if changedDuringReview {
                failure = "The miner or connection changed. Nothing was sent. Reopen Pools to see the current settings."
                requiresReopen = true
                return
            }
            if operation.error != nil {
                failure = "The save couldn’t be confirmed. Check the miner connection and reopen Pools before retrying."
                requiresReopen = true
                return
            }
            guard await store.refreshAfterWrite(for: device), let info = currentInfo,
                  change.baseline.matches(change, raw: info.raw),
                  let current = MinerEssentialsPoolBaseline(role: role, raw: info.raw) else {
                failure = "The miner accepted the request, but the new connection couldn’t be verified. Reopen Pools before retrying."
                requiresReopen = true
                return
            }
            baseline = current
            draft = current.connection
            password = ""
            if change.changesPassword {
                receipt = change.changesConnection
                    ? "Connection settings verified. The miner hides passwords on readback."
                    : "Password request accepted. The miner hides passwords on readback."
            } else {
                receipt = "\(role.title) saved and verified."
            }
            review = nil
        }
    }
}

struct MinerPoolChangeReview: View {
    let device: MinerDevice
    let change: MinerEssentialsPoolChange
    let canSave: Bool
    let isSaving: Bool
    let failure: String?
    let onCancel: () -> Void
    let onSave: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    private var usesColumns: Bool { FleetLayout.isMac && !textSize.isAccessibilitySize }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    targetCard
                    FleetMinerDetailGrid(maximumColumns: usesColumns ? 2 : 1, minimumColumnWidth: 250, spacing: 12) {
                        connectionCard(change.baseline.connection, requested: false)
                        connectionCard(change.requested, requested: true)
                    }
                    consequences
                }
                .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { actions }
            .background(FleetTheme.canvas)
            .foregroundStyle(FleetTheme.ink)
            .tint(FleetTheme.accent)
            .navigationTitle("Review pool changes")
            .navigationBarTitleDisplayMode(.inline)
            #if os(iOS)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { cancelButton }
            }
            #endif
            .fleetPerformanceScreen("Review pool changes")
        }
        .fleetMinerDialog(width: 700, height: 610)
        .interactiveDismissDisabled(isSaving)
    }

    private var targetCard: some View {
        let role = change.baseline.role
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let tint = role == .primary ? FleetTheme.accent : FleetTheme.chartThird
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(role.title)
                    .fleetFont(.title2, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("settings.pool.reviewRole")
                Text(device.name)
                    .fleetFont(.subheadline, weight: .semibold)
                    .accessibilityIdentifier("settings.pool.reviewTarget")
                Text(device.address)
                    .fleetFont(.caption, design: .monospaced)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !textSize.isAccessibilitySize {
                Image(systemName: role == .primary ? "network" : "arrow.triangle.branch")
                    .fleetFont(.title2, weight: .semibold)
                    .foregroundStyle(tint)
                    .frame(width: 48, height: 48)
                    .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
            }
        }
        .padding(15)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private func connectionCard(_ connection: MinerPoolConnection, requested: Bool) -> some View {
        MinerControlsCard(fillsHeight: usesColumns) {
            Label(requested ? "Requested connection" : "Current connection",
                  systemImage: requested ? "arrow.right.circle" : "link")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            connectionValue("Server and port", value: connection.address,
                            highlighted: requested && connection.address != change.baseline.connection.address)
                .accessibilityIdentifier(requested ? "settings.pool.requestedAddress" : "settings.pool.currentAddress")
            connectionValue("Worker or wallet", value: connection.worker.isEmpty ? "Not configured" : connection.worker,
                            highlighted: requested && connection.worker != change.baseline.connection.worker)
        }
        .accessibilityElement(children: .contain)
    }

    private func connectionValue(_ title: String, value: String, highlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .fleetFont(.footnote, weight: .medium)
                .foregroundStyle(FleetTheme.secondary)
            Text(verbatim: value)
                .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                .foregroundStyle(highlighted ? FleetTheme.accent : FleetTheme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private var consequences: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(change.changesPassword ? "Replace saved password" : "Keep saved password", systemImage: "lock")
                .fleetFont(.footnote, weight: .semibold)
                .foregroundStyle(change.changesPassword ? FleetTheme.accent : FleetTheme.secondary)
                .accessibilityIdentifier("settings.pool.passwordChange")
            Label("The miner may reconnect after saving.", systemImage: "arrow.clockwise")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
            if let failure {
                Label(failure, systemImage: "exclamationmark.triangle")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.warning)
                    .accessibilityIdentifier("settings.pool.reviewError")
            } else if !canSave && !isSaving {
                Label("Reconnect and refresh the miner before saving.", systemImage: "wifi.slash")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.warning)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var actions: some View {
        HStack {
            #if os(macOS)
            cancelButton
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
                .keyboardShortcut(.cancelAction)
            Spacer(minLength: 12)
            #endif
            Button(action: onSave) {
                FleetPendingButtonLabel(title: "Save pool", pendingTitle: "Saving…", isPending: isSaving)
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: FleetLayout.isMac ? .compact : .comfortable))
            .disabled(!canSave || isSaving)
            .accessibilityIdentifier("settings.pool.confirm")
        }
        .fleetReadableWidth()
        .padding(.horizontal, FleetLayout.pagePadding)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(FleetTheme.canvas)
        .overlay(alignment: .top) { Divider() }
    }

    private var cancelButton: some View {
        Button("Cancel", role: .cancel, action: onCancel)
            .disabled(isSaving)
            .accessibilityIdentifier("settings.pool.cancelReview")
    }
}
#endif
