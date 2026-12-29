#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif

extension AddMinerView {
    func manualInputSection(stretchesVertically: Bool, compactSpacing: Bool = false,
                            collapsesForAccess: Bool = false) -> some View {
#if HASHFLEET_DESKTOP_ADAPTER
        VStack(alignment: .leading, spacing: 12) {
            Text("Add by address")
                .fleetFont(.headline, weight: .bold)
                .desktopSidebarText(id: "addMiner.manualDisclosure", isHeading: true)
            TextField("Miner name (optional)", text: $name)
                .addMinerInput(id: "addMiner.name", label: "Miner name (optional)")
                .disabled(isValidating)
            TextField(minerKind == .espMiner ? "IP address or hostname" : "Hostname or IP with XMRig port",
                      text: $address)
                .addMinerInput(id: "addMiner.address", label: "Network address")
                .textContentType(.url)
                .onSubmit { if minerKind == .espMiner { addMiner() } }
                .disabled(isValidating)
            if minerKind == .xmrig {
                SecureField("XMRig bearer token (optional)", text: $bearerToken)
                    .addMinerSecureInput(id: "addMiner.xmrigToken", label: "XMRig bearer token (optional)")
                    .disabled(isValidating)
            }
            if let fixture {
                Text(fixture.notice)
                    .fleetFont(.footnote)
                    .foregroundColor(FleetTheme.secondary)
                    .desktopSidebarText(id: "addMiner.fixtureNotice")
            } else if !connectionFormEnabled {
                Text("This offline preview cannot discover or connect to miners.")
                    .fleetFont(.footnote)
                    .foregroundColor(FleetTheme.secondary)
                    .desktopSidebarText(id: "addMiner.offlineNotice")
            }
            if let validationError {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Unable to add miner")
                        .desktopSidebarText(id: "addMiner.validationErrorHeading", isHeading: true)
                        .fleetFont(.subheadline, weight: .semibold)
                    Text(validationError)
                        .desktopSidebarText(id: "addMiner.validationError")
                        .fleetFont(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundColor(FleetTheme.warning)
            }
            Button(action: addMiner) {
                if isValidating {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Checking miner…")
                    }
                } else {
                    Text("Add miner")
                }
            }
            .desktopSidebarControl("Add miner", id: "addMiner.save",
                                   status: isValidating ? "Checking" : "")
            .disabled(!connectionFormEnabled || address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isValidating)
            Text(minerKind == .espMiner
                 ? "Hash Fleet checks the miner’s read-only system information before saving it."
                : "Hash Fleet checks the XMRig summary before saving the endpoint and optional token.")
                .fleetFont(.footnote)
                .foregroundColor(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .desktopSidebarText(id: "addMiner.validationDescription")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 16, border: FleetTheme.ink.opacity(0.10), cornerRadius: 20)
#else
        VStack(alignment: .leading, spacing: compactSpacing ? 10 : 14) {
            if collapsesForAccess || (!stretchesVertically && minerKind == .espMiner
                                     && (discovery.isScanning || !discovery.candidates.isEmpty)) {
                DisclosureGroup(isExpanded: $isManualExpanded) {
                    manualForm(centersDescription: stretchesVertically, compactSpacing: compactSpacing)
                        .padding(.top, 12)
                } label: {
                    sectionHeading("Add by address", symbol: "link")
                        .accessibilityIdentifier("addMiner.manualDisclosure")
                }
            } else {
                sectionHeading("Add by address", symbol: "link")
                manualForm(centersDescription: stretchesVertically, compactSpacing: compactSpacing)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: stretchesVertically ? .infinity : nil, alignment: .topLeading)
        .fleetCard(padding: compactSpacing ? 12 : 16, border: FleetTheme.ink.opacity(0.10), cornerRadius: 20)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("addMiner.manualCard")
#endif
    }

#if !HASHFLEET_DESKTOP_ADAPTER
    private func manualForm(centersDescription: Bool, compactSpacing: Bool) -> some View {
        let hasAddress = !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return VStack(alignment: .leading, spacing: compactSpacing ? 8 : 14) {
            minerNameField
            minerAddressField
            if minerKind == .xmrig { xmrigFields }
            VStack(alignment: .leading, spacing: 10) {
                if let validationError {
                    AddMinerValidationNotice(reason: validationError)
                }
                Button(action: addMiner) {
                    if isValidating {
                        Label {
                            Text("Checking miner…")
                        } icon: {
                            ProgressView().controlSize(.small)
                        }
                    } else {
                        Label("Add miner", systemImage: "plus")
                    }
                }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .darkPanel, size: .compact, fullWidth: true))
                .accessibilityIdentifier("addMiner.save")
                .disabled(!localNetwork.isGranted || !hasAddress || isValidating)
            }
            .id("addMiner.submitArea")

            if hasAddress && !localNetwork.isGranted {
                Button(action: requestLocalNetworkAccess) { localNetworkAccessLabel }
                    .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                    .disabled(localNetwork.status == .requesting)
                    .accessibilityHint("Local network access is required to add this miner.")
                    .accessibilityIdentifier("addMiner.manualAllowLocalNetwork")
            }

            Text(minerKind == .espMiner
                 ? "Keep your \(FleetDeviceCopy.current.name) and miner on the same local network. A live response confirms the connection."
                 : FleetDeviceCopy.current.xmrigConnectionExplanation)
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(centersDescription ? .center : .leading)
                .frame(maxWidth: centersDescription ? 340 : .infinity, alignment: centersDescription ? .center : .leading)
                .frame(maxWidth: .infinity, alignment: centersDescription ? .center : .leading)
        }
    }

