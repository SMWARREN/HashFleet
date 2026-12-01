import SwiftUI
import HashFleetCore

extension MinerEndpointView {
    static let poolDeletionEffect = "This clears the saved pool configuration from the selected slot."

    private var poolDeletionTarget: (slotID: Int, path: String)? {
        MinerFirmwareAdapter(device: device).poolDeletionTarget(for: poolSlot)
    }

    private var poolDeletionUsesOneBasedIDs: Bool {
        MinerFirmwareAdapter(device: device).poolDeletionTarget(for: 0)?.slotID == 1
    }

    var poolDeletionDescription: String? {
        guard !poolDeletionUsesOneBasedIDs else { return nil }
        let raw = store.snapshot(for: device.id)?.info?.raw
        return reportedPoolSlot(poolSlot, inventory: SoloPoolSlotInventory(raw: raw))
    }

    func poolDeletionRestriction(for endpoint: MinerEndpoint, info: MinerInfo?) -> String? {
        guard case .deletePool(let index) = endpoint else { return nil }
        guard MinerFirmwareAdapter(device: device).poolDeletionTarget(for: index) != nil else {
            return "Choose a pool slot supported by this firmware."
        }
        if !poolDeletionUsesOneBasedIDs && SoloPoolSlotInventory.isAssigned(index, raw: info?.raw) {
            return "Reassign the Primary or Fallback pool before deleting this slot."
        }
        return nil
    }

    var deletePoolSlotPage: some View {
        let info = store.snapshot(for: device.id)?.info
        let restriction = poolDeletionRestriction(for: resolvedEndpoint, info: info)
        let identifier = "endpoint.deletePool"
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "Delete pool slot", deviceName: device.name, symbol: "trash",
                                  identifier: "\(identifier).title", isDestructive: true)

                if !store.isDemo && !canWrite {
                    readEndpointPanel {
                        MinerOfflineSettingsNotice(snapshot: store.snapshot(for: device.id))
                    }
                }

                poolSlotPicker(identifier: identifier, reported: poolDeletionDescription,
                               slots: poolDeletionUsesOneBasedIDs ? 0..<4 : 0..<8,
                               displayOffset: poolDeletionUsesOneBasedIDs ? 1 : 0)

                readEndpointPanel {
                    Text("Delete request")
                        .fleetFont(.headline)
                        .accessibilityAddTraits(.isHeader)
                    if let target = poolDeletionTarget {
                        poolRequestHeader("DELETE \(target.path)", identifier: "\(identifier).request",
                                          tint: FleetTheme.destructive)
                    }
                    Text("No request body")
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)

                    if let error = model.error {
                        Text(error)
                            .fleetFont(.footnote)
                            .foregroundStyle(FleetTheme.warning)
                            .textSelection(.enabled)
                            .accessibilityIdentifier("\(identifier).error")
                    }

                    Divider().overlay(FleetTheme.separator)

