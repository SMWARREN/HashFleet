import SwiftUI
import HashFleetCore

struct MinerWriteConfirmation: View {
    let device: MinerDevice
    let request: PendingMinerWrite
    let isDemo: Bool
    var isOffline: Bool = false
    var usesSettingsEndpointLayout = false
    var usesPoolSlotEndpointLayout = false
    let onConfirm: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @FocusState private var tokenFocused: Bool
    @State private var confirmation = ""
    @State private var understood = false
    @State private var showsExactRequest = false
    @State private var hasShownExactRequest = false

    private var isRestart: Bool { request.endpoint == .restart }

    private var deletedPool: (slotID: Int, path: String)? {
        guard case .deletePool(let index) = request.endpoint else { return nil }
        return MinerFirmwareAdapter(device: device).poolDeletionTarget(for: index)
    }

    private var usesCompactEditorReview: Bool {
        FleetLayout.isMac && !textSize.isAccessibilitySize
            && (usesSettingsEndpointLayout || usesPoolSlotEndpointLayout || deletedPool != nil)
    }

    private var preferredWidth: CGFloat {
        if isRestart { return 640 }
        if usesPoolSlotEndpointLayout { return 740 }
        return usesSettingsEndpointLayout ? 720 : 680
    }

    private var preferredHeight: CGFloat {
        switch request.endpoint {
        case .identify, .pause, .resume, .dismissBlockFound, .deletePool: 520
        case .restart, .boot: 550
        default: 640
        }
    }

    private var mustOpenExactRequest: Bool {
        request.hasRequestParameters && !request.opensExactRequest && !hasShownExactRequest
    }

    private var canConfirm: Bool {
        !isDemo && !isOffline && !mustOpenExactRequest && understood && confirmation == "APPLY"
    }

    private var effectDescription: String {
        if request.endpoint == .boot {
            return "The miner may reboot immediately and restore its embedded web interface. Keep it powered until it reconnects."
        }
        if request.highRisk {
            return "Voltage, cooling, clock, boot and firmware changes can stop mining, "
                + "overheat hardware or leave the device unbootable. Verify the exact board "
                + "and firmware image. Keep power and Wi-Fi stable. The app cannot verify "
                + "electrical safety or image compatibility."
        }
        if request.endpoint == .updateTheme {
            return "This updates the appearance of the miner’s web interface."
        }
        if usesSettingsEndpointLayout {
            return "Settings changes can interrupt mining or connectivity."
        }
        if usesPoolSlotEndpointLayout {
            return MinerTuningPoolDraft.replacementSummary
        }
        if deletedPool != nil { return MinerEndpointView.poolDeletionEffect }
        return request.endpoint.plainCommandEffect ??
            "This may interrupt mining, change persisted configuration or affect connectivity. "
            + "The app cannot automatically undo this operation."
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                Group {
                    if isRestart {
                        restartReview
                    } else {
                        standardReview
                    }
                }
                .fleetRevealEditingField(tokenFocused ? "confirmation.token" : nil, using: proxy)
                .scrollContentBackground(.hidden)
                .background(FleetTheme.canvas)
                .navigationTitle("Review before sending")
                .scrollDismissesKeyboard(.interactively)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        MinerNavigationTitle(pageTitle: "Review before sending")
                    }
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                            .keyboardShortcut(.cancelAction)
                            .accessibilityIdentifier("confirmation.cancel")
                    }
                }
                .fleetEditingDone(tokenFocused, identifier: "confirmation.keyboardDone") { tokenFocused = false }
                .tint(FleetTheme.accent)
                .task(id: confirmation == "APPLY") {
                    guard confirmation == "APPLY" else { return }
                    tokenFocused = false
                    do {
                        try await Task.sleep(for: .milliseconds(300))
                        try Task.checkCancellation()
                        guard confirmation == "APPLY", !tokenFocused else { return }
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                            proxy.scrollTo("confirmation.sendAction", anchor: .bottom)
                        }
                    } catch { /* Editing or dismissing cancels the pending scroll. */  }
                }
            }
        }
        .fleetMinerDialog(width: preferredWidth, height: preferredHeight)
        .presentationBackground(FleetTheme.canvas)
        .interactiveDismissDisabled(understood)
    }

    private var restartReview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                restartMasthead
                FleetMinerDetailGrid(maximumColumns: FleetLayout.isMac && !textSize.isAccessibilitySize ? 2 : 1,
                                     minimumColumnWidth: 231, spacing: 12) {
                    restartTargetPanel
                    restartRequestPanel
                }
                restartAuthorizationPanel
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .accessibilityIdentifier("confirmation.restart")
    }

    private var restartMasthead: some View {
        let shape = RoundedRectangle(cornerRadius: 20)
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: "arrow.clockwise")
                .fleetFont(.title3, weight: .semibold)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 44, height: 44)
                .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text("Restart device?")
                    .fleetFont(.title2, weight: .bold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("confirmation.actionTitle")
                Text("Mining and monitoring will be interrupted while the miner comes back online.")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(15)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private var restartTargetPanel: some View {
        reviewPanel {
            reviewPanelTitle("Target miner", symbol: "cpu")
            Text(device.name)
                .fleetFont(.subheadline, weight: .semibold)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("confirmation.restart.device")
            Text(device.address)
                .fleetFont(.caption, design: .monospaced)
                .foregroundStyle(FleetTheme.secondary)
                .textSelection(.enabled)
                .accessibilityIdentifier("confirmation.restart.address")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("confirmation.restart.targetPanel")
    }

    private var restartRequestPanel: some View {
        reviewPanel {
            if request.opensExactRequest {
                reviewPanelTitle("Exact request", symbol: "terminal")
                exactRequest
            } else {
                requestDisclosure
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("confirmation.restart.requestPanel")
    }

    private var restartAuthorizationPanel: some View {
        reviewPanel {
            reviewPanelTitle("Authorize restart", symbol: "hand.raised")
            acknowledgement
                .toggleStyle(.switch)
                .frame(minHeight: 44)
            styledAuthorizationField
            sendButton
            availabilityNotice
        }
    }

    private func reviewPanel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8, content: content)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(FleetTheme.ink)
            .fleetCard(padding: usesCompactEditorReview ? 12 : 14, border: FleetTheme.separator, cornerRadius: 16)
    }

    private func reviewPanelTitle(_ title: String, symbol: String) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(FleetTheme.accent)
                .accessibilityHidden(true)
        }
        .fleetFont(.headline)
        .accessibilityAddTraits(.isHeader)
    }
}

