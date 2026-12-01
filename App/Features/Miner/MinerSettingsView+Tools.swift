import SwiftUI
import HashFleetCore

extension MinerSettingsView {
    var advancedPage: some View {
        let readOnly = !store.isDemo && store.minerDriverCapabilities(for: device, info: info).isReadOnly
        return settingsEditorPage("Tools & firmware", showsSaveFeedback: false) {
            settingsMasthead(
                "Tools & firmware",
                symbol: "wrench.and.screwdriver",
                titleID: "settings.tools.title",
                editingNote: "Review changes before sending them to this miner.",
                showsEditingNote: !readOnly
            )
        } content: {
            if readOnly {
                noEditableControls(showsDiagnostics: false)
                toolsPanel("Diagnostics", subtitle: "Read-only checks", symbol: "stethoscope", id: "diagnostics") {
                    toolsLink(MinerEndpoint.info.title, subtitle: "Read the miner's system-info response",
                              icon: ("doc.text", FleetTheme.chartThird), id: "settings.tools.info") {
                        MinerEndpointView(device: device, store: store, endpoint: .info, insights: insights)
                    }
                }
            } else {
                toolsSettingsEditor

                if FleetLayout.isMac && !dynamicTypeSize.isAccessibilitySize {
                    FleetMinerDetailGrid(minimumColumnWidth: 310, spacing: 12) {
                        AnyView(toolsDiagnostics)
                        AnyView(toolsFirmware)
                    }
                } else {
                    toolsDiagnostics
                    toolsFirmware
                }

                Label("Verify that the update file matches this miner’s board before uploading.",
                      systemImage: "exclamationmark.triangle")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.warning)
                    .accessibilityIdentifier("settings.tools.firmwareNote")
            }
        }
    }

    private var toolsSettingsEditor: some View {
        toolsPanel("Settings editor", subtitle: "Firmware-specific settings", symbol: "curlybraces", id: "editor") {
            toolsLink("Request JSON editor", subtitle: "Prepare and inspect a settings request.",
                      icon: ("doc.text", FleetTheme.accent), id: "settings.customJSON") {
                MinerCustomJSONRoute(device: device, store: store, insights: insights)
            }
        }
    }

    private var toolsDiagnostics: some View {
        toolsPanel("Diagnostics", subtitle: "Read-only checks", symbol: "stethoscope", id: "diagnostics") {
            toolsLink("Scan Wi-Fi networks", subtitle: "Find networks visible to this miner.",
                      icon: ("wifi", FleetTheme.chartThird), id: "settings.tools.wifi") {
                MinerEndpointView(device: device, store: store, endpoint: .wifiScan, insights: insights)
            }
            toolsLink("ASIC configuration", subtitle: "Read chip details and firmware tuning references.",
                      icon: ("cpu", FleetTheme.chartThird), id: "settings.tools.asic") {
                MinerEndpointView(device: device, store: store, endpoint: .asic, insights: insights)
            }
        }
    }

    private var toolsFirmware: some View {
        let version = info?.version.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return toolsPanel(
            "Firmware & maintenance",
            subtitle: version.isEmpty ? "Installed firmware not reported" : "Installed firmware · \(version)",
            symbol: "externaldrive",
            id: "firmware"
        ) {
            toolsLink("Firmware OTA update", subtitle: "Choose a firmware image for this board.",
                      icon: ("arrow.down.to.line", FleetTheme.accent), id: "settings.tools.ota") {
                MinerEndpointView(device: device, store: store, endpoint: .otaFirmware, insights: insights)
            }
            toolsLink("Custom web UI update", subtitle: "Choose a web interface image.",
                      icon: ("macwindow", FleetTheme.accent), id: "settings.tools.web") {
                MinerEndpointView(device: device, store: store, endpoint: .otaWWW, insights: insights)
            }
        }
    }

    private func toolsPanel<Content: View>(
        _ title: String, subtitle: String, symbol: String, id: String, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            settingsHubHeader(title, subtitle: subtitle, symbol: symbol)
                .padding(.bottom, 2)
            content()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: 13, border: FleetTheme.separator, cornerRadius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings.tools.panel.\(id)")
    }

    private func toolsLink<Destination: View>(
        _ title: String, subtitle: String, icon: (symbol: String, tint: Color), id: String,
        @ViewBuilder destination: @escaping () -> Destination
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        return NavigationLink(destination: destination) {
            HStack(spacing: 10) {
                Image(systemName: icon.symbol)
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(icon.tint)
                    .frame(width: 34, height: 34)
                    .background(icon.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .fleetFont(.subheadline, weight: .semibold)
                        .foregroundStyle(FleetTheme.ink)
                    Text(subtitle)
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .fleetFont(.caption, weight: .semibold)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .frame(minHeight: 54)
            .background(FleetTheme.canvas, in: shape)
            .overlay { shape.strokeBorder(FleetTheme.separator).allowsHitTesting(false) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .fleetPointerHover()
        .accessibilityLabel(title)
        .accessibilityHint(subtitle)
        .accessibilityIdentifier(id)
    }
}
