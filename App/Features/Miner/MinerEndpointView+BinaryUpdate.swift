import SwiftUI
import HashFleetCore

extension MinerEndpointView {
    private var updatesWebInterface: Bool { endpoint == .otaWWW }
    private var binaryUpdateID: String { updatesWebInterface ? "endpoint.webUpdate" : "endpoint.ota" }

    var binaryUpdatePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                binaryUpdateMasthead
                if !store.isDemo && !canWrite {
                    MinerOfflineSettingsNotice(snapshot: store.snapshot(for: device.id))
                }
                BinaryUpdatePanels(target: binaryTargetPanel, image: binaryImagePanel)
                binaryReviewPanel
                binaryUpdateResults
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
    }

    private var binaryUpdateMasthead: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        let titleStyle: Font.TextStyle = FleetLayout.isMac ? .largeTitle : (updatesWebInterface ? .title2 : .title)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(updatesWebInterface ? "Custom web UI update" : "Firmware OTA update")
                    .fleetFont(titleStyle, weight: .bold)
                    .tracking(-0.8)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("\(binaryUpdateID).title")
                Text(device.name)
                    .fleetFont(.subheadline, weight: .medium)
                    .foregroundStyle(FleetTheme.secondary)
                if store.isDemo {
                    Label("Demo · upload locked", systemImage: "lock.fill")
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: updatesWebInterface ? "macwindow" : "arrow.down.to.line")
                .fleetFont(.title3, weight: .semibold)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 52, height: 52)
                .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
                .accessibilityHidden(true)
        }
        .padding(FleetLayout.isMac ? 20 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private var binaryTargetPanel: some View {
        let info = store.snapshot(for: device.id)?.info
        return binaryUpdatePanel {
            MinerControlsHeader(title: "Target miner", subtitle: "Check the board and firmware before updating.", symbol: "cpu")
            Divider().overlay(FleetTheme.separator)
            binaryTargetDetail("Board version", value: reportedFirmwareValue(info?.boardVersion), id: "board")
            binaryTargetDetail("Installed firmware", value: reportedFirmwareValue(info?.version), id: "version")
            if updatesWebInterface {
                let selection = info?.raw["useCustomWWW"]?.boolValue.map { $0 ? "Custom" : "Built-in" }
                binaryTargetDetail("Web UI selection", value: selection ?? "Not reported", id: "webSelection")
            }
            binaryTargetDetail("Address", value: device.address, id: "address")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("\(binaryUpdateID).targetPanel")
    }

    private var binaryImagePanel: some View {
        binaryUpdatePanel {
            MinerControlsHeader(
                title: updatesWebInterface ? "Web interface image" : "Firmware image",
                subtitle: updatesWebInterface ? "Choose a compatible SPIFFS .bin image." : "Choose the OTA .bin built for this board.",
                symbol: "doc.badge.plus"
            )
            Divider().overlay(FleetTheme.separator)
            if let selectedFilename, let selectedData {
                Text(selectedFilename)
                    .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                    .foregroundStyle(FleetTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("\(binaryUpdateID).filename")
                Text(ByteCountFormatter.string(fromByteCount: Int64(selectedData.count), countStyle: .file))
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
            } else {
                Text("No image selected")
                    .fleetFont(.subheadline, weight: .medium)
                    .foregroundStyle(FleetTheme.ink)
            }
            Text("Nonempty .bin files up to \(MinerRequestSafety.maximumUploadBytes / 1_048_576) MiB.")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)

            Button {
                importing = true
            } label: {
                Label(selectedData == nil ? "Choose .bin file" : "Change .bin file", systemImage: "folder")
            }
            .buttonStyle(FleetPrimaryButtonStyle(tone: selectedData == nil ? .accent : .secondary,
                                                size: .compact, fullWidth: true))
            .disabled(requestInProgress)
            .accessibilityIdentifier("\(binaryUpdateID).chooseFile")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("\(binaryUpdateID).imagePanel")
    }

    private var binaryReviewPanel: some View {
        binaryUpdatePanel {
            Label(updatesWebInterface ? "Upload and activation" : "Verify image compatibility",
                  systemImage: "exclamationmark.triangle")
                .fleetFont(.headline, weight: .semibold)
                .foregroundStyle(FleetTheme.warning)
            if updatesWebInterface {
                Text("After upload, the miner’s `useCustomWWW` setting controls which interface it shows.")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("endpoint.webUpdate.activation")
            } else {
                Text("Use a board-specific OTA image. A merged factory image requires explicit firmware support.")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
            }
            if requestInProgress {
                Text("Keep this screen open and the miner powered and connected until the upload finishes.")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.warning)
            } else {
                Text("Review the file and type APPLY to start the upload.")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
            }
            Button(action: prepare) {
                FleetPendingButtonLabel(
                    title: "Review request…",
                    pendingTitle: updatesWebInterface ? "Uploading web interface…" : "Uploading firmware…",
                    isPending: requestInProgress
                )
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .disabled(!canWrite || selectedData == nil || requestInProgress)
            .accessibilityIdentifier("endpoint.send")
        }
    }

    @ViewBuilder private var binaryUpdateResults: some View {
        if let error = model.error {
            binaryUpdatePanel {
                Text("Request error").fleetFont(.headline)
                requestErrorContent(error)
            }
        }
        if !model.response.isEmpty {
            binaryUpdatePanel {
                Text("Response").fleetFont(.headline)
                responseContent
            }
        }
    }

    private func binaryUpdatePanel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8, content: content)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .fleetCard(padding: 13, border: FleetTheme.separator, cornerRadius: 18)
    }

    private func binaryTargetDetail(_ title: String, value: String, id: String) -> some View {
        LabeledContent {
            Text(value)
                .fleetFont(.caption, weight: .medium, design: .monospaced)
                .foregroundStyle(FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
        } label: {
            Text(title)
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
        }
        .accessibilityIdentifier("\(binaryUpdateID).target.\(id)")
    }

    private func reportedFirmwareValue(_ value: String?) -> String {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return "Not reported"
        }
        return value
    }
}

private struct BinaryUpdatePanels<Target: View, Image: View>: View {
    let target: Target
    let image: Image
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        FleetMinerDetailGrid(
            maximumColumns: FleetLayout.isMac && !textSize.isAccessibilitySize ? 2 : 1,
            minimumColumnWidth: 310
        ) {
            target
            image
        }
    }
}
