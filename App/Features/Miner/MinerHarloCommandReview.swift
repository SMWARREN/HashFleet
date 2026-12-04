import SwiftUI
import HashFleetCore

struct MinerHarloCommandReview: View {
    let device: MinerDevice
    let action: MinerHarloToolsPage.ConfirmAction
    let onConfirm: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize

    private var pairedLayout: AnyLayout {
        textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            pageContent.fixedSize(horizontal: false, vertical: true)
            ScrollView { pageContent }
                .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(FleetTheme.ink)
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 530, height: 385, startsCompactOnPhone: true, compactPhoneHeight: 460)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("harlo.review")
    }

    private var pageContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            MinerToolMasthead(title: action.title, deviceName: device.name, symbol: action.symbol,
                              identifier: "harlo.review.title")
            details
            actions
        }
        .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(device.address, systemImage: "cpu")
                .fleetFont(.caption, design: .monospaced)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityIdentifier("harlo.review.address")
            if action.showsVersions {
                pairedLayout {
                    versionTile("Installed version", value: action.installedVersion, isUpdate: false)
                    versionTile("Update version", value: action.updateVersion, isUpdate: true)
                }
            }
            Text(action.detail)
                .fleetFont(.subheadline)
                .foregroundStyle(FleetTheme.warning)
                .accessibilityIdentifier("harlo.review.detail")
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 14)
    }

    private func versionTile(_ title: String, value: String?, isUpdate: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).fleetFont(.caption, weight: .medium).foregroundStyle(FleetTheme.secondary)
            Text(value ?? "Not reported")
                .fleetFont(.headline, design: .monospaced)
                .foregroundStyle(isUpdate ? FleetTheme.accent : FleetTheme.ink)
                .accessibilityIdentifier(isUpdate ? "harlo.review.update" : "harlo.review.installed")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(isUpdate ? FleetTheme.accent.opacity(0.09) : FleetTheme.raised, in: RoundedRectangle(cornerRadius: 10))
    }

    private var actions: some View {
        pairedLayout {
            Button("Cancel", role: .cancel) { dismiss() }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("harlo.review.cancel")
            Button(action.buttonTitle, role: .destructive) {
                onConfirm()
                dismiss()
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .accessibilityIdentifier("harlo.review.apply")
        }
    }
}

#if DEBUG
/// Already-loaded Harlo data so tests render the populated cards without contacting a miner.
struct HarloPreview {
    var updates: [String: JSONValue] = [:]
    var time: [String: JSONValue] = [:]
    var schedules: [[String: JSONValue]] = []
    var lighting: [String: JSONValue] = [:]
    var discord: [String: JSONValue] = [:]
    var matter: [String: JSONValue] = [:]
    var network: [String: JSONValue] = [:]
    var fleet: [String: JSONValue] = [:]
    var wifiNetworks: [String] = []
    var message: String?
    var failure: String?
    var minerName = ""
    var ntpServer = ""
    var timezone = ""
    var webhook = ""
    var plugCode = ""
    var plugAddress = ""
    var wifiSSID = ""
}
#endif

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

func harloScheduleAction(_ schedule: [String: JSONValue]) -> String {
    let path = schedule["path"]?.stringValue ?? ""
    switch path {
    case "/api/asic/stop": return "Stop mining"
    case "/api/asic/start": return "Start mining"
    case "/api/reboot": return "Reboot"
    case "/api/tuning": return "Tuning"
    case "/api/display/mode":
        switch schedule["body"]?.objectValue?["mode"]?.stringValue {
        case "off": return "Display off"
        case "dashboard": return "Display on"
        default: return "Display mode"
        }
    case "": return "Scheduled action"
    default: return path.hasPrefix("/api/fans/") ? "Fan speed" : path
    }
}

func harloScheduleTiming(_ schedule: [String: JSONValue]) -> String {
    let names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    let days = (schedule["days"]?.arrayValue ?? []).compactMap(\.intValue)
        .compactMap { names[safe: $0] }.joined(separator: ", ")
    let slot = schedule["id"]?.intValue.map { "Slot \($0)" }
    let state = schedule["enabled"]?.boolValue == true ? nil : "Off"
    return [slot, schedule["time"]?.stringValue, days, state]
        .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
}
