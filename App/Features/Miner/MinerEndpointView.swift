import SwiftUI
import UniformTypeIdentifiers
import Observation
import HashFleetCore

struct MinerCommandResult: Identifiable {
    let id = UUID()
    let command: String
    let title: String
    let message: String
    let didWrite: Bool

    init(command: String, title: String, message: String, didWrite: Bool = false) {
        self.command = command
        self.title = title
        self.message = message
        self.didWrite = didWrite
    }
}

struct MinerEndpointView: View {
    let device: MinerDevice
    @Bindable var store: FleetStore
    let endpoint: MinerEndpoint
    private let opensWithDraft: Bool
    var insights: MiningInsightsStore?
    let onWriteCompleted: (() -> Void)?
    @State var model = MinerOperationModel()
    @State var jsonText: String
    @State var columns = ""
    @State var extraQuery = ""
    @State var poolSlot: Int
    @State var selectedData: Data?
    @State var selectedFilename: String?
    @State var importing = false
    @State private(set) var pending: PendingMinerWrite?
    @State private var confirmedRequest: PendingMinerWrite?
    @State private var isSendingWrite = false
    @State private var commandResult: MinerCommandResult?
    @State private var acknowledgedWrite = false
    @Environment(\.dynamicTypeSize) var textSize
    enum EditingField { case columns, query, json }
    @FocusState private var editingField: EditingField?
    var editingFocus: FocusState<EditingField?>.Binding { $editingField }

    var canWrite: Bool {
        MinerWriteAvailability.allows(
            store.snapshot(for: device.id), device: device,
            currentDevices: store.visibleDevices, isDemo: store.isDemo
        )
    }

    var requestInProgress: Bool {
        model.isRunning || isSendingWrite || confirmedRequest != nil
    }

    var simpleCommandEffect: String? {
        guard store.preferences.dashboardMode == .essentials, MinerRequestSafety.isWrite(endpoint) else { return nil }
        return endpoint.plainCommandEffect
    }

    private var usesSettingsEndpointEditor: Bool { endpoint == .settings && !opensWithDraft }

    private var usesPoolSlotEndpointEditor: Bool {
        guard !opensWithDraft, case .updatePool = endpoint else { return false }
        return true
    }

    private var endpointNavigationTitle: String {
        switch endpoint {
        case .updatePool where usesPoolSlotEndpointEditor: "Update pool slot"
        case .deletePool: "Delete pool slot"
        case .dashboardStatistics: "Dashboard statistics"
        default: endpoint.title
        }
    }

    init(
        device: MinerDevice,
        store: FleetStore,
        endpoint: MinerEndpoint,
        initialJSON: String? = nil,
        insights: MiningInsightsStore? = nil,
        onWriteCompleted: (() -> Void)? = nil
    ) {
        self.device = device
        self.store = store
        self.endpoint = endpoint
        opensWithDraft = initialJSON != nil
        self.insights = insights
        self.onWriteCompleted = onWriteCompleted
        _jsonText = State(initialValue: initialJSON ?? Self.template(for: endpoint))
        switch endpoint {
        case .updatePool(let slot), .deletePool(let slot):
            _poolSlot = State(initialValue: slot)
        default:
            _poolSlot = State(initialValue: 0)
        }
    }

    var resolvedEndpoint: MinerEndpoint {
        switch endpoint {
        case .updatePool: return .updatePool(poolSlot)
        case .deletePool: return .deletePool(poolSlot)
        default: return endpoint
        }
    }
    var isBinary: Bool { endpoint.isBinaryUpload }
    var needsJSON: Bool {
        switch endpoint {
        case .settings, .boot, .updatePool, .updateTheme: true
        default: false
        }
    }
    var isPool: Bool {
        switch endpoint {
        case .updatePool, .deletePool:
            return true
        default:
            return false
        }
    }

