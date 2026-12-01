import SwiftUI
import HashFleetCore

enum NumberFirstPreview {
    static let usesLivePhoneLayouts = true

    #if DEBUG && os(iOS) && targetEnvironment(simulator)
    private static let arguments = Set(ProcessInfo.processInfo.arguments)
    static let overview = arguments.isSuperset(of: ["--ui-testing", "--demo", "--ui-test-offline-demo", "--preview-number-first"])
        && !arguments.contains("--live-public-data")
    static let minerDetail = overview && arguments.contains("--preview-number-first-detail")
    static let cooling = minerDetail && arguments.contains("--preview-number-first-cooling")
    static let settingsHub = minerDetail && arguments.contains("--preview-number-first-settings-hub")
    static let tuning = minerDetail && arguments.contains("--preview-number-first-tuning")
    #else
    static let overview = false
    static let minerDetail = false
    static let cooling = false
    static let settingsHub = false
    static let tuning = false
    #endif
}

/// Demo mode presentation on the dashboard: simulated readings notice banner and sample pool icon gallery.
extension DashboardView {
    @ViewBuilder internal var demoNotice: some View {
        if usesDemoDashboardPresentation {
            demoHeader
        } else {
            compactDemoNotice
        }
    }

    private var demoHeader: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 16))
        return layout {
            VStack(alignment: .leading, spacing: 4) {
                Text("Demo fleet")
                    .fleetFont(.largeTitle, weight: .bold)
                    .tracking(-0.85)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("dashboard.demoHeading")
                Label("Simulated readings", systemImage: "sparkles")
                    .fleetFont(.subheadline, weight: .medium)
                    .foregroundStyle(FleetTheme.accent)
                    .accessibilityLabel("Demo · simulated readings")
                    .accessibilityIdentifier("dashboard.bitsy")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            exitDemoButton
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 10)
    }

    var exitDemoButton: some View {
        Button(action: store.clearDemo) {
            Label("Exit demo", systemImage: "arrow.up.right")
                .fleetFont(.footnote, weight: .semibold)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(FleetTheme.surface, in: Capsule())
                .overlay { Capsule().strokeBorder(FleetTheme.separator.opacity(0.65)) }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("dashboard.exitDemo")
    }

    private var compactDemoNotice: some View {
        let layout =
            overviewTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: usesNumberFirstOverview ? 8 : 12))
        return layout {
            VStack(alignment: .leading, spacing: 3) {
                Label("Demo · simulated readings", systemImage: "sparkles")
                    .fleetFont(usesNumberFirstOverview ? .caption : .footnote, weight: .semibold)
                if !usesNumberFirstOverview {
                    Text("No changes are sent to your hardware.")
                        .fleetFont(.footnote)
                        .foregroundStyle(FleetTheme.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("dashboard.bitsy")
            Button("Exit demo", action: store.clearDemo)
                .fleetFont(usesNumberFirstOverview ? .caption : .footnote, weight: .semibold)
                .foregroundStyle(usesNumberFirstOverview ? FleetTheme.secondary : FleetTheme.accent)
                .frame(minWidth: 48, minHeight: usesNumberFirstOverview ? 44 : 48)
                .contentShape(Rectangle())
                .accessibilityIdentifier("dashboard.exitDemo")
        }
        .foregroundStyle(FleetTheme.accent)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }

}
