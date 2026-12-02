import SwiftUI
import HashFleetCore

extension MinerEndpointView {
    var overview: some View {
        FleetSettingsSection {
            if let effect = simpleCommandEffect {
                Text(effect).fleetFont(.body)
                LabeledContent("Miner", value: device.name)
                Text("You can review the action before anything is sent. Not all firmware supports this action.")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
            } else {
                Text("\(resolvedEndpoint.method) \(resolvedEndpoint.path)")
                    .fleetFont(.callout, design: .monospaced)
                    .textSelection(.enabled)
                LabeledContent("Target", value: device.address)
                Label(model.capability, systemImage: "questionmark.circle")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
                Text(
                    "An upstream catalog entry is not a capability guarantee. Older or custom firmware "
                        + "may return 404, 405 or another firmware error. Requests are never retried as a "
                        + "different endpoint."
                )
                .fleetFont(.footnote)
            }
        }
        .listRowBackground(FleetTheme.surface)
    }

    var poolSection: some View {
        FleetSettingsSection("Pool slot") {
            Picker("NVS slot", selection: $poolSlot) {
                ForEach(0..<8) { Text("Slot \($0)").tag($0) }
            }
            Text(
                "Slots are persistent IDs 0–7, not the array position in info.pools. Read system info "
                    + "first. Deleting an active pool can interrupt mining. Update primaryPoolIndex / "
                    + "secondaryPoolIndex separately if needed."
            )
            .fleetFont(.footnote)
            .foregroundStyle(FleetTheme.secondary)
        }.disabled(model.isRunning)
            .listRowBackground(FleetTheme.surface)
    }

