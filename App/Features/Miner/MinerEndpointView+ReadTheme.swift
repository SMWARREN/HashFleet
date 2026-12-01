import SwiftUI
import HashFleetCore

extension MinerEndpointView {
    var updateThemePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "Update miner theme", deviceName: device.name,
                                  symbol: "paintpalette", identifier: "endpoint.updateTheme.title")

                if !store.isDemo, !canWrite {
                    readEndpointPanel {
                        MinerOfflineSettingsNotice(snapshot: store.snapshot(for: device.id))
                    }
                }

                updateThemeEditor

                if let data = try? MinerRequestSafety.jsonData(jsonText), let reading = MinerThemeReading(data: data) {
                    MinerThemeSummary(reading: reading, heading: "Staged appearance")
                }

                readEndpointDetails(responseIdentifier: "endpoint.updateTheme.rawResponse", showsRawResponse: model.error == nil)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
    }

    private var updateThemeEditor: some View {
        readEndpointPanel {
            Text("\(endpoint.method) \(endpoint.path)")
                .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                .foregroundStyle(FleetTheme.accent)
                .textSelection(.enabled)
                .accessibilityIdentifier("endpoint.updateTheme.request")
            Text("Target · \(device.address)")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)

            Divider().overlay(FleetTheme.separator)

            Text("Theme JSON")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            styledRequestJSONEditor(height: 108)
                .disabled(requestInProgress)

            if let error = model.error {
                Text(error)
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.warning)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("endpoint.updateTheme.error")
            }

            MinerToolCommand {
                Text(store.isDemo ? "Theme updates are unavailable in demo mode." :
                     "Include the web appearance fields you want to change.")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button(action: prepare) {
                    FleetPendingButtonLabel(title: "Review theme update", pendingTitle: "Sending…", isPending: requestInProgress)
                }
                .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: !FleetLayout.isMac))
                .disabled(requestInProgress || !canWrite)
                .accessibilityIdentifier("endpoint.send")
            }
        }
    }

    var readThemePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "Miner web theme", deviceName: device.name,
                                  symbol: "paintpalette", identifier: "endpoint.theme.title")

                if let error = model.error {
                    readEndpointFailure(title: "Theme read failed",
                                        guidance: "Check the miner’s connection, then retry the read.",
                                        reason: error, retryTitle: "Retry read", pendingTitle: "Reading…",
                                        identifier: "endpoint.theme.failure") {
                        themeRequestContext
                    }
                } else {
                    themeRequest
                    if let reading = model.themeReading {
                        MinerThemeSummary(reading: reading)
                    } else if !model.response.isEmpty {
                        readEndpointPanel {
                            readEndpointStatus(
                                title: "Theme details unavailable",
                                message: "Open Raw response to inspect the fields returned by the miner.",
                                symbol: "paintpalette", tint: FleetTheme.warning, identifier: "endpoint.theme.unavailable"
                            )
                        }
                    }
                }

                readEndpointDetails(responseIdentifier: "endpoint.theme.rawResponse", showsRawResponse: model.error == nil)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
    }

    private var themeRequestContext: some View {
        readEndpointRequestContext("\(endpoint.method) \(endpoint.path)",
                                   target: store.isDemo ? "Theme reads are unavailable in demo mode." : "Target · \(device.address)",
                                   identifier: "endpoint.theme")
    }

    private var themeRequest: some View {
        readEndpointPanel {
            MinerToolCommand {
                themeRequestContext
                readEndpointButton(title: "Read theme", reloadTitle: "Read again", pendingTitle: "Reading…")
            }
        }
    }
}

struct MinerThemeReading {
    let scheme: String?
    let primary: String?
    let primaryText: String?
    let highlight: String?
    let highlightText: String?

