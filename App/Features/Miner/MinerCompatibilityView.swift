import SwiftUI
import HashFleetCore

/// A friendly, manual compatibility check.
///
/// Opening this screen contacts nothing. A check runs only when the person taps the button, and it
/// performs exactly two read operations: `GET /api/system/info` and `GET /api/system/asic`. No
/// settings are written, no presets are applied and no other endpoint is probed. In demo mode the
/// button is disabled and this screen only describes the built-in sample, so no request is possible
/// and no probe result is invented.
///
/// Wording rules enforced here:
/// - A field the device did not send is reported as "Not reported", never as unsupported hardware.
/// - A transport, authentication or server error is "Could not check", never "Unsupported".
/// - Nothing is inferred from the ASIC or board name. Unknown models stay fully usable, because
///   support is read from what the device actually reports rather than from any built-in list.
struct MinerCompatibilityView: View {
    let device: MinerDevice
    @Bindable var store: FleetStore
    var insights: MiningInsightsStore?
    @Environment(\.dynamicTypeSize) var dynamicTypeSize

    /// Checks are user-driven. `.task(id:)` only acts once a tap has advanced the request counter,
    /// so appearing, returning from a child screen or a state change never triggers a request.
    @State private var checkRequest = 0
    @State private var handledRequest = 0

    private var report: MinerCapabilityReport? {
        guard let report = store.capabilities.reports[device.id],
              report.infoStatus != .notChecked || report.asicStatus != .notChecked else { return nil }
        return report
    }
    private var isChecking: Bool { store.capabilities.checking.contains(device.id) }
    /// Demo mode never probes, so the sample telemetry is shown as a preview of the layout only.
    private var demoInfo: MinerInfo? { store.isDemo ? store.snapshot(for: device.id)?.info : nil }

    private var navigationIdentity: MinerNavigationIdentity {
        let context = MinerMiningContext.resolve(info: store.snapshot(for: device.id)?.info)
        let coin = context.pool?.coin
        return MinerNavigationIdentity(
            deviceName: device.name,
            poolName: context.pool == nil ? nil : context.providerLabel,
            coin: coin,
            market: coin.flatMap { insights?.coinMarkets[$0] }
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "Compatibility check", deviceName: device.name,
                                  symbol: "checkmark.seal", identifier: "compatibility.title")
                summaryPanel
                if let report, !store.isDemo {
                    if !lastCheckFailed {
                        resultSection(report)
                    }
                    if report.info != nil || report.asic != nil {
                        identitySection(info: report.info, asic: report.asic)
                        rawSection(info: report.info, asic: report.asic)
                    }
                } else if let demoInfo {
                    identitySection(info: demoInfo, asic: nil)
                    rawSection(info: demoInfo, asic: nil)
                }
                footerSection
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .navigationTitle("Check compatibility")
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .toolbar {
            ToolbarItem(placement: .principal) {
                MinerNavigationTitle(pageTitle: "Check compatibility")
            }
        }
        .environment(\.minerNavigationIdentity, navigationIdentity)
        .task(id: checkRequest) {
            guard checkRequest > handledRequest, !store.isDemo else { return }
            handledRequest = checkRequest
            await store.capabilities.check(device: device, isDemo: store.isDemo)
        }
    }

    // MARK: - Summary

