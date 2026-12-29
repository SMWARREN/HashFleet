#if HASHFLEET_DESKTOP_ADAPTER
#if os(Windows)
@_spi(Backends) import SwiftCrossUI
import class WinUI.Window
#else
import SwiftCrossUI
#endif
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore
#if os(iOS)
import WatchConnectivity
import HashFleetWatchCore
#endif

struct AddMinerView: View {
    let store: FleetStore
    /// Native workspace completion is owned by the presenting view, not a system open intent.
    var onBulkAddSuccess: (() -> Void)?
    @State var discoveryAddError: String?
    @State var addedAddresses: Set<String> = []
#if HASHFLEET_DESKTOP_ADAPTER
    private enum DesktopValidation {
        case draft(String?)
        case checking(UUID, Task<Void, Never>)
        case closed
    }

    var allowsDeviceConnections = false
    let fixture: DesktopAddMinerFixture?
    var connectionFormEnabled: Bool { allowsDeviceConnections || fixture != nil }
    private let isCurrentPresentation: @MainActor () -> Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.desktopTextScale) var discoveryTextScale
    #if os(Windows)
    @Environment(\.window) private var window
    #endif
    @State var discovery: MinerDiscoveryCoordinator
    @State var name = ""
    @State var address = ""
    @State var minerKind: MinerDevice.Kind = .espMiner
    @State var bearerToken = ""
    @State private var validation = DesktopValidation.draft(nil)

    var isValidating: Bool {
        if case .checking = validation { return true }
        return false
    }

    var validationError: String? {
        get {
            if case .draft(let reason) = validation { return reason }
            return nil
        }
        nonmutating set {
            if case .draft = validation { validation = .draft(newValue) }
        }
    }

    init(
        store: FleetStore,
        onBulkAddSuccess: (() -> Void)? = nil,
        allowsDeviceConnections: Bool = false,
        minerKind: MinerDevice.Kind = .espMiner,
        name: String = "",
        address: String = "",
        bearerToken: String = "",
        isCurrentPresentation: @escaping @MainActor () -> Bool = { true },
        discovery: MinerDiscoveryCoordinator? = nil,
        fixture: DesktopAddMinerFixture? = nil
    ) {
        self.store = store
        self.onBulkAddSuccess = onBulkAddSuccess
        self.allowsDeviceConnections = allowsDeviceConnections
        self.fixture = fixture
        self.isCurrentPresentation = isCurrentPresentation
        _minerKind = State(wrappedValue: fixture == nil ? minerKind : .espMiner)
        _name = State(wrappedValue: name)
        _address = State(wrappedValue: address)
        _bearerToken = State(wrappedValue: bearerToken)
        _discovery = State(wrappedValue: fixture?.makeDiscovery() ?? discovery ?? MinerDiscoveryCoordinator())
    }
#else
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
    @State var discovery = MinerDiscoveryCoordinator()
    @State var localNetwork = LocalNetworkAuthorization()
    @State var isManualExpanded = false
    /// Addresses added during this sheet session. Discovery can surface several miners at once,
    /// so adding one must not dismiss the sheet and lose the rest of the results.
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
#endif

    var body: some View {
#if HASHFLEET_DESKTOP_ADAPTER
        let limit = desktopViewportLimit
        return GeometryReader { viewport in
            desktopConnectionForm(width: viewport.size.width, height: viewport.size.height)
        }
        // Native sheets start with an unspecified proposal. Supply a finite viewport before
        // the reader so the form scrolls instead of growing the dialog with each new result.
        .frame(idealWidth: limit.width, maxWidth: limit.width, idealHeight: limit.height, maxHeight: limit.height)
        .background(FleetTheme.canvas)
        .foregroundColor(FleetTheme.ink)
        .onChange(of: discovery.candidates) { markAlreadyPresent(in: discovery.candidates) }
        .onChange(of: minerKind) { if minerKind != .espMiner { discovery.cancel() } }
        .onChange(of: address, perform: clearDesktopValidationError)
        .onChange(of: name, perform: clearDesktopValidationError)
        .onDisappear(perform: closeDesktopConnectionForm)
#else
        FleetPageNavigationStack { form }
        .presentationBackground(FleetTheme.canvas)
#endif
    }