                    MinerToolCommand {
                        VStack(alignment: .leading, spacing: 4) {
                            if let restriction {
                                poolSlotNotice(restriction, symbol: "lock", identifier: "\(identifier).effect")
                            } else {
                                Text(Self.poolDeletionEffect)
                                    .foregroundStyle(FleetTheme.destructive)
                                    .accessibilityIdentifier("\(identifier).effect")
                            }
                            if store.isDemo {
                                Text("Pool deletion is locked in demo mode.")
                                    .foregroundStyle(FleetTheme.secondary)
                            }
                        }
                        .fleetFont(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Button(action: prepare) {
                            FleetPendingButtonLabel(title: "Review slot deletion", pendingTitle: "Sending…",
                                                   isPending: requestInProgress)
                        }
                        .buttonStyle(FleetPrimaryButtonStyle(tone: .destructive, size: .compact, fullWidth: !FleetLayout.isMac))
                        .disabled(requestInProgress || !canWrite || restriction != nil)
                        .accessibilityIdentifier("endpoint.send")
                    }
                }
                readEndpointDetails(responseIdentifier: "\(identifier).rawResponse", showsRawResponse: model.error == nil)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
        .onChange(of: poolSlot) { model.error = nil }
        .onChange(of: extraQuery) { model.error = nil }
    }

    var updatePoolSlotPage: some View {
        let inventory = SoloPoolSlotInventory(raw: store.snapshot(for: device.id)?.info?.raw)
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "Update pool slot", deviceName: device.name,
                                  symbol: "point.3.connected.trianglepath.dotted", identifier: "endpoint.updatePool.title")

                if !store.isDemo && !canWrite {
                    readEndpointPanel {
                        MinerOfflineSettingsNotice(snapshot: store.snapshot(for: device.id))
                    }
                }

                poolSlotPicker(identifier: "endpoint.updatePool", reported: reportedPoolSlot(poolSlot, inventory: inventory))
                poolSlotEditor
                readEndpointDetails(responseIdentifier: "endpoint.updatePool.rawResponse", showsRawResponse: model.error == nil)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
        .onChange(of: jsonText) { model.error = nil }
        .onChange(of: extraQuery) { model.error = nil }
        .onChange(of: poolSlot) { model.error = nil }
    }

    private func reportedPoolSlot(_ slot: Int, inventory: SoloPoolSlotInventory) -> String? {
        inventory.slots.first { $0.id == slot }.map { "\($0.roleLabel) · \($0.serverLabel)" }
    }

    private func poolSlotPicker(
        identifier: String, reported: String?, slots: Range<Int> = 0..<8, displayOffset: Int = 0
    ) -> some View {
        readEndpointPanel {
            Text("Pool slot ID")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)

            poolSlotButtons(slots, displayOffset: displayOffset, identifier: identifier)
                .disabled(requestInProgress)

            if let reported {
                Text(reported)
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("\(identifier).reportedSlot")
            } else {
                poolSlotNotice("Slot \(poolSlot + displayOffset) · Configuration unavailable",
                               symbol: "tray", identifier: "\(identifier).reportedSlot")
            }
        }
    }

    private func poolSlotNotice(_ message: String, symbol: String, identifier: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(FleetTheme.warning)
                .accessibilityHidden(true)
            Text(message)
                .foregroundStyle(FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier(identifier)
        }
        .fleetFont(.footnote)
        .fleetCard(padding: 9, fill: FleetTheme.raised, border: FleetTheme.separator, cornerRadius: 10)
    }

    private func poolSlotButtons(_ slots: Range<Int>, displayOffset: Int, identifier: String) -> some View {
        ViewThatFits(in: .horizontal) {
            if FleetLayout.isMac && !textSize.isAccessibilitySize {
                HStack(spacing: 6) {
                    ForEach(slots, id: \.self) { slot in
                        poolSlotButton(slot, displayedID: slot + displayOffset, identifier: identifier)
                            .frame(minWidth: 54)
                    }
                }
            }
            FleetMinerDetailGrid(maximumColumns: textSize.isAccessibilitySize ? 2 : 4,
                                 minimumColumnWidth: 58, spacing: 6, balancesFourItems: false) {
                ForEach(slots, id: \.self) { slot in
                    poolSlotButton(slot, displayedID: slot + displayOffset, identifier: identifier)
                }
            }
        }
    }

    private func poolSlotButton(_ slot: Int, displayedID: Int, identifier: String) -> some View {
        let selected = slot == poolSlot
        let shape = RoundedRectangle(cornerRadius: 9)
        return Button {
            poolSlot = slot
        } label: {
            Text(displayedID.formatted())
                .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                .foregroundStyle(selected ? FleetTheme.accent : FleetTheme.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(selected ? FleetTheme.accent.opacity(0.10) : FleetTheme.canvas, in: shape)
                .overlay { shape.strokeBorder(selected ? FleetTheme.accent : FleetTheme.separator).allowsHitTesting(false) }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Slot \(displayedID)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("\(identifier).slot.\(displayedID)")
    }

    private var poolSlotEditor: some View {
        readEndpointPanel {
            poolRequestHeader("\(resolvedEndpoint.method) \(resolvedEndpoint.path)", identifier: "endpoint.updatePool.request")

            Divider().overlay(FleetTheme.separator)

            Text("Replacement JSON")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            styledRequestJSONEditor(height: FleetLayout.isMac ? 132 : 108)
                .disabled(requestInProgress)

            if let error = model.error {
                Text(error)
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.warning)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("endpoint.updatePool.error")
            }

            MinerToolCommand {
                VStack(alignment: .leading, spacing: 4) {
                    Text(MinerTuningPoolDraft.replacementSummary)
                        .foregroundStyle(FleetTheme.warning)
                        .accessibilityIdentifier("endpoint.updatePool.replacementNotice")
                    if store.isDemo {
                        Text("Pool updates are locked in demo mode.")
                            .foregroundStyle(FleetTheme.secondary)
                    }
                }
                .fleetFont(.footnote)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

                Button(action: prepare) {
                    FleetPendingButtonLabel(title: "Review slot replacement", pendingTitle: "Sending…", isPending: requestInProgress)
                }
                .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: !FleetLayout.isMac))
                .disabled(requestInProgress || !canWrite)
                .accessibilityIdentifier("endpoint.send")
            }
        }
    }

    private func poolRequestHeader(_ methodAndPath: String, identifier: String, tint: Color = FleetTheme.accent) -> some View {
        let layout = FleetLayout.isMac && !textSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        return layout {
            Text(methodAndPath)
                .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                .foregroundStyle(tint)
                .textSelection(.enabled)
                .accessibilityIdentifier(identifier)
            Text("Target · \(device.address)")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
        }
    }
}