    var statisticsHistoryPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "Statistics history", deviceName: device.name,
                                  symbol: "chart.xyaxis.line", identifier: "endpoint.statistics.title")

                if let error = model.error {
                    readEndpointFailure(
                        title: "Statistics read failed",
                        guidance: "Check the request options and miner connection, then try again.",
                        reason: error, buttonTitles: ("Retry read", "Reading…"),
                        identifier: "endpoint.statistics.failure"
                    ) {
                        statisticsRequestContext
                    }
                }

                statisticsRequest

                if model.error == nil, !model.response.isEmpty {
                    readEndpointPanel {
                        if model.responseByteCount == 0 {
                            readEndpointStatus(title: "Response received",
                                               message: "Request completed successfully with an empty response.",
                                               symbol: "doc", identifier: "endpoint.statistics.result")
                        } else {
                            Label("Response received", systemImage: "checkmark.circle")
                                .fleetFont(.headline)
                                .accessibilityAddTraits(.isHeader)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel("Response received")
                                .accessibilityIdentifier("endpoint.statistics.result")
                        }
                        readEndpointRawResponse("endpoint.statistics.rawResponse", title: "View raw response")
                    }
                }

                readEndpointRequestOptions
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
    }

    private var statisticsRequestContext: some View {
        readEndpointRequestContext("\(endpoint.method) \(endpoint.path)", target: "Target · \(device.address)",
                                   identifier: "endpoint.statistics")
    }

    private var statisticsRequest: some View {
        readEndpointPanel {
            if model.error == nil {
                statisticsRequestContext
                Divider().overlay(FleetTheme.separator)
            }

            Text("Columns (optional)")
                .fleetFont(.subheadline, weight: .semibold)
                .accessibilityHidden(true)
            TextField("Columns (optional)", text: $columns, prompt: Text("hashrate,asicTemp,power"))
                .textFieldStyle(.plain)
                .focused(editingFocus, equals: .columns)
                .submitLabel(.done)
                .onSubmit { editingFocus.wrappedValue = nil }
                .fleetFont(.subheadline, design: .monospaced)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(FleetTheme.separator).allowsHitTesting(false) }
                .disabled(requestInProgress)
                .accessibilityIdentifier("endpoint.columns")
                .id(EditingField.columns)

            MinerToolCommand {
                Text(store.isDemo ? "Statistics reads are unavailable in demo mode." :
                     "Leave blank for firmware defaults. Separate column names with commas and match their case.")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if model.error == nil {
                    readEndpointButton(title: "Read statistics", reloadTitle: "Read again", pendingTitle: "Reading…")
                }
            }
        }
    }

    var querySection: some View {
        FleetSettingsSection {
            DisclosureGroup(simpleCommandEffect == nil ? "Additional query parameters" : "Advanced request options") {
                queryFields
            }
        }.disabled(model.isRunning)
            .listRowBackground(FleetTheme.surface)
    }

    @ViewBuilder var queryFields: some View {
        Text(
            "One name=value per line. Values are URL-encoded by the client. Only add "
                + "parameters your firmware documents."
        )
        .fleetFont(.footnote)
        TextEditor(text: $extraQuery)
            .focused(editingFocus, equals: .query)
            .fleetFont(.caption, design: .monospaced)
            .fleetMultilineInputHeight(80, editing: editingFocus.wrappedValue == .query)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .accessibilityLabel("Additional query parameters, one name equals value per line")
            .accessibilityIdentifier("endpoint.query")
            .id(EditingField.query)
    }

    var jsonSection: some View {
        FleetSettingsSection("JSON request body") {
            Text(
                "Only included keys will be sent. Use the exact firmware field names and types. "
                    + "Unknown fields are forwarded for custom firmware and may be ignored or rejected."
            )
            .fleetFont(.footnote)
            .foregroundStyle(FleetTheme.secondary)
            requestJSONEditor(height: 230)
            if endpoint == .settings {
                settingsFieldReference
            }
        }.disabled(model.isRunning)
            .listRowBackground(FleetTheme.surface)
    }

    var settingsFieldReference: some View {
        DisclosureGroup("All upstream PATCH fields") {
            Text(MinerSettingsReference.fields)
                .fleetFont(.caption, design: .monospaced)
                .textSelection(.enabled)
            Text(
                "Settings allows additional properties. This editor can send any JSON field, "
                    + "including firmware-specific additions. Pool objects support the complete "
                    + "nested Pool schema. Do not copy read-only telemetry into a PATCH."
            )
            .fleetFont(.footnote)
        }
    }

    func styledRequestJSONEditor(height: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        return requestJSONEditor(height: height)
            .scrollContentBackground(.hidden)
            .padding(6)
            .background(FleetTheme.canvas, in: shape)
            .overlay { shape.strokeBorder(FleetTheme.separator).allowsHitTesting(false) }
    }

    func requestJSONEditor(height: CGFloat) -> some View {
        TextEditor(text: $jsonText)
            .focused(editingFocus, equals: .json)
            .fleetFont(.caption, design: .monospaced)
            .fleetMultilineInputHeight(height, editing: editingFocus.wrappedValue == .json)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .accessibilityLabel("JSON request body")
            .accessibilityIdentifier("endpoint.json")
            .id(EditingField.json)
    }

    @ViewBuilder var resultSection: some View {
        if let error = model.error {
            FleetSettingsSection("Request error") {
                requestErrorContent(error)
            }
            .listRowBackground(FleetTheme.surface)
        }
        if !model.response.isEmpty {
            FleetSettingsSection("Response") {
                responseContent
            }
            .listRowBackground(FleetTheme.surface)
        }
    }

    @ViewBuilder func requestErrorContent(_ error: String) -> some View {
        Text(error).foregroundStyle(FleetTheme.warning).textSelection(.enabled)
        Text(
            "For a timed-out write, the outcome may be unknown. Read system info before "
                + "retrying. Network errors do not prove an endpoint is unsupported."
        )
        .fleetFont(.footnote)
    }

    @ViewBuilder var responseContent: some View {
        responseExportButton
        responseExportDetails
        Text(model.response)
            .fleetFont(.caption, design: .monospaced)
            .textSelection(.enabled)
    }

    var responseExportButton: some View {
        Button("Prepare export file", systemImage: "doc.badge.arrow.up") {
            model.prepareExport(isLog: endpoint == .logs)
        }
        .accessibilityIdentifier("endpoint.responseExport.prepare")
    }

    @ViewBuilder var responseExportDetails: some View {
        if let exportError = model.exportError {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "internaldrive")
                    .foregroundStyle(FleetTheme.warning)
                    .accessibilityHidden(true)
                Text(exportError)
                    .foregroundStyle(FleetTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("endpoint.responseExport.error")
            }
            .fleetFont(.subheadline)
            .fleetCard(padding: 11, fill: FleetTheme.raised,
                       border: FleetTheme.warning.opacity(0.38), cornerRadius: 11)
        }
        Text(
            "Exporting creates a temporary local file. It is removed on the next request "
                + "or when leaving this screen. Review private data before sharing."
        )
        .fleetFont(.footnote)
        .foregroundStyle(FleetTheme.secondary)
        if let file = model.exportedFile {
            ShareLink(item: file) {
                Label(
                    endpoint == .logs ? "Share downloaded logs" : "Share complete response",
                    systemImage: "square.and.arrow.up"
                )
            }
            .accessibilityIdentifier("endpoint.responseExport.share")
            Text(
                "Responses and logs can contain network names, pool credentials or other "
                    + "private data. Review before sharing."
            )
            .fleetFont(.footnote)
            .foregroundStyle(FleetTheme.secondary)
        }
    }

    func readEndpointPanel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(FleetTheme.ink)
            .fleetCard(padding: 15, border: FleetTheme.separator, cornerRadius: 18)
    }

    func commandTargetPanel(identifier: String) -> some View {
        let info = store.snapshot(for: device.id)?.info
        return MinerControlsCard(fillsHeight: true) {
            Label("Target miner", systemImage: "cpu")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            Divider().overlay(FleetTheme.separator)
            commandTargetField("Address", value: device.address, identifier: "\(identifier).address")
            if let hostname = MinerCapabilityPresentation.hostname(info: info)
                ?? MinerCapabilityPresentation.text(info?["mdnsHostname"]) {
                commandTargetField("Hostname", value: hostname, identifier: "\(identifier).hostname")
            }
        }
        .foregroundStyle(FleetTheme.ink)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("\(identifier).target")
    }

    private func commandTargetField(_ label: LocalizedStringKey, value: String, identifier: String) -> some View {
        LabeledContent {
            Text(value)
                .fleetFont(.caption, weight: .semibold, design: .monospaced)
                .textSelection(.enabled)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(identifier)
        } label: {
            Text(label)
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
        }
    }

    func readEndpointButton(
        title: String, reloadTitle: String, pendingTitle: String, tone: FleetPrimaryButtonStyle.Tone = .accent
    ) -> some View {
        Button {
            editingFocus.wrappedValue = nil
            prepare()
        } label: {
            FleetPendingButtonLabel(
                title: model.response.isEmpty ? title : reloadTitle,
                pendingTitle: pendingTitle,
                isPending: model.isRunning
            )
        }
        .buttonStyle(FleetPrimaryButtonStyle(tone: tone, size: .compact, fullWidth: !FleetLayout.isMac))
        .disabled(requestInProgress || store.isDemo)
        .accessibilityIdentifier("endpoint.send")
    }

    func readEndpointRequestContext(_ request: String, target: String, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(request)
                .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                .foregroundStyle(FleetTheme.accent)
                .textSelection(.enabled)
                .accessibilityIdentifier("\(identifier).request")
            Text(target)
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityIdentifier("\(identifier).target")
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    func readEndpointStatus(
        title: LocalizedStringKey, message: LocalizedStringKey? = nil, symbol: String,
        tint: Color = FleetTheme.accent, identifier: String
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            readEndpointStatusIcon(symbol: symbol, tint: tint)
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(identifier)
                if let message {
                    Text(message)
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityIdentifier("\(identifier)Detail")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    func readEndpointStatusIcon(symbol: String, tint: Color) -> some View {
        Image(systemName: symbol)
            .fleetFont(.title3, weight: .semibold)
            .foregroundStyle(tint)
            .frame(width: 44, height: 44)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            .accessibilityHidden(true)
    }

    func readEndpointFailure<RequestContext: View>(
        title: LocalizedStringKey, guidance: LocalizedStringKey, reason: String,
        buttonTitles: (retry: String, pending: String), identifier: String,
        @ViewBuilder requestContext: () -> RequestContext = { EmptyView() }
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            MinerToolCommand {
                HStack(alignment: .top, spacing: 12) {
                    readEndpointStatusIcon(symbol: "exclamationmark.triangle", tint: FleetTheme.warning)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(title)
                            .fleetFont(.title3, weight: .bold)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("\(identifier).title")
                        Text(guidance)
                            .fleetFont(.subheadline)
                            .foregroundStyle(FleetTheme.secondary)
                            .accessibilityIdentifier("\(identifier).guidance")
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                readEndpointButton(title: buttonTitles.retry, reloadTitle: buttonTitles.retry, pendingTitle: buttonTitles.pending)
            }

            VStack(alignment: .leading, spacing: 8) {
                requestContext()
                Text(reason)
                    .fleetFont(.footnote, weight: .medium, design: .monospaced)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("\(identifier).error")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(FleetTheme.warning.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(FleetTheme.ink)
        .fleetCard(padding: 18, border: FleetTheme.warning.opacity(0.32), cornerRadius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    func readEndpointRawResponse(_ identifier: String, title: LocalizedStringKey = "Raw response") -> some View {
        DisclosureGroup(title) {
            VStack(alignment: .leading, spacing: 8) { responseContent }
                .padding(.top, 8)
        }
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder func readEndpointDetails(
        responseIdentifier: String, showsRawResponse: Bool = true, showsRequestOptions: Bool = true
    ) -> some View {
        if showsRawResponse, !model.response.isEmpty {
            readEndpointPanel {
                readEndpointRawResponse(responseIdentifier)
            }
        }
        if showsRequestOptions { readEndpointRequestOptions }
    }

    var readEndpointRequestOptions: some View {
        readEndpointPanel {
            DisclosureGroup("Request options") {
                VStack(alignment: .leading, spacing: 8) {
                    if endpoint == .statistics {
                        Text("Column examples")
                            .fleetFont(.footnote, weight: .semibold)
                        Text("hashrate, hashrate_1m, asicTemp, vrTemp, power, fanSpeed, fanRpm, wifiRssi")
                            .fleetFont(.caption, design: .monospaced)
                            .foregroundStyle(FleetTheme.secondary)
                            .textSelection(.enabled)
                    }
                    queryFields
                }
                .padding(.top, 8)
            }
            .disabled(requestInProgress)
        }
    }
}

struct MinerToolMasthead: View {
    let title: String
    let deviceName: String
    let symbol: String
    let identifier: String
    var isDestructive = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        let tint = isDestructive ? FleetTheme.destructive : FleetTheme.accent
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .fleetFont(FleetLayout.isMac ? .largeTitle : .title, weight: .bold)
                    .tracking(-0.8)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(identifier)
                Text(deviceName)
                    .fleetFont(.subheadline, weight: .medium)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: symbol)
                .fleetFont(.title2, weight: .semibold)
                .foregroundStyle(tint)
                .frame(width: 56, height: 56)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 17))
                .accessibilityHidden(true)
        }
        .foregroundStyle(FleetTheme.ink)
        .padding(FleetLayout.isMac ? 20 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay {
            shape.strokeBorder((isDestructive ? tint : FleetWelcomeLighting.amber).opacity(0.30))
                .allowsHitTesting(false)
        }
    }
}

struct MinerToolCommand<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout = FleetLayout.isMac && !textSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(spacing: 16))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
        layout { content }
    }
}