    var navigationIdentity: MinerNavigationIdentity {
        let context = MinerMiningContext.resolve(
            info: store.snapshot(for: device.id)?.info
        )
        let coin = context.pool?.coin
        return MinerNavigationIdentity(
            deviceName: device.name,
            poolName: context.pool == nil ? nil : context.providerLabel,
            coin: coin,
            market: coin.flatMap { insights?.coinMarkets[$0] }
        )
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: MinerSnapshotFreshness.refreshInterval)) { _ in
            timedContent
        }
        // A device write is a modal review, not a second push in the workspace's stack.
        // Keep its presenter outside the periodic telemetry subtree on every platform.
        .sheet(item: $pending, onDismiss: sendAfterReviewDismisses) { request in
            TimelineView(.periodic(from: .now, by: MinerSnapshotFreshness.refreshInterval)) { _ in
                confirmationSheet(request)
            }
        }
        .sheet(item: $commandResult, onDismiss: finishAcknowledgedWrite) { result in
            MinerCommandResultSheet(device: device, result: result) {
                acknowledgedWrite = result.didWrite
            }
            .interactiveDismissDisabled(result.didWrite && onWriteCompleted != nil)
        }
        .onDisappear { model.clearExport() }
        .fileImporter(
            isPresented: $importing,
            allowedContentTypes: [.data],
            allowsMultipleSelection: false,
            onCompletion: importFile
        )
    }

    private var timedContent: some View {
        Group {
            if isBinary {
                binaryUpdatePage
            } else if endpoint == .wifiScan {
                wifiScanPage
            } else if endpoint == .asic {
                asicConfigurationPage
            } else if endpoint == .info {
                systemInfoPage
            } else if endpoint == .statistics {
                statisticsHistoryPage
            } else if endpoint == .dashboardStatistics {
                dashboardStatisticsPage
            } else if endpoint == .scoreboard {
                scoreboardPage
            } else if endpoint == .logs {
                bufferedLogsPage
            } else if endpoint == .theme {
                readThemePage
            } else if endpoint == .updateTheme {
                updateThemePage
            } else if usesSettingsEndpointEditor {
                updateSettingsPage
            } else if usesPoolSlotEndpointEditor {
                updatePoolSlotPage
            } else if case .deletePool = endpoint {
                deletePoolSlotPage
            } else if endpoint == .boot {
                selectBootPartitionPage
            } else if endpoint == .recovery {
                recoveryPage
            } else if endpoint == .options {
                apiPreflightPage
            } else if endpoint == .identify {
                identifyPage
            } else if endpoint == .pause || endpoint == .resume {
                miningCommandPage
            } else if endpoint == .dismissBlockFound {
                dismissBlockFoundPage
            } else if endpoint == .restart {
                restartPage
            } else {
                endpointForm
            }
        }
        .fleetRevealEditingField(editingField)
        .navigationTitle(endpointNavigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(isSendingWrite)
        .scrollContentBackground(.hidden)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .fleetEditingDone(editingField != nil, identifier: "endpoint.keyboardDone") { editingField = nil }
        .toolbar {
            ToolbarItem(placement: .principal) {
                MinerNavigationTitle(pageTitle: endpointNavigationTitle)
            }
        }
        .environment(\.minerNavigationIdentity, navigationIdentity)
    }

    private var endpointForm: some View {
        FleetSettingsForm {
            overview
            if !store.isDemo && !canWrite {
                FleetSettingsSection { MinerOfflineSettingsNotice(snapshot: store.snapshot(for: device.id)) }
            }
            if isPool { poolSection }
            querySection
            if needsJSON { jsonSection }
            FleetSettingsSection {
                Button(action: prepare) {
                    HStack {
                        Label(
                            simpleCommandEffect != nil ? "Review \(endpoint.title.lowercased())…" :
                                (MinerRequestSafety.isWrite(endpoint) ? "Review request…" : "Send read request"),
                            systemImage: MinerRequestSafety.isWrite(endpoint) ? "hand.raised" : "arrow.down.circle"
                        )
                        Spacer()
                        if model.isRunning { ProgressView() }
                    }
                }.disabled(requestInProgress || (!canWrite && MinerRequestSafety.isWrite(endpoint)))
                    .accessibilityIdentifier("endpoint.send")
                if store.isDemo {
                    Text("Demo mode: writes are locked and explorer requests never contact a device.")
                        .fleetFont(.footnote)
                        .foregroundStyle(FleetTheme.secondary)
                }
            }
            .listRowBackground(FleetTheme.surface)
            resultSection
        }
    }

    func confirmationSheet(_ request: PendingMinerWrite) -> some View {
        MinerWriteConfirmation(
            device: device,
            request: request,
            isDemo: store.isDemo,
            isOffline: !canWrite,
            usesSettingsEndpointLayout: usesSettingsEndpointEditor,
            usesPoolSlotEndpointLayout: usesPoolSlotEndpointEditor
        ) {
            guard pending?.id == request.id, confirmedRequest == nil, canWrite else { return }
            confirmedRequest = request
            pending = nil
        }
        .environment(\.minerNavigationIdentity, navigationIdentity)
    }

    func sendAfterReviewDismisses() {
        // Cancel and interactive dismissal never stage an authorized request. A confirmed
        // request is consumed once and the lower-level write service rechecks availability.
        guard let request = confirmedRequest else { return }
        isSendingWrite = true
        confirmedRequest = nil
        Task {
            defer { isSendingWrite = false }
            await run(request.endpoint, body: request.body, query: request.query)
        }
    }

    func prepare() {
        guard pending == nil, confirmedRequest == nil, !isSendingWrite, !model.isRunning else { return }
        do {
            let query = try queryItems()
            let body: Data?
            if isBinary {
                guard let data = selectedData, !data.isEmpty else {
                    throw MinerToolError.message("Choose a valid .bin file first.")
                }
                body = data
            } else if needsJSON {
                body = try MinerRequestSafety.jsonData(jsonText)
                if endpoint == .boot && bootDraftLabel == nil {
                    throw MinerToolError.message("Enter a non-empty partition label.")
                }
            } else {
                body = nil
            }
            if MinerRequestSafety.isWrite(resolvedEndpoint) {
                guard !store.isDemo else {
                    throw MinerToolError.message("Writes are disabled in demo mode.")
                }
                guard canWrite else {
                    throw MinerToolError.message(
                        "Offline settings are read only. Reconnect and refresh first."
                    )
                }
                var poolDescription: String?
                var opensExactRequest = store.preferences.dashboardMode == .full
                if case .deletePool = resolvedEndpoint {
                    if let restriction = poolDeletionRestriction(
                        for: resolvedEndpoint, info: store.snapshot(for: device.id)?.info
                    ) {
                        throw MinerToolError.message(restriction)
                    }
                    // AxeOS locates the slot using the last slash in the request URI.
                    guard !query.contains(where: { $0.name.contains("/") || $0.value?.contains("/") == true }) else {
                        throw MinerToolError.message("Delete pool slot query parameters cannot contain slashes.")
                    }
                    opensExactRequest = true
                    poolDescription = poolDeletionDescription
                }
                editingField = nil
                pending = PendingMinerWrite(
                    endpoint: resolvedEndpoint,
                    body: body,
                    query: query,
                    filename: selectedFilename,
                    opensExactRequest: opensExactRequest,
                    poolSlotDescription: poolDescription
                )
            } else {
                Task { await run(resolvedEndpoint, body: body, query: query) }
            }
        } catch { model.recordFailure(error) }
    }

    func run(_ endpoint: MinerEndpoint, body: Data?, query: [URLQueryItem]) async {
        let isWrite = MinerRequestSafety.isWrite(endpoint)
        await model.execute(
            device: device,
            endpoint: endpoint,
            body: body,
            query: query,
            isDemo: store.isDemo,
            validatePreflight: { info in
                if let restriction = poolDeletionRestriction(for: endpoint, info: info) {
                    throw MinerToolError.message(restriction)
                }
            },
            writeAuthorized: { canWrite }
        )
        guard isWrite else { return }
        let commandTitle: String
        if case .deletePool(let index) = endpoint,
           let target = MinerFirmwareAdapter(device: device).poolDeletionTarget(for: index) {
            commandTitle = "Delete pool slot \(target.slotID)"
        } else {
            commandTitle = endpoint.title
        }
        let result: MinerCommandResult
        if let failure = model.error {
            FleetHaptics.error()
            result = MinerCommandResult(
                command: commandTitle,
                title: failureTitle(for: endpoint),
                message: failure
            )
        } else {
            FleetHaptics.success()
            await store.refresh()
            result = MinerCommandResult(
                command: commandTitle,
                title: endpoint == .identify ? "Identify request accepted" : "Request accepted",
                message: verificationMessage(for: endpoint),
                didWrite: true
            )
        }
        // The native review is already dismissed, even for a fast request or error.
        commandResult = result
    }

    private func failureTitle(for endpoint: MinerEndpoint) -> String {
        switch endpoint {
        case .restart: "Restart unconfirmed"
        case .identify: "Identify request unconfirmed"
        case .pause: "Pause request unconfirmed"
        case .resume: "Resume request unconfirmed"
        case .dismissBlockFound: "Alert dismissal unconfirmed"
        case .boot: "Boot change unconfirmed"
        case .deletePool: "Pool deletion unconfirmed"
        default: "Change not completed"
        }
    }

    private func verificationMessage(for endpoint: MinerEndpoint) -> String {
        switch endpoint {
        case .restart: "Check the miner’s status as it reconnects."
        case .identify: "Look for a signal on the selected miner."
        case .pause: "Use Resume Mining when you’re ready to start hashing again."
        case .resume: "Check this miner’s hashrate to confirm it has started hashing again."
        case .dismissBlockFound: "Check the miner’s reported alert status below. Its recorded block count is preserved."
        case .boot: "Wait for the miner to reconnect, then check its running partition."
        case .updatePool(let slot) where usesPoolSlotEndpointEditor:
            "Read System Info to verify the reported configuration for slot \(slot)."
        case .deletePool:
            "Check the miner’s pool list to verify that the slot was cleared."
        default: "Check the latest miner readings to verify the requested values."
        }
    }

    private func finishAcknowledgedWrite() {
        guard acknowledgedWrite else { return }
        acknowledgedWrite = false
        onWriteCompleted?()
    }

    func queryItems(columns: String? = nil, extraQuery: String? = nil) throws -> [URLQueryItem] {
        var items: [URLQueryItem] = []
        let columnsVal = (columns ?? self.columns).trimmingCharacters(in: .whitespacesAndNewlines)
        if endpoint == .statistics, !columnsVal.isEmpty { items.append(URLQueryItem(name: "columns", value: columnsVal)) }
        let extraQueryVal = extraQuery ?? self.extraQuery
        for line in extraQueryVal.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let name = String(parts[0]).trimmingCharacters(in: .whitespaces)
            guard parts.count == 2, !name.isEmpty else {
                throw MinerToolError.message("Query parameters must use name=value, one per line.")
            }
            guard !items.contains(where: { $0.name == name }) else {
                throw MinerToolError.message("Duplicate query parameter: \(name)")
            }
            items.append(URLQueryItem(name: name, value: String(parts[1])))
        }
        return items
    }

    func importFile(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            guard url.pathExtension.lowercased() == "bin" else {
                throw MinerToolError.message(
                    "Select a raw .bin image. Other file types are not accepted."
                )
            }
            let granted = url.startAccessingSecurityScopedResource()
            defer { if granted { url.stopAccessingSecurityScopedResource() } }
            let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard values.isRegularFile == true, let size = values.fileSize, size > 0,
                size <= MinerRequestSafety.maximumUploadBytes
            else {
                throw MinerToolError.message("Image must be a nonempty regular file no larger than 16 MiB.")
            }
            let data = try Data(contentsOf: url)
            guard !data.isEmpty, data.count <= MinerRequestSafety.maximumUploadBytes else {
                throw MinerToolError.message("Image size changed or exceeds the 16 MiB limit.")
            }
            selectedData = data
            selectedFilename = url.lastPathComponent
            model.error = nil
        } catch {
            selectedData = nil
            selectedFilename = nil
            model.error = error.localizedDescription
        }
    }
}