    @ViewBuilder private var summaryPanel: some View {
        if lastCheckFailed, let report {
            VStack(alignment: .leading, spacing: 14) {
                summaryControls
                Divider().accessibilityHidden(true)
                resultSection(report)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(FleetTheme.ink)
            .fleetCard(padding: 15, border: FleetTheme.warning.opacity(0.30), cornerRadius: 18)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("compatibility.incomplete")
        } else {
            compatibilityPanel { summaryControls }
        }
    }

    private var summaryControls: some View {
        let status = summary
        return MinerToolCommand {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: status.symbol)
                    .fleetFont(.headline, weight: .semibold)
                    .foregroundStyle(status.tint)
                    .frame(width: 34, height: 34)
                    .background(status.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(status.title).fleetFont(.headline)
                    Text(status.detail).fleetFont(.subheadline).foregroundStyle(FleetTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("compatibility.status")

            Button { checkRequest += 1 } label: {
                FleetPendingButtonLabel(title: buttonTitle, pendingTitle: "Checking…", isPending: isChecking)
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: !FleetLayout.isMac))
            .disabled(isChecking || store.isDemo)
            .accessibilityIdentifier(lastCheckFailed ? "compatibility.retry" : "compatibility.check")
            .accessibilityHint("Reads system info and ASIC configuration from this miner.")
        }
    }

    private struct Summary {
        let title: String
        let detail: String
        let symbol: String
        let tint: Color
    }

    private var summary: Summary {
        if store.isDemo {
            return Summary(
                title: "Demo preview",
                detail: "Checking is disabled in demo mode. The identity below comes from the built-in sample.",
                symbol: "lock.fill",
                tint: FleetTheme.secondary
            )
        }
        if isChecking {
            return Summary(
                title: "Checking…",
                detail: "Reading firmware information and ASIC configuration.",
                symbol: "arrow.triangle.2.circlepath",
                tint: FleetTheme.accent
            )
        }
        guard let report else {
            return Summary(
                title: "Not checked yet",
                detail: "Run a read-only check of system info and ASIC configuration.",
                symbol: "questionmark.circle",
                tint: FleetTheme.secondary
            )
        }
        let info = report.infoStatus
        let asic = report.asicStatus
        if info.isFailed || asic.isFailed {
            let detail = if info.isFailed && asic.isFailed {
                "System info and ASIC configuration couldn’t be read. Support for both is still unknown."
            } else if info.isFailed {
                "System info couldn’t be read. Support for that read is still unknown."
            } else {
                "ASIC configuration couldn’t be read. Support for that read is still unknown."
            }
            return Summary(
                title: "Check incomplete",
                detail: detail,
                symbol: "exclamationmark.triangle",
                tint: FleetTheme.warning
            )
        }
        switch (info, asic) {
        case (.supported, .supported):
            return Summary(
                title: "Both reads supported",
                detail: "This miner returned system info and ASIC configuration.",
                symbol: "checkmark.seal.fill",
                tint: FleetTheme.positive
            )
        case (.supported, _):
            return Summary(
                title: "Partly supported",
                detail: "System info is available for monitoring. ASIC tuning references are unavailable.",
                symbol: "checkmark.circle",
                tint: FleetTheme.accent
            )
        case (_, .supported):
            return Summary(
                title: "Partly supported",
                detail: "ASIC configuration is available. Telemetry and adaptive forms may be limited.",
                symbol: "checkmark.circle",
                tint: FleetTheme.accent
            )
        case (.unsupported, .unsupported):
            return Summary(
                title: "Not served by this firmware",
                detail: "The firmware declined both reads. Tools & firmware is still available.",
                symbol: "slash.circle",
                tint: FleetTheme.warning
            )
        default:
            return Summary(
                title: "Check incomplete",
                detail: "Run the check again for results from both reads.",
                symbol: "slash.circle",
                tint: FleetTheme.warning
            )
        }
    }

    // MARK: - Actions

    private var lastCheckFailed: Bool {
        guard !store.isDemo, let report else { return false }
        return report.infoStatus.isFailed || report.asicStatus.isFailed
    }

    private var buttonTitle: String {
        if lastCheckFailed { return "Try again" }
        return report == nil ? "Check compatibility" : "Check again"
    }

    private func rawSection(info: MinerInfo?, asic: JSONValue?) -> some View {
        compatibilityPanel {
            DisclosureGroup("Raw system info response") {
                rawText(info.map { JSONValue.object($0.raw) })
            }
            .accessibilityIdentifier("compatibility.rawInfo")
            Divider().overlay(FleetTheme.separator)
            DisclosureGroup("Raw ASIC response") {
                rawText(asic)
            }
            .accessibilityIdentifier("compatibility.rawAsic")
        }
    }

    @ViewBuilder
    private func rawText(_ value: JSONValue?) -> some View {
        if let value, let text = try? value.prettyPrinted() {
            VStack(alignment: .leading, spacing: 8) {
                Text("Raw responses may contain private network information or credentials.")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                Text(text)
                    .fleetFont(.caption, design: .monospaced)
                    .textSelection(.enabled)
            }
            .padding(.top, 8)
        } else {
            Text(
                store.isDemo
                    ? "The demo sample does not include this response." : "Nothing was returned for this read."
            )
            .fleetFont(.caption)
            .foregroundStyle(FleetTheme.secondary)
            .padding(.top, 8)
        }
    }

    private var footerSection: some View {
        compatibilityPanel {
            DisclosureGroup("How compatibility works") {
                Text(
                    "Each manual check sends two read-only requests, GET /api/system/info and GET /api/system/asic. "
                        + "The results describe those two reads. Settings and tuning changes still require review "
                        + "and APPLY confirmation."
                )
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
                .padding(.top, 8)
            }
        }
    }
}

#Preview("Compatibility · demo") {
    let store = FleetStore(defaults: UserDefaults(suiteName: "app.hashfleet.compatibility-preview")!)
    store.loadDemo()
    return NavigationStack {
        MinerCompatibilityView(device: store.devices[0], store: store)
    }
}