extension MinerWriteConfirmation {
    private var standardReview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: usesCompactEditorReview ? 10 : 12) {
                standardMasthead
                if FleetLayout.isMac && !textSize.isAccessibilitySize &&
                    (usesCompactEditorReview ||
                     [MinerEndpoint.identify, .pause, .resume, .dismissBlockFound, .boot, .updateTheme].contains(request.endpoint)) {
                    FleetMinerDetailGrid(minimumColumnWidth: 231, spacing: 12) {
                        standardTargetPanel
                        standardRequestPanel
                    }
                } else {
                    standardTargetPanel
                    standardRequestPanel
                }
                standardAuthorizationPanel
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .accessibilityIdentifier("confirmation.standard")
    }

    private var standardMasthead: some View {
        let shape = RoundedRectangle(cornerRadius: 20)
        let warns = request.highRisk || request.endpoint == .pause || usesPoolSlotEndpointLayout
        let tint = deletedPool != nil ? FleetTheme.destructive : (warns ? FleetTheme.warning : FleetTheme.accent)
        let actionTitle = deletedPool.map { "Delete pool slot \($0.slotID)?" }
            ?? (request.endpoint.plainCommandEffect == nil ? request.endpoint.title : "\(request.endpoint.title)?")
        let actionSymbol = switch request.endpoint {
        case .identify: "dot.radiowaves.left.and.right"
        case .pause: "pause.circle"
        case .resume: "play.circle"
        case .dismissBlockFound: "bell.slash"
        case .deletePool: "trash"
        case .updatePool where usesPoolSlotEndpointLayout: "point.3.connected.trianglepath.dotted"
        default: usesSettingsEndpointLayout ? "slider.horizontal.3" : "paperplane"
        }
        return HStack(alignment: .top, spacing: 12) {
            if !textSize.isAccessibilitySize {
                Image(systemName: request.highRisk ? "exclamationmark.triangle.fill" : actionSymbol)
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(tint)
                    .frame(width: 44, height: 44)
                    .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(actionTitle)
                    .fleetFont(.title2, weight: .bold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("confirmation.actionTitle")
                if request.highRisk {
                    Text("High-risk device change")
                        .fleetFont(.caption, weight: .semibold)
                        .foregroundStyle(tint)
                }
                Text(effectDescription)
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(15)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(tint.opacity(0.3)).allowsHitTesting(false) }
    }

    private var standardTargetPanel: some View {
        reviewPanel {
            reviewPanelTitle("Target miner", symbol: "cpu")
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    targetName.fixedSize()
                    Spacer(minLength: 0)
                    targetAddress.fixedSize()
                }
                VStack(alignment: .leading, spacing: 4) {
                    targetName
                    targetAddress
                }
            }
            if let description = request.poolSlotDescription {
                Text(description)
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("confirmation.target.poolSlot")
            }
        }
    }

    private var targetName: some View {
        Text(device.name)
            .fleetFont(.subheadline, weight: .semibold)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("confirmation.target.name")
    }

    private var targetAddress: some View {
        Text(device.address)
            .fleetFont(.caption, design: .monospaced)
            .foregroundStyle(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
            .accessibilityIdentifier("confirmation.target.address")
    }

    private var standardRequestPanel: some View {
        reviewPanel {
            if request.opensExactRequest {
                reviewPanelTitle("Exact request", symbol: "terminal")
                standardRequestDetails
            } else {
                requestDisclosure
            }
        }
    }

    private var standardRequestDetails: some View {
        exactRequest
            .fleetCard(padding: usesCompactEditorReview ? 8 : 11, fill: FleetTheme.canvas,
                       border: FleetTheme.separator, cornerRadius: 10)
    }

    private var standardAuthorizationPanel: some View {
        reviewPanel {
            reviewPanelTitle("Authorize request", symbol: "hand.raised")
            acknowledgement
                .toggleStyle(.switch)
                .frame(minHeight: 44)
            availabilityNotice
            MinerToolCommand {
                styledAuthorizationField
                sendButton
            }
        }
    }

    private var styledAuthorizationField: some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        return authorizationField
            .textFieldStyle(.plain)
            .fleetFont(.subheadline, design: .monospaced)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(FleetTheme.canvas, in: shape)
            .overlay { shape.strokeBorder(tokenFocused ? FleetTheme.accent : FleetTheme.controlBorder).allowsHitTesting(false) }
            .id("confirmation.token")
    }

    private var exactRequest: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(request.endpoint.method) \(deletedPool?.path ?? request.endpoint.path)")
                .foregroundStyle(deletedPool == nil ? FleetTheme.accent : FleetTheme.destructive)
                .textSelection(.enabled)
                .accessibilityIdentifier("confirmation.methodAndPath")
            ForEach(Array(request.query.enumerated()), id: \.offset) { _, item in
                Text("Query: \(item.name) = \(item.value ?? "")").textSelection(.enabled)
            }
            if let filename = request.filename { Text("File: \(filename)").textSelection(.enabled) }
            Text(MinerRequestSafety.reviewedBody(request.body)).textSelection(.enabled)
                .accessibilityIdentifier("confirmation.body")
        }
        .fleetFont(.caption, design: .monospaced)
        .foregroundStyle(FleetTheme.ink)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var requestDisclosure: some View {
        Button {
            showsExactRequest.toggle()
            if showsExactRequest { hasShownExactRequest = true }
        } label: {
            HStack {
                if isRestart {
                    Text("View exact request")
                } else {
                    reviewPanelTitle("View exact request", symbol: "terminal")
                }
                Spacer(minLength: 8)
                Image(systemName: showsExactRequest ? "chevron.up" : "chevron.down")
                    .accessibilityHidden(true)
            }
            .foregroundStyle(FleetTheme.ink)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(showsExactRequest ? "Expanded" : "Collapsed")
        .accessibilityIdentifier("confirmation.showExactRequest")
        if showsExactRequest {
            if isRestart { exactRequest.padding(.vertical, 8) } else { standardRequestDetails }
        }
        if mustOpenExactRequest {
            Text("Open the exact request to review its parameters before sending.")
                .fleetFont(.footnote).foregroundStyle(FleetTheme.secondary)
        }
    }

    private var acknowledgement: some View {
        let title: String
        if isRestart {
            title = "I reviewed the target, request and restart impact"
        } else if deletedPool != nil {
            title = "I reviewed the slot, target and risks"
        } else if request.hasRequestParameters || request.opensExactRequest {
            title = "I reviewed the target, payload and risks"
        } else {
            title = "I reviewed the device, action and risks"
        }
        return Toggle(title, isOn: $understood)
            .disabled(mustOpenExactRequest)
            .accessibilityIdentifier("confirmation.understood")
    }

    private var authorizationField: some View {
        TextField("Type APPLY to authorize", text: $confirmation,
                  prompt: Text("Type APPLY to authorize").foregroundStyle(FleetTheme.secondary))
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .accessibilityLabel("Type APPLY to authorize")
            .accessibilityIdentifier("confirmation.token")
            .focused($tokenFocused)
            .submitLabel(.done)
            .onSubmit { tokenFocused = false }
    }

    private var sendButton: some View {
        let title = switch request.endpoint {
        case .restart: "Send restart request"
        case .identify: "Send identify request"
        case .pause: "Send pause request"
        case .resume: "Send resume request"
        case .boot: "Send boot request"
        case .dismissBlockFound: "Send dismissal request"
        case .deletePool: "Delete pool slot"
        case .updatePool where usesPoolSlotEndpointLayout: "Send pool replacement"
        default: usesSettingsEndpointLayout ? "Send settings update" : "Send confirmed request"
        }
        return Button(title, role: .destructive) {
            guard canConfirm else { return }
            onConfirm()
        }
        .buttonStyle(FleetPrimaryButtonStyle(tone: deletedPool == nil ? .accent : .destructive, size: .compact, fullWidth: true))
        .disabled(!canConfirm)
        .accessibilityIdentifier("confirmation.apply")
        .id("confirmation.sendAction")
    }

    @ViewBuilder private var availabilityNotice: some View {
        if isDemo { Text("Writes are locked in demo mode.").foregroundStyle(FleetTheme.secondary) }
        if isOffline {
            Text("Miner offline or stale. Reconnect before applying changes.")
                .foregroundStyle(FleetTheme.warning)
        }
    }
}