#if HASHFLEET_DESKTOP_ADAPTER
    private var desktopViewportLimit: (width: Double, height: Double) {
        let preferred = (width: 800.0, height: 624.0)
        #if os(Windows)
        if let root = (window as? WinUI.Window)?.content?.xamlRoot,
           root.size.width > 0, root.size.height > 0 {
            // Account for the native ContentDialog chrome and keep its edges inside the window.
            return (min(preferred.width, max(1, Double(root.size.width) - 80)),
                    min(preferred.height, max(1, Double(root.size.height) - 80)))
        }
        #endif
        return preferred
    }

    private func desktopConnectionForm(width: Double, height: Double) -> some View {
        let expandedText = discoveryTextScale >= FleetTypography.expandedTextScale
        let wide = width - 40 >= 720 && !expandedText
        let short = !wide && !expandedText && height < 620
        let dismissTitle = addedAddresses.isEmpty ? "Cancel" : "Done"
        return VStack(alignment: .leading, spacing: 0) {
            Text("Add a miner")
                .desktopSidebarText(id: "addMiner.title", isHeading: true)
                .fleetFont(.largeTitle, weight: .bold)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .layoutPriority(1)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    AddMinerIntro(isWide: wide, isShort: short, isHardware: minerKind == .espMiner,
                                  isScanning: discovery.isScanning, allowsDeviceConnections: connectionFormEnabled)
                    if fixture == nil && FleetReleaseFeatures.xmrigEnabled { desktopKindPicker }
                    DesktopOverviewAxis(stacked: !wide, rowSpacing: 16, stackSpacing: 14, rowAlignment: .top) {
                        if minerKind == .espMiner { desktopDiscoveryCard }
                        manualInputSection(stretchesVertically: false)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Button(dismissTitle) {
                closeDesktopConnectionForm()
                dismiss()
            }
                .desktopSidebarControl(dismissTitle, id: "addMiner.dismiss")
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .layoutPriority(1)
        }
    }

    private var desktopKindPicker: some View {
        HStack(spacing: 8) {
            desktopKindOption(.espMiner, title: "ASIC / Hardware", id: "addMiner.kind.asic")
            desktopKindOption(.xmrig, title: "XMRig", id: "addMiner.kind.xmrig")
        }
    }

    private func desktopKindOption(_ kind: MinerDevice.Kind, title: String, id: String) -> some View {
        Button {
            minerKind = kind
        } label: {
            HStack(spacing: 6) {
                Text(title)
                if minerKind == kind { Text("Selected") }
            }
        }
        .desktopSidebarControl(title, id: id, status: minerKind == kind ? "Selected" : "")
        .buttonStyle(.plain)
    }
#else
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

    #endif

    /// Flags candidates that already exist in the fleet, using the same URL normalisation
    /// the store uses for duplicate detection.
    private func markAlreadyPresent(in candidates: [MinerDiscoveryCandidate]) {
        addedAddresses.formUnion(
            AddMinerMultiSelection.alreadyPresent(candidates: candidates, devices: store.isDemo ? store.savedDevices : store.devices)
        )
    }
}

