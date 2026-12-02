import SwiftUI
import HashFleetCore

extension MinerEndpointView {
    var selectBootPartitionPage: some View {
        let partitions = reportedBootPartitions
        let selection = bootDraftLabel
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: endpoint.title, deviceName: device.name,
                                  symbol: "internaldrive", identifier: "endpoint.boot.title")

                if !store.isDemo && !canWrite {
                    readEndpointPanel {
                        MinerOfflineSettingsNotice(snapshot: store.snapshot(for: device.id))
                    }
                }

                FleetMinerDetailGrid(maximumColumns: FleetLayout.isMac && !textSize.isAccessibilitySize ? 2 : 1,
                                     minimumColumnWidth: 248, spacing: 12) {
                    bootPartitionList(partitions, selection: selection)
                    bootPartitionRequest(selection: selection)
                }

                if !partitions.isEmpty {
                    readEndpointPanel { bootRequestJSON }
                }

                readEndpointDetails(responseIdentifier: "endpoint.boot.rawResponse", showsRawResponse: model.error == nil)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
        .onChange(of: jsonText) { model.error = nil }
        .onChange(of: extraQuery) { model.error = nil }
    }

    var bootDraftLabel: String? {
        guard case .string(let label)? = bootDraftFields?["partition"],
              !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return label
    }

    private var bootDraftFields: [String: JSONValue]? {
        guard jsonText.utf8.count <= MinerRequestSafety.maximumJSONBytes else { return nil }
        if jsonText.allSatisfy(\.isWhitespace) { return [:] }
        return try? JSONDecoder().decode([String: JSONValue].self, from: Data(jsonText.utf8))
    }

    private var reportedBootPartitions: [MinerBootPartition] {
        let reported = store.snapshot(for: device.id)?.info?.partitions ?? []
        var labels = Set<String>()
        return reported.compactMap(MinerBootPartition.init).filter { labels.insert($0.id).inserted }
    }

    private func selectBootPartition(_ label: String) {
        guard var fields = bootDraftFields else {
            model.error = "Correct the request JSON before changing the partition."
            return
        }
        fields["partition"] = .string(label)
        if let updated = try? JSONValue.object(fields).prettyPrinted() {
            jsonText = updated
            model.error = nil
        }
    }

    private func bootPartitionList(_ partitions: [MinerBootPartition], selection: String?) -> some View {
        MinerControlsCard(fillsHeight: true) {
            Text("Firmware partitions")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)

            if partitions.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle")
                        .fleetFont(.headline)
                        .foregroundStyle(FleetTheme.warning)
                        .frame(width: 36, height: 36)
                        .background(FleetTheme.warning.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                        .accessibilityHidden(true)
                    Text("Partition list unavailable. Enter the label in Request JSON.")
                        .fleetFont(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("endpoint.boot.partitionsUnavailable")
                }
                .fleetCard(padding: 10, fill: FleetTheme.raised, border: FleetTheme.separator, cornerRadius: 12)
                bootRequestJSON
            } else {
                ForEach(partitions) { partition in
                    bootPartitionRow(partition, isSelected: partition.id == selection)
                }
                .disabled(requestInProgress)
            }
        }
        .foregroundStyle(FleetTheme.ink)
    }

    private var bootRequestJSON: some View {
        DisclosureGroup("Request JSON") {
            Text("Use the exact partition label supplied by your firmware.")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
            styledRequestJSONEditor(height: 104)
        }
        .disabled(requestInProgress)
    }

    private func bootPartitionRow(_ partition: MinerBootPartition, isSelected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        return Button {
            selectBootPartition(partition.id)
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(partition.id)
                        .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                    Text(partition.details.joined(separator: " · "))
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? FleetTheme.accent : FleetTheme.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(minHeight: 44)
            .background(isSelected ? FleetTheme.accent.opacity(0.08) : FleetTheme.canvas, in: shape)
            .overlay { shape.strokeBorder(isSelected ? FleetTheme.accent : FleetTheme.separator).allowsHitTesting(false) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(partition.id)
        .accessibilityValue(partition.details.joined(separator: ", "))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("endpoint.boot.partition.\(partition.id)")
    }

    private func bootPartitionRequest(selection: String?) -> some View {
        MinerControlsCard(fillsHeight: true) {
            Text("Next boot")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(selection ?? "Choose a partition")
                .fleetFont(.title3, weight: .semibold, design: .monospaced)
                .foregroundStyle(selection == nil ? FleetTheme.secondary : FleetTheme.accent)
                .textSelection(.enabled)
                .accessibilityIdentifier("endpoint.boot.selection")
            Text("\(endpoint.method) \(endpoint.path)")
                .fleetFont(.caption, design: .monospaced)
                .foregroundStyle(FleetTheme.secondary)
                .textSelection(.enabled)
                .accessibilityIdentifier("endpoint.boot.request")
            Text("Target · \(device.address)")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)

            Text(store.isDemo ? "Boot changes are locked in demo mode." : "This request can reboot the miner and restore its embedded web interface.")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.warning)
                .fixedSize(horizontal: false, vertical: true)

            if let error = model.error {
                Text(error)
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.warning)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("endpoint.boot.error")
            }

            Button(action: prepare) {
                FleetPendingButtonLabel(title: "Review boot selection", pendingTitle: "Sending…", isPending: requestInProgress)
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .disabled(selection == nil || !canWrite || requestInProgress)
            .accessibilityIdentifier("endpoint.send")
        }
        .foregroundStyle(FleetTheme.ink)
    }
}

private struct MinerBootPartition: Identifiable {
    let id: String
    let details: [String]

    init?(_ value: JSONValue) {
        guard case .string(let label)? = value["label"],
              !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        id = label
        var details = [MinerCapabilityPresentation.text(value["version"]) ?? "Version unavailable"]
        if value["isCurrent"]?.boolValue == true { details.append("Running") }
        if value["isFactory"]?.boolValue == true { details.append("Factory") }
        self.details = details
    }
}
