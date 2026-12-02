import SwiftUI
import HashFleetCore
#if os(iOS)
import WatchConnectivity
import HashFleetWatchCore
#endif

struct AddMinerView: View {
    let store: FleetStore
    /// Native workspace completion is owned by the presenting view, not a system open intent.
    var onBulkAddSuccess: (() -> Void)?
    @Environment(\.dismiss) var dismiss
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    #if os(iOS)
    @Environment(\.colorScheme) private var colorScheme
    #endif
    @Environment(\.scenePhase) private var scenePhase
    @State var name = ""
    @State var address = ""
    @State var minerKind: MinerDevice.Kind = .espMiner
    @State var bearerToken = ""
    @State var isValidating = false
    @State var isFindingThisMac = false
    @State var validationError: String?
    @State var discoveryAddError: String?
    @State var discovery = MinerDiscoveryCoordinator()
    @State var localNetwork = LocalNetworkAuthorization()
    @State var isManualExpanded = false
    /// Addresses added during this sheet session. Discovery can surface several miners at once,
    /// so adding one must not dismiss the sheet and lose the rest of the results.
    @State var addedAddresses: Set<String> = []
    @FocusState var focusedField: Field?

    #if DEBUG
    init(
        store: FleetStore,
        onBulkAddSuccess: (() -> Void)? = nil,
        minerKind: MinerDevice.Kind = .espMiner,
        name: String = "",
        address: String = "",
        bearerToken: String = "",
        isValidating: Bool = false,
        isFindingThisMac: Bool = false,
        validationError: String? = nil,
        discoveryAddError: String? = nil,
        discovery: MinerDiscoveryCoordinator? = nil,
        localNetwork: LocalNetworkAuthorization? = nil,
        isManualExpanded: Bool = false,
        addedAddresses: Set<String> = []
    ) {
        self.store = store
        self.onBulkAddSuccess = onBulkAddSuccess
        _minerKind = State(initialValue: minerKind)
        _name = State(initialValue: name)
        _address = State(initialValue: address)
        _bearerToken = State(initialValue: bearerToken)
        _isValidating = State(initialValue: isValidating)
        _isFindingThisMac = State(initialValue: isFindingThisMac)
        _validationError = State(initialValue: validationError)
        _discoveryAddError = State(initialValue: discoveryAddError)
        let fixture = discovery == nil && localNetwork == nil ? MinerDiscoveryCoordinator.uiTestFixture() : nil
        _discovery = State(initialValue: discovery ?? fixture ?? MinerDiscoveryCoordinator())
        let authorization = localNetwork ?? LocalNetworkAuthorization()
        if fixture != nil {
            authorization.grantForTesting()
        } else if localNetwork == nil {
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("--ui-testing") {
                if arguments.contains("--ui-test-local-network-denied") { authorization.markDenied() }
                if arguments.contains("--ui-test-local-network-approval") { authorization.simulateApprovalForTesting() }
            }
        }
        _localNetwork = State(initialValue: authorization)
        _isManualExpanded = State(initialValue: isManualExpanded)
        _addedAddresses = State(initialValue: addedAddresses)
    }
    #endif

    enum Field { case name, address, token }

    var body: some View {
        FleetPageNavigationStack { form }
        .presentationBackground(FleetTheme.canvas)
    }