    init?(data: Data) {
        guard let fields = (try? JSONDecoder().decode(JSONValue.self, from: data))?.objectValue else { return nil }
        let accents = fields["accentColors"]?.objectValue
        scheme = Self.text(fields["colorScheme"])
        primary = Self.text(fields["primaryColor"]) ?? Self.text(accents?["--primary-color"])
        primaryText = Self.text(accents?["--primary-color-text"])
        highlight = Self.text(accents?["--highlight-bg"])
        highlightText = Self.text(accents?["--highlight-text-color"])
        guard scheme != nil || primary != nil || primaryText != nil || highlight != nil || highlightText != nil else { return nil }
    }

    private static func text(_ field: JSONValue?) -> String? {
        guard case .string(let raw) = field else { return nil }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

private struct MinerThemeSummary: View {
    let reading: MinerThemeReading
    var heading: LocalizedStringKey = "Reported appearance"
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(heading)
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("endpoint.theme.summary")

            FleetMinerDetailGrid(maximumColumns: textSize.isAccessibilitySize ? 1 : 2,
                                 minimumColumnWidth: 130, spacing: 10, balancesFourItems: false) {
                if let scheme = reading.scheme {
                    schemeTile(scheme)
                }
                if let primary = reading.primary {
                    colorTile("Primary color", value: primary, id: "primary")
                }
                if let primaryText = reading.primaryText {
                    colorTile("Primary text", value: primaryText, id: "primaryText")
                }
                if let highlight = reading.highlight {
                    colorTile("Highlight", value: highlight, id: "highlight")
                }
                if let highlightText = reading.highlightText {
                    colorTile("Highlight text", value: highlightText, id: "highlightText")
                }
            }
        }
    }

    private func schemeTile(_ raw: String) -> some View {
        let (label, symbol): (String, String) = switch raw.lowercased() {
        case "dark": ("Dark", "moon.fill")
        case "light": ("Light", "sun.max")
        case "white": ("White", "sun.max")
        default: (raw, "circle.lefthalf.filled")
        }
        return tile("Color scheme", value: label, id: "scheme") {
            Image(systemName: symbol)
                .fleetFont(.title3, weight: .semibold)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 36, height: 36)
                .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 9))
        }
    }

    private func colorTile(_ title: LocalizedStringKey, value: String, id: String) -> some View {
        tile(title, value: value, id: id, monospacedValue: true) {
            if let color = swatchColor(value) {
                let shape = RoundedRectangle(cornerRadius: 9)
                shape.fill(color)
                    .overlay { shape.strokeBorder(FleetTheme.separator) }
                    .frame(width: 36, height: 36)
            } else {
                Image(systemName: "paintpalette")
                    .fleetFont(.title3)
                    .foregroundStyle(FleetTheme.secondary)
                    .frame(width: 36, height: 36)
            }
        }
    }

    private func tile<Icon: View>(
        _ title: LocalizedStringKey, value: String, id: String, monospacedValue: Bool = false,
        @ViewBuilder icon: () -> Icon
    ) -> some View {
        let decoration = icon().accessibilityHidden(true)
        return MinerControlsCard(fillsHeight: true) {
            decoration
            Text(title)
                .fleetFont(.footnote, weight: .medium)
                .foregroundStyle(FleetTheme.secondary)
            Text(value)
                .fleetFont(.title3, weight: .semibold, design: monospacedValue ? .monospaced : .default)
                .foregroundStyle(FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .accessibilityIdentifier("endpoint.theme.\(id).value")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("endpoint.theme.\(id)")
    }

    private func swatchColor(_ value: String) -> Color? {
        let digits = value.dropFirst()
        guard value.first == "#", digits.allSatisfy(\.isHexDigit) else { return nil }
        let hex: String
        switch digits.count {
        case 3, 4: hex = digits.map { String(repeating: $0, count: 2) }.joined()
        case 6, 8: hex = String(digits)
        default: return nil
        }
        guard let number = UInt32(hex, radix: 16) else { return nil }
        let rgba = hex.count == 6 ? (number << 8) | 0xff : number
        return Color(.sRGB, red: Double((rgba >> 24) & 0xff) / 255,
                     green: Double((rgba >> 16) & 0xff) / 255,
                     blue: Double((rgba >> 8) & 0xff) / 255, opacity: Double(rgba & 0xff) / 255)
    }
}