    private var minerNameField: some View {
        VStack(alignment: .leading, spacing: 6) {
            inputLabel("Miner name (optional)", detail: "Leave blank to use the miner’s model.")
            TextField("Miner name (optional)", text: $name,
                      prompt: Text("Desk miner").foregroundStyle(FleetTheme.secondary))
                .textContentType(.nickname)
                .submitLabel(.next)
                .focused($focusedField, equals: .name)
                .onSubmit { focusedField = .address }
                .modifier(AddMinerFieldSurface(isFocused: focusedField == .name))
                .id(Field.name)
                .accessibilityIdentifier("addMiner.name")
        }
    }

    private var minerAddressField: some View {
        VStack(alignment: .leading, spacing: 6) {
            inputLabel(
                "Network address",
                detail: minerKind == .espMiner
                    ? "Use its IP address or .local hostname."
                    : "Enter the hostname or IP and XMRig HTTP port."
            )
            TextField(
                "Miner IP address or hostname",
                text: $address,
                prompt: Text(minerKind == .espMiner ? "192.168.1.42 or miner.local" : "127.0.0.1:18099")
                    .foregroundStyle(FleetTheme.secondary)
            )
            .keyboardType(.URL)
            .textContentType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($focusedField, equals: .address)
            #if os(iOS)
            .submitLabel(minerKind == .xmrig ? .next : .go)
            .onSubmit {
                if minerKind == .xmrig { focusedField = .token } else { addMiner() }
            }
            #else
            .submitLabel(.done)
            .onSubmit(addMiner)
            #endif
            .modifier(AddMinerFieldSurface(isFocused: focusedField == .address, monospaced: true))
            .id(Field.address)
            .accessibilityIdentifier("addMiner.address")
        }
    }

    private var xmrigFields: some View {
        VStack(alignment: .leading, spacing: 6) {
            inputLabel(
                "Access token (optional)",
                detail: "Stored in your Keychain."
            )
            SecureField("XMRig bearer token (optional)", text: $bearerToken,
                        prompt: Text("XMRig bearer token").foregroundStyle(FleetTheme.secondary))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.password)
                .focused($focusedField, equals: .token)
                .submitLabel(.done)
                .onSubmit { focusedField = nil }
                .modifier(AddMinerFieldSurface(isFocused: focusedField == .token))
                .id(Field.token)
                .accessibilityIdentifier("addMiner.xmrigToken")
            if FleetLayout.isMac {
                Button(action: findXMRigOnThisMac) {
                    if isFindingThisMac {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 24)
                    } else {
                        Label("Find XMRig on This Mac", systemImage: "desktopcomputer.and.macbook")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .buttonStyle(.bordered)
                .disabled(isFindingThisMac || isValidating)
                .accessibilityIdentifier("addMiner.findXMRigThisMac")
            }
        }
    }

    private func inputLabel(_ title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .fleetFont(.subheadline, weight: .semibold)
            Text(detail)
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
#endif
}

#if !HASHFLEET_DESKTOP_ADAPTER
private struct AddMinerValidationNotice: View {
    let reason: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.circle.fill")
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(FleetTheme.warning)
                .frame(width: 28, height: 28)
                .background(FleetTheme.warning.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Unable to add miner")
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                Text(reason)
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 12, fill: FleetTheme.warning.opacity(0.08),
                   border: FleetTheme.warning.opacity(0.28), cornerRadius: 12)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Unable to add miner. \(reason)")
        .accessibilityIdentifier("addMiner.validationError")
    }
}

private struct AddMinerFieldSurface: ViewModifier {
    let isFocused: Bool
    var monospaced = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        content
            .textFieldStyle(.plain)
            .fleetFont(.body, design: monospaced ? .monospaced : .default)
            .foregroundStyle(FleetTheme.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 48)
            .background(FleetTheme.canvas, in: shape)
            .overlay {
                shape.strokeBorder(isFocused ? FleetTheme.accent : FleetTheme.ink.opacity(0.14),
                                   lineWidth: isFocused ? 1.5 : 1)
                    .allowsHitTesting(false)
            }
    }
}
#endif
