#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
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
    #if HASHFLEET_DESKTOP_ADAPTER
    var canRunCheck: (@MainActor @Sendable () -> Bool)? = nil
    var readClient: MinerAPIClient? = nil
    @State private var isMounted = false
    @State private var checkTask: Task<Void, Never>?
    #else
    @Environment(\.dynamicTypeSize) var dynamicTypeSize

    /// Checks are user-driven. `.task(id:)` only acts once a tap has advanced the request counter,
    /// so appearing, returning from a child screen or a state change never triggers a request.
    @State private var checkRequest = 0
    @State private var handledRequest = 0
    #endif

    private var report: MinerCapabilityReport? {
        #if HASHFLEET_DESKTOP_ADAPTER
        let current = store.capabilities.report(for: device)
        #else
        let current = store.capabilities.reports[device.id]
        #endif
        guard let report = current,
              report.infoStatus != .notChecked || report.asicStatus != .notChecked else { return nil }
        return report
    }
    private var isChecking: Bool { store.capabilities.checking.contains(device.id) }
    /// Demo mode never probes, so the sample telemetry is shown as a preview of the layout only.
    private var demoInfo: MinerInfo? { store.isDemo ? store.snapshot(for: device.id)?.info : nil }

    #if !HASHFLEET_DESKTOP_ADAPTER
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
    #endif

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                #if HASHFLEET_DESKTOP_ADAPTER
                desktopMasthead
                #else
                MinerToolMasthead(title: "Compatibility check", deviceName: device.name,
                                  symbol: "checkmark.seal", identifier: "compatibility.title")
                #endif
                summaryPanel
                if let report, !store.isDemo {
                    if !lastCheckFailed {
                        resultSection(report)
                    }
                    if report.info != nil || report.asic != nil {
                        identitySection(info: report.info, asic: report.asic)
                        #if !HASHFLEET_DESKTOP_ADAPTER
                        rawSection(info: report.info, asic: report.asic)
                        #endif
                    }
                } else if let demoInfo {
                    identitySection(info: demoInfo, asic: nil)
                    #if !HASHFLEET_DESKTOP_ADAPTER
                    rawSection(info: demoInfo, asic: nil)
                    #endif
                }
                footerSection
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .foregroundColor(FleetTheme.ink)
        .background(FleetTheme.canvas)
        .onAppear { isMounted = true }
        .onDisappear {
            isMounted = false
            checkTask?.cancel()
        }
        #else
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
        #endif
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    private var desktopMasthead: some View {
        HStack(alignment: .top, spacing: 12) {
            FleetOverviewGlyph(kind: .check, tint: FleetTheme.accent, size: 27)
            VStack(alignment: .leading, spacing: 5) {
                Text("Compatibility check").fleetOverviewID("compatibility.title", heading: true)
                    .fleetFont(.title2, weight: .bold)
                Text(device.name).fleetFont(.subheadline).foregroundColor(FleetTheme.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 15, border: FleetTheme.separator, cornerRadius: 18)
    }
    #endif

    // MARK: - Summary

    @ViewBuilder private var summaryPanel: some View {
        if lastCheckFailed, let report {
            VStack(alignment: .leading, spacing: 14) {
                summaryControls
                #if HASHFLEET_DESKTOP_ADAPTER
                Divider()
                #else
                Divider().accessibilityHidden(true)
                #endif
                resultSection(report)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fleetOverviewInk(FleetTheme.ink)
            .fleetCard(padding: 15, border: FleetTheme.warning.opacity(0.30), cornerRadius: 18)
            #if HASHFLEET_DESKTOP_ADAPTER
            .fleetOverviewID("compatibility.incomplete")
            #else
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("compatibility.incomplete")
            #endif
        } else {
            compatibilityPanel { summaryControls }
        }
    }

    private var summaryControls: some View {
        let status = summary
        #if HASHFLEET_DESKTOP_ADAPTER
        let title = isChecking ? "Checking…" : buttonTitle
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                FleetOverviewGlyph(kind: status.glyph, tint: status.tint, size: 23)
                VStack(alignment: .leading, spacing: 4) {
                    Text(status.title).fleetOverviewID("compatibility.status", heading: true).fleetFont(.headline)
                    Text(status.detail).fleetFont(.subheadline).foregroundColor(FleetTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button(title, action: startDesktopCheck)
                .desktopSidebarControl(title, id: lastCheckFailed ? "compatibility.retry" : "compatibility.check",
                                       help: "Reads system info and ASIC configuration from this miner.")
                .frame(minHeight: 44)
                .disabled(!isMounted || readClient?.device != device || canRunCheck?() != true
                    || store.isDemo || isChecking || checkTask != nil)
        }
        #else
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
        #endif
    }

    private struct Summary {
        let title: String
        let detail: String
        let symbol: String
        let tint: Color

        #if HASHFLEET_DESKTOP_ADAPTER
        var glyph: FleetOverviewGlyph.Kind {
            switch symbol {
            case "checkmark.seal.fill", "checkmark.circle": .check
            case "arrow.triangle.2.circlepath": .refreshing
            case "exclamationmark.triangle", "slash.circle": .warning
            default: .controls
            }
        }
        #endif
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
            #if HASHFLEET_DESKTOP_ADAPTER
            if canRunCheck == nil {
                return Summary(title: "Offline workspace", detail: "This workspace cannot contact miners.",
                               symbol: "lock.fill", tint: FleetTheme.secondary)
            }
            #endif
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

    #if HASHFLEET_DESKTOP_ADAPTER
    private func startDesktopCheck() {
        guard isMounted, !store.isDemo, !isChecking, checkTask == nil,
              let readClient, readClient.device == device, let canRunCheck, canRunCheck() else { return }
        checkTask = Task {
            defer { checkTask = nil }
            guard !Task.isCancelled, isMounted, !store.isDemo, canRunCheck() else { return }
            await store.capabilities.check(device: device, isDemo: false, using: readClient, whileAuthorized: canRunCheck)
        }
    }
    #else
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
    #endif

    private var readsExplanation: String {
        "Each manual check sends two read-only requests, GET /api/system/info and GET /api/system/asic. "
            + "The results describe those two reads."
    }

    private var footerSection: some View {
        compatibilityPanel {
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopDisclosure(title: "How compatibility works", identifier: "compatibility.howItWorks") {
                Text(readsExplanation + " Raw responses are not shown on Windows because they can contain credentials.")
                    .fleetFont(.footnote).foregroundColor(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            #else
            DisclosureGroup("How compatibility works") {
                Text(
                    readsExplanation + " Settings and tuning changes still require review "
                        + "and APPLY confirmation."
                )
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
                .padding(.top, 8)
            }
            #endif
        }
    }
}

#if !HASHFLEET_DESKTOP_ADAPTER
#Preview("Compatibility · demo") {
    let store = FleetStore(defaults: UserDefaults(suiteName: "app.hashfleet.compatibility-preview")!)
    store.loadDemo()
    return NavigationStack {
        MinerCompatibilityView(device: store.devices[0], store: store)
    }
}
#endif