    private var form: some View {
        ScrollViewReader { proxy in
            connectionForm(proxy: proxy)
            .background(FleetTheme.canvas)
            .foregroundStyle(FleetTheme.ink)
            .navigationTitle("Add a miner")
            .navigationBarTitleDisplayMode(.inline)
            #if os(iOS)
            .toolbarBackground(FleetTheme.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(colorScheme, for: .navigationBar)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(addedAddresses.isEmpty ? "Cancel" : "Done") { dismiss() }
                        .accessibilityIdentifier("addMiner.dismiss")
                }
            }
            .fleetEditingDone(focusedField != nil, identifier: "addMiner.keyboardDone") { focusedField = nil }
            .tint(FleetTheme.accent)
            .onAppear { store.preferences.continueWithCurrentDashboard() }
            .onChange(of: address) { _, _ in validationError = nil }
            .onChange(of: validationError) { _, reason in
                guard reason != nil else { return }
                #if os(iOS)
                focusedField = nil
                #endif
                proxy.scrollTo("addMiner.submitArea", anchor: .bottom)
            }
            .onChange(of: minerKind) { _, _ in
                validationError = nil
                address = ""
                bearerToken = ""
            }
            .onChange(of: discovery.candidates) { oldVal, newVal in
                if newVal.count > oldVal.count {
                    FleetHaptics.light()
                }
                markAlreadyPresent(in: newVal)
            }
            .onChange(of: localNetwork.status) { _, status in
                if status != .granted { discovery.cancel() }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background {
                    discovery.cancel()
                    localNetwork.cancel()
                }
            }
            .onDisappear {
                discovery.cancel()
                localNetwork.cancel()
            }
        }
    }

    var discoveryCard: some View {
        discoveryCard(stretchesVertically: false)
    }

    func discoveryCard(stretchesVertically: Bool, compactAccess: Bool = false) -> some View {
        let presentsAccess = !localNetwork.isGranted && !discovery.isScanning
        let centersDescription = stretchesVertically && discovery.state == .idle
        return VStack(alignment: .leading, spacing: 14) {
            if presentsAccess {
                localNetworkAccessContent(stretchesVertically: centersDescription, compact: compactAccess)
            } else {
                sectionHeading("Find miners on Wi-Fi", symbol: "wifi")
            }
            if !presentsAccess && discovery.state == .idle {
                if centersDescription { Spacer(minLength: 0) }
                nearbyMinerScanDescription
                    .multilineTextAlignment(centersDescription ? .center : .leading)
                    .frame(maxWidth: centersDescription ? 310 : .infinity, alignment: centersDescription ? .center : .leading)
                    .frame(maxWidth: .infinity, alignment: centersDescription ? .center : .leading)
                if centersDescription { Spacer(minLength: 0) }
            }

            if case let .scanning(hostCount) = discovery.state {
                scanProgress(hostCount: hostCount)
            } else if localNetwork.isGranted && discovery.state == .idle {
                Button(action: startDiscovery) {
                    Label("Scan nearby miners", systemImage: "wifi")
                }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                .accessibilityIdentifier("addMiner.discoveryStart")
            }

            discoveryContent
            if let discoveryAddError {
                Label(discoveryAddError, systemImage: "exclamationmark.circle.fill")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("addMiner.bulkError")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: stretchesVertically ? .infinity : nil, alignment: .topLeading)
        .fleetCard(padding: compactAccess ? 12 : 16,
                   border: presentsAccess ? FleetTheme.accent.opacity(0.28) : FleetTheme.ink.opacity(0.10),
                   cornerRadius: 20)
        // Keep the card itself discoverable without allowing its identifier to replace the
        // identifiers of the scan button, cancel button, and result rows in the AX tree.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("addMiner.discoveryCard")
    }

    /// Flags candidates that already exist in the fleet, using the same URL normalisation
    /// the store uses for duplicate detection.
    private func markAlreadyPresent(in candidates: [MinerDiscoveryCandidate]) {
        addedAddresses.formUnion(
            AddMinerMultiSelection.alreadyPresent(candidates: candidates, devices: store.devices)
        )
    }
}