extension AddMinerView {
#if HASHFLEET_DESKTOP_ADAPTER
    func addMiner() {
        guard connectionFormEnabled, isCurrentPresentation(), !store.isGuidedDemo,
              case .draft = validation else { return }
        let enteredKind = minerKind
        guard FleetReleaseFeatures.includes(enteredKind) else { return }
        let enteredAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = bearerToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !enteredAddress.isEmpty else { return }

        let candidate: MinerDevice
        do {
            candidate = MinerDevice(name: try store.validatedLocalName(name), address: enteredAddress,
                                    kind: enteredKind)
            let url = try candidate.validatedURL()
            if let fixture, !fixture.permitsManual(candidate, url: url, token: token) {
                validation = .draft(fixture.manualRejection)
                return
            }
            let existing = store.isDemo ? store.savedDevices : store.devices
            guard !existing.contains(where: { (try? $0.validatedURL()) == url }) else { throw FleetError.duplicate }
        } catch {
            validation = .draft(error.localizedDescription)
            return
        }

        let attempt = UUID()
        let inventorySession = store.inventorySessionID
        let task = Task {
            guard isPendingValidation(attempt) else { return }
            do {
                try await AddMinerEndpointValidation.validate(
                    device: candidate,
                    bearerToken: token.isEmpty ? nil : token,
                    session: store.session,
                    asicCheck: fixture?.check
                )
                guard isPendingValidation(attempt) else { return }
                guard store.inventorySessionID == inventorySession else {
                    validation = .draft("The fleet changed. Review the address and try again.")
                    return
                }
                if enteredKind == .xmrig {
                    try store.addXMRig(name: candidate.name, address: candidate.address, bearerToken: token)
                } else {
                    try store.add(name: candidate.name, address: candidate.address)
                }
                validation = .closed
                discovery.cancel()
                if let onBulkAddSuccess { onBulkAddSuccess() } else { dismiss() }
            } catch {
                guard isPendingValidation(attempt) else { return }
                validation = .draft(desktopValidationReason(error))
            }
        }
        validation = .checking(attempt, task)
    }

    private func isPendingValidation(_ attempt: UUID) -> Bool {
        guard !Task.isCancelled, isCurrentPresentation(), case .checking(let current, _) = validation else {
            return false
        }
        return current == attempt
    }

    private func clearDesktopValidationError() {
        if validationError != nil { validationError = nil }
    }

    private func closeDesktopConnectionForm() {
        let previous = validation
        validation = .closed
        if case .checking(_, let task) = previous { task.cancel() }
        discovery.cancel()
    }

    private func desktopValidationReason(_ error: any Error) -> String {
        if let apiError = error as? MinerAPIError {
            if case .http(let status, _, _) = apiError {
                return "The miner returned HTTP \(status). Check the address and try again."
            }
            return apiError.localizedDescription
        }
        if let fleetError = error as? FleetError { return fleetError.localizedDescription }
        if (error as? URLError)?.code == .timedOut { return "The miner did not respond in time. Try again." }
        return "Unable to confirm a compatible miner at this address. Check the address and try again."
    }
#else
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
#endif
}

// Discovery actions share the sheet’s private draft and validation state.
extension AddMinerView {
    var discoveryAllowed: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        if case .closed = validation { return false }
        return connectionFormEnabled && isCurrentPresentation() && !store.isGuidedDemo && minerKind == .espMiner
        #else
        localNetwork.isGranted
        #endif
    }

    func completeDiscovery() {
        #if HASHFLEET_DESKTOP_ADAPTER
        closeDesktopConnectionForm()
        AddMinerMultiSelection.completeInWorkspace(returnToFleet: onBulkAddSuccess, dismiss: { dismiss() })
        #else
        #if os(iOS)
        FleetWatchSetupCoordinator.syncIfPossible(devices: store.devices, isDemo: store.isDemo)
        #endif
        dismiss()
        #endif
    }

    /// Adds every discovered miner not already in the fleet. Settings are never changed.
    func addAllDiscovered() {
        guard discoveryAllowed, !discovery.candidates.isEmpty else {
            FleetHaptics.warning()
            return
        }
        if discovery.isScanning {
            discovery.cancel()
        }
        #if !HASHFLEET_DESKTOP_ADAPTER && os(macOS)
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
            #if HASHFLEET_DESKTOP_ADAPTER
            completeDiscovery()
            #elseif os(macOS)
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
        guard discoveryAllowed else {
            FleetHaptics.warning()
            return
        }
        FleetHaptics.medium()
        discoveryAddError = nil
        discovery.start()
    }

    /// Adds a discovered miner and stays on the sheet so the remaining results can be added too.
    func addMiner(_ candidate: MinerDiscoveryCandidate) {
        guard discoveryAllowed else {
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

#if !HASHFLEET_DESKTOP_ADAPTER
#Preview("Add miner") {
    AddMinerView(store: FleetStore())
}
#endif