struct MinerCommandResultSheet: View {
    let device: MinerDevice
    let result: MinerCommandResult
    var identifierPrefix = "endpoint.result"
    var onDone: () -> Void = {}
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ViewThatFits(in: .vertical) {
            receiptContent.fixedSize(horizontal: false, vertical: true)
            ScrollView { receiptContent }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(FleetTheme.ink)
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 500, height: 350, startsCompactOnPhone: true)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifierPrefix)
    }

    private var receiptContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            MinerToolMasthead(title: result.title, deviceName: result.command,
                              symbol: result.didWrite ? "checkmark.circle.fill" : "exclamationmark.triangle",
                              identifier: "\(identifierPrefix).title")
            details
            Button("Done", role: .cancel) {
                onDone()
                dismiss()
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("\(identifierPrefix).done")
        }
        .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(device.name, systemImage: "cpu")
                .fleetFont(.headline)
                .accessibilityIdentifier("\(identifierPrefix).device")
            Text(device.address)
                .fleetFont(.caption, design: .monospaced)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityIdentifier("\(identifierPrefix).address")
            Divider().padding(.vertical, 3).accessibilityHidden(true)
            Text(result.message)
                .fleetFont(.subheadline)
                .foregroundStyle(result.didWrite ? FleetTheme.secondary : FleetTheme.warning)
                .accessibilityIdentifier("\(identifierPrefix).message")
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 14)
    }
}

#Preview("Endpoint request · demo") {
    let store = FleetStore(defaults: UserDefaults(suiteName: "app.hashfleet.preview.endpoint")!)
    store.loadDemo()
    return NavigationStack {
        if let device = store.devices.first {
            MinerEndpointView(device: device, store: store, endpoint: .settings, insights: MiningInsightsStore())
        } else {
            ContentUnavailableView("No demo miner", systemImage: "cpu")
        }
    }
}