extension AddMinerView {
    func addMiner() {
        guard localNetwork.isGranted else { return }
        guard FleetReleaseFeatures.includes(minerKind) else { return }
        guard !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if minerKind == .espMiner {
            do {
                try store.add(
                    name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                    address: address.trimmingCharacters(in: .whitespacesAndNewlines)
                )
                #if os(iOS)
                FleetWatchSetupCoordinator.syncIfPossible(devices: store.devices, isDemo: store.isDemo)
                #endif
                dismiss()
            } catch {
                validationError = error.localizedDescription
            }
            return
        }

        isValidating = true
        validationError = nil
        let enteredAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let enteredName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = bearerToken.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            do {
                let candidate = MinerDevice(name: enteredName, address: enteredAddress, kind: .xmrig)
                _ = try await XMRigAPIClient(device: candidate, bearerToken: token.isEmpty ? nil : token).summary()
                try store.addXMRig(name: enteredName, address: enteredAddress, bearerToken: token)
                dismiss()
            } catch {
                validationError = error.localizedDescription
                isValidating = false
            }
        }
    }

    func findXMRigOnThisMac() {
        guard FleetLayout.isMac else { return }
        isFindingThisMac = true
        validationError = nil
        let token = bearerToken.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            for port in [18099, 4444, 8080, 18080] {
                let candidateAddress = "127.0.0.1:\(port)"
                let candidate = MinerDevice(name: "XMRig on This Mac", address: candidateAddress, kind: .xmrig)
                if (try? await XMRigAPIClient(
                    device: candidate,
                    bearerToken: token.isEmpty ? nil : token
                ).summary()) != nil {
                    address = candidateAddress
                    if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { name = "XMRig on This Mac" }
                    isFindingThisMac = false
                    return
                }
            }
            validationError = "No XMRig HTTP API answered on the common local ports. Enter its configured port manually."
            isFindingThisMac = false
        }
    }
}

// Discovery actions share the sheet’s private draft and validation state.
extension AddMinerView {
    /// Adds every discovered miner not already in the fleet. Settings are never changed.
    func addAllDiscovered() {
        guard localNetwork.isGranted, !discovery.candidates.isEmpty else {
            FleetHaptics.warning()
            return
        }
        if discovery.isScanning {
            discovery.cancel()
        }
        #if os(macOS)
        FleetMacNavigationTrace.record("addAll.begin", "candidates=\(discovery.candidates.count)")
        #endif
        let result = AddMinerMultiSelection.addAll(
            candidates: discovery.candidates, alreadyAdded: addedAddresses, customName: name
        ) { customName, candidate in
            try store.add(
                name: customName,
                address: candidate.address,
                firmwareFamily: candidate.firmwareFamily,
                detectedFamily: candidate.detectedFamily
            )
        }
        addedAddresses = result.addedAddresses
        if result.failures.isEmpty {
            discoveryAddError = nil
            FleetHaptics.success()
            #if os(macOS)
            FleetMacNavigationTrace.record("addAll.workspaceCompletion")
            AddMinerMultiSelection.completeInWorkspace(
                returnToFleet: onBulkAddSuccess, dismiss: { dismiss() }
            )
            FleetMacNavigationTrace.record("addAll.complete")
            #else
            FleetWatchSetupCoordinator.syncIfPossible(devices: store.devices, isDemo: store.isDemo)
            dismiss()
            FleetSystemNavigation.request()
            #endif
        } else {
            FleetHaptics.error()
            discoveryAddError = result.failures.joined(separator: "\n")
        }
    }

    func startDiscovery() {
        guard localNetwork.isGranted else {
            FleetHaptics.warning()
            return
        }
        FleetHaptics.medium()
        discoveryAddError = nil
        discovery.start()
    }

    /// Adds a discovered miner and stays on the sheet so the remaining results can be added too.
    func addMiner(_ candidate: MinerDiscoveryCandidate) {
        guard localNetwork.isGranted else {
            FleetHaptics.warning()
            return
        }
        guard !addedAddresses.contains(candidate.address) else {
            FleetHaptics.light()
            return
        }
        do {
            // A custom name belongs to a single miner, so only apply it to the first one added.
            // Every later miner resolves its own model-derived name after the first live response.
            let customName = AddMinerMultiSelection.name(
                forCustomName: name, alreadyAdded: addedAddresses
            )
            try store.add(
                name: customName,
                address: candidate.address,
                firmwareFamily: candidate.firmwareFamily,
                detectedFamily: candidate.detectedFamily
            )
            addedAddresses.insert(candidate.address)
            validationError = nil
            FleetHaptics.light()
            #if os(iOS)
            FleetWatchSetupCoordinator.syncIfPossible(devices: store.devices, isDemo: store.isDemo)
            #endif
        } catch FleetError.duplicate {
            // Already in the fleet from an earlier session. Reflect that rather than erroring.
            addedAddresses.insert(candidate.address)
            FleetHaptics.light()
        } catch {
            validationError = error.localizedDescription
            FleetHaptics.error()
        }
    }
}

#Preview("Add miner") {
    AddMinerView(store: FleetStore())
}
