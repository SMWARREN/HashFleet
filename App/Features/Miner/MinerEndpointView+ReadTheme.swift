#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

#if !HASHFLEET_DESKTOP_ADAPTER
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
                MinerToolMasthead(title: MinerThemeSummary.pageTitle, deviceName: device.name,
                                  symbol: "paintpalette", identifier: "endpoint.theme.title")

                if let error = model.error {
                    readEndpointFailure(title: "Theme read failed",
                                        guidance: "Check the miner’s connection, then retry the read.",
                                        reason: error, buttonTitles: ("Retry read", "Reading…"),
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
#endif

struct MinerThemeReading {
    let scheme: String?
    let primary: String?
    let primaryText: String?
    let highlight: String?
    let highlightText: String?

    init?(data: Data) {
        #if HASHFLEET_DESKTOP_ADAPTER
        guard data.count <= 64 * 1_024 else { return nil }
        #endif
        guard let fields = (try? JSONDecoder().decode(JSONValue.self, from: data))?.objectValue else { return nil }
        let accents = fields["accentColors"]?.objectValue
        let rawScheme = Self.text(fields["colorScheme"])
        #if HASHFLEET_DESKTOP_ADAPTER
        let normalizedScheme = rawScheme?.lowercased() ?? ""
        scheme = ["dark", "light", "white"].contains(normalizedScheme) ? normalizedScheme : nil
        #else
        scheme = rawScheme
        #endif
        primary = Self.colorText(Self.text(fields["primaryColor"]) ?? Self.text(accents?["--primary-color"]))
        primaryText = Self.colorText(Self.text(accents?["--primary-color-text"]))
        highlight = Self.colorText(Self.text(accents?["--highlight-bg"]))
        highlightText = Self.colorText(Self.text(accents?["--highlight-text-color"]))
        guard scheme != nil || primary != nil || primaryText != nil || highlight != nil || highlightText != nil else { return nil }
    }

    private static func text(_ field: JSONValue?) -> String? {
        guard case .string(let raw) = field else { return nil }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private static func colorText(_ value: String?) -> String? {
        #if HASHFLEET_DESKTOP_ADAPTER
        // Only a CSS hex swatch is displayable here. Never embed CSS or arbitrary firmware text.
        guard let value, swatchRGBA(value) != nil else { return nil }
        #endif
        return value
    }

    static func swatchRGBA(_ value: String) -> UInt32? {
        let digits = value.dropFirst()
        guard value.first == "#", [3, 4, 6, 8].contains(digits.utf8.count),
              digits.allSatisfy(\.isHexDigit) else { return nil }
        let hex: String
        switch digits.count {
        case 3, 4: hex = digits.map { String(repeating: $0, count: 2) }.joined()
        case 6, 8: hex = String(digits)
        default: return nil
        }
        guard let number = UInt32(hex, radix: 16) else { return nil }
        return hex.count == 6 ? (number << 8) | 0xff : number
    }
}

struct MinerThemeSummary: View {
    nonisolated static let pageTitle = "Miner web theme"

    #if HASHFLEET_DESKTOP_ADAPTER
    private typealias Label = String
    #else
    private typealias Label = LocalizedStringKey
    #endif

    let reading: MinerThemeReading
    #if !HASHFLEET_DESKTOP_ADAPTER
    var heading: LocalizedStringKey = "Reported appearance"
    @Environment(\.dynamicTypeSize) private var textSize
    #endif

    private enum Field: String, CaseIterable, Identifiable {
        case scheme, primary, primaryText, highlight, highlightText

        var id: String { rawValue }

        var title: Label {
            switch self {
            case .scheme: "Color scheme"
            case .primary: "Primary color"
            case .primaryText: "Primary text"
            case .highlight: "Highlight"
            case .highlightText: "Highlight text"
            }
        }

        func value(in reading: MinerThemeReading) -> String? {
            switch self {
            case .scheme: reading.scheme
            case .primary: reading.primary
            case .primaryText: reading.primaryText
            case .highlight: reading.highlight
            case .highlightText: reading.highlightText
            }
        }
    }

    private var fields: [Field] { Field.allCases.filter { $0.value(in: reading) != nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            #if HASHFLEET_DESKTOP_ADAPTER
            Text("Reported appearance")
                .fleetFont(.headline)
                .fleetOverviewInk(FleetTheme.ink)
                .fleetOverviewID("endpoint.theme.summary", heading: true)
            DesktopAdaptiveGrid(fields, minimumWidth: 130, columnSpacing: 10, rowSpacing: 10, maximumColumns: 2) {
                fieldTile($0)
            }
            #else
            Text(heading)
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("endpoint.theme.summary")

            FleetMinerDetailGrid(maximumColumns: textSize.isAccessibilitySize ? 1 : 2,
                                 minimumColumnWidth: 130, spacing: 10, balancesFourItems: false) {
                ForEach(fields) { fieldTile($0) }
            }
            #endif
        }
    }

    @ViewBuilder private func fieldTile(_ field: Field) -> some View {
        if let value = field.value(in: reading) {
            if field == .scheme {
                schemeTile(field.title, value: value, id: field.id)
            } else {
                colorTile(field.title, value: value, id: field.id)
            }
        }
    }

    private func schemeTile(_ title: Label, value raw: String, id: String) -> some View {
        let (label, symbol): (String, String) = switch raw.lowercased() {
        case "dark": ("Dark", "moon.fill")
        case "light": ("Light", "sun.max")
        case "white": ("White", "sun.max")
        default: (raw, "circle.lefthalf.filled")
        }
        return tile(title, value: label, id: id) {
            #if HASHFLEET_DESKTOP_ADAPTER
            FleetOverviewSecondarySymbol(name: symbol)
                .stroke(FleetTheme.accent, style: .init(width: 1.4, cap: .round, join: .round))
                .frame(width: 19, height: 19)
                .frame(width: 36, height: 36)
                .fleetCard(padding: 0, fill: FleetTheme.accent.opacity(0.10), borderWidth: 0, cornerRadius: 9)
            #else
            Image(systemName: symbol)
                .fleetFont(.title3, weight: .semibold)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 36, height: 36)
                .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 9))
            #endif
        }
    }

    private func colorTile(_ title: Label, value: String, id: String) -> some View {
        tile(title, value: value, id: id, monospacedValue: true) {
            if let color = swatchColor(value) {
                #if HASHFLEET_DESKTOP_ADAPTER
                Color.clear.frame(width: 36, height: 36)
                    .fleetCard(padding: 0, fill: color, border: FleetTheme.separator, cornerRadius: 9)
                #else
                let shape = RoundedRectangle(cornerRadius: 9)
                shape.fill(color)
                    .overlay { shape.strokeBorder(FleetTheme.separator) }
                    .frame(width: 36, height: 36)
                #endif
            } else {
                #if !HASHFLEET_DESKTOP_ADAPTER
                Image(systemName: "paintpalette")
                    .fleetFont(.title3)
                    .foregroundStyle(FleetTheme.secondary)
                    .frame(width: 36, height: 36)
                #endif
            }
        }
    }

    private func tile<Icon: View>(
        _ title: Label, value: String, id: String, monospacedValue: Bool = false,
        @ViewBuilder icon: () -> Icon
    ) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        let decoration = icon().desktopDecorativeArtwork()
        let fillsHeight = false
        #else
        let decoration = icon().accessibilityHidden(true)
        let fillsHeight = true
        #endif
        return MinerControlsCard(fillsHeight: fillsHeight) {
            decoration
            Text(title)
                .fleetFont(.footnote, weight: .medium)
                .fleetOverviewInk(FleetTheme.secondary)
            Text(value)
                .fleetFont(.title3, weight: .semibold, design: monospacedValue ? .monospaced : .default)
                .fleetOverviewInk(FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .textSelection(.enabled)
                #endif
                .fleetOverviewID("endpoint.theme.\(id).value")
        }
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("endpoint.theme.\(id)")
        #endif
    }

    private func swatchColor(_ value: String) -> Color? {
        guard let rgba = MinerThemeReading.swatchRGBA(value) else { return nil }
        let red = Double((rgba >> 24) & 0xff) / 255
        let green = Double((rgba >> 16) & 0xff) / 255
        let blue = Double((rgba >> 8) & 0xff) / 255
        let opacity = Double(rgba & 0xff) / 255
        #if HASHFLEET_DESKTOP_ADAPTER
        return Color(red: red, green: green, blue: blue, opacity: opacity)
        #else
        return Color(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
        #endif
    }
}