/// Shared, presentation-only helpers so the settings screens describe capabilities with the same
/// vocabulary as this page. Nothing here infers support from a model name.
enum MinerCapabilityPresentation {
    static let notReported = "Not reported"

    /// Returns a count only when firmware reports it or its built-in board version
    /// is in the audited device matrix. Temperature keys and ASIC model strings are
    /// not evidence of chip count: `temp2` is emitted even without a second reading,
    /// and BM1370 boards can have one, two, or six ASICs.
    static func asicCount(info: MinerInfo?) -> Int? {
        if let count = info?.raw["asicCount"]?.intValue, count > 0 {
            return count
        }
        if let reported = text(info?.raw["asicCount"]).flatMap(Int.init), reported > 0 {
            return reported
        }
        guard let board = boardVersion(info: info, asic: nil)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !board.isEmpty else {
            return nil
        }
        return boardASICCounts[board]
    }

    static func asicDescriptor(info: MinerInfo?) -> String? {
        let model = asicModel(info: info, asic: nil)
        return asicCount(info: info).map { "\($0)× \(model ?? "ASIC")" } ?? model
    }

    private static let boardASICCounts: [String: Int] = [
        "2.2": 1, "102": 1,
        "0.11": 1, "201": 1, "202": 1, "203": 1, "204": 1, "205": 1, "207": 1,
        "302": 6, "303": 6,
        "400": 1, "401": 1, "402": 1, "403": 1,
        "600": 1, "601": 1, "602": 1, "603": 1,
        "650": 2, "801": 2, "1300": 6, "1201": 2,
        "701": 6, "702": 6
    ]

    static func asicModel(info: MinerInfo?, asic: JSONValue?) -> String? {
        text(info?.raw["ASICModel"]) ?? text(info?.raw["asicModel"])
            ?? text(asic?["ASICModel"]) ?? text(asic?["asicModel"])
    }

    static func boardVersion(info: MinerInfo?, asic: JSONValue?) -> String? {
        text(info?.raw["boardVersion"]) ?? text(asic?["boardVersion"])
    }

    static func firmwareVersion(info: MinerInfo?) -> String? {
        text(info?.raw["version"]) ?? text(info?.raw["firmwareVersion"])
    }

    static func axeOSVersion(info: MinerInfo?) -> String? {
        text(info?.raw["axeOSVersion"])
    }

    static func hostname(info: MinerInfo?) -> String? {
        text(info?.raw["hostname"]) ?? text(info?.raw["fullHostname"])
    }

    /// A trimmed, non-empty reported string, or `nil` when the device did not report one.
    /// Numbers are accepted because some firmware sends versions and identifiers unquoted.
    static func text(_ value: JSONValue?) -> String? {
        guard let value else { return nil }
        switch value {
        case .string(let raw):
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        case .number, .integer, .unsignedInteger:
            return value.stringValue
        default:
            return nil
        }
    }

    /// Wording for a form field the current telemetry does not include. Never says "unsupported":
    /// a missing field can mean older firmware, a partial payload or simply no recent read.
    static func missingFieldNote(_ label: String, key: String) -> String {
        "This miner did not report \(label) (\(key)), so there is no current value to start from. " +
            "That is not proof the firmware rejects it. Enter a value if you know this device accepts it, " +
            "and review the exact change before sending."
    }
}
