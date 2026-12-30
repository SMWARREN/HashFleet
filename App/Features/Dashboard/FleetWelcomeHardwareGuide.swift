#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif

struct FleetWelcomeHardwareGuide: View {
    #if HASHFLEET_DESKTOP_ADAPTER
    let addMiner: @MainActor @Sendable () -> Void
    #else
    let addMiner: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    private var usesStepColumns: Bool { FleetLayout.isMac && !textSize.isAccessibilitySize }
    #endif
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggleGuide) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Start with your local hardware")
                            .fleetFont(.headline, weight: .bold)
                            .fleetOverviewInk(FleetTheme.ink)
                        Text("One miner to start. Room to grow.")
                            .fleetFont(.subheadline)
                            .fleetOverviewInk(FleetTheme.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    #if HASHFLEET_DESKTOP_ADAPTER
                    FleetOverviewGlyph(kind: isExpanded ? .up : .down, tint: FleetTheme.secondary)
                    #else
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .fleetFont(.subheadline, weight: .semibold)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityHidden(true)
                    #endif
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .frame(minHeight: 44)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .contentShape(Rectangle())
                #endif
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            .desktopSidebarControl("Start with your local hardware", id: "onboarding.hardwareGuide",
                                   status: isExpanded ? "Expanded" : "Collapsed")
            #endif
            .buttonStyle(.plain)
            #if !HASHFLEET_DESKTOP_ADAPTER
            .accessibilityValue(isExpanded ? Text("Expanded") : Text("Collapsed"))
            .accessibilityIdentifier("onboarding.hardwareGuide")
            #endif

            if isExpanded {
                expandedGuide
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        #if HASHFLEET_DESKTOP_ADAPTER
        .fleetCard(padding: 0, fill: FleetTheme.surface,
                   border: isExpanded ? FleetTheme.accent.opacity(0.32) : FleetTheme.ink.opacity(0.12), cornerRadius: 20)
        #else
        .background(FleetTheme.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20).strokeBorder(isExpanded ? FleetTheme.accent.opacity(0.32) : FleetTheme.ink.opacity(0.12))
                .allowsHitTesting(false)
        }
        #endif
    }

    private var expandedGuide: some View {
        VStack(alignment: .leading, spacing: 10) {
            #if HASHFLEET_DESKTOP_ADAPTER
            Rectangle().fill(FleetTheme.separator).frame(height: 1).desktopDecorativeArtwork()
            guideSteps
            Button("Add a miner", action: addMiner)
                .desktopSidebarControl("Add a miner", id: "onboarding.hardwareGuide.addMiner")
            #else
            Divider().accessibilityHidden(true)
            FleetMinerDetailGrid(maximumColumns: usesStepColumns ? 3 : 1, minimumColumnWidth: 172, spacing: 8) {
                guideSteps
            }
            Button("Add a miner", systemImage: "plus", action: addMiner)
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact,
                                                    fullWidth: !usesStepColumns))
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("onboarding.hardwareGuide.addMiner")
            #endif
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
    }

    private var guideSteps: some View {
        Group {
            step("Connect to the same local network", detail: FleetDeviceCopy.current.onboardingNetworkDetail,
                 symbol: "wifi", identifier: "network")
            step("Find your miner", detail: "Scan on Wi-Fi or enter its IP address or .local hostname.",
                 symbol: "link", identifier: "address")
            step("Start monitoring", detail: "Open the miner to see its hashrate, temperature, and status.",
                 symbol: "waveform.path", identifier: "monitor")
        }
    }

    private func toggleGuide() {
        #if HASHFLEET_DESKTOP_ADAPTER
        isExpanded.toggle()
        #else
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
            isExpanded.toggle()
        }
        #endif
    }

    private func step(_ title: String, detail: String, symbol: String, identifier: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        VStack(alignment: .leading, spacing: 4) {
            Text(title).fleetOverviewID("onboarding.hardwareGuide.step.\(identifier)", heading: true)
                .fleetFont(.subheadline, weight: .semibold)
            Text(detail).fleetFont(.footnote).foregroundColor(FleetTheme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 10, fill: FleetTheme.raised, border: FleetTheme.separator, cornerRadius: 12)
        #else
        let layout = usesStepColumns
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        return layout {
            Image(systemName: symbol)
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 34, height: 34)
                .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)
            VStack(alignment: usesStepColumns ? .center : .leading, spacing: 4) {
                Text(title).fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                Text(detail).fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .multilineTextAlignment(usesStepColumns ? .center : .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: usesStepColumns ? .infinity : nil,
               alignment: usesStepColumns ? .top : .leading)
        .fleetCard(padding: 10, fill: FleetTheme.raised, border: FleetTheme.separator, cornerRadius: 12)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("onboarding.hardwareGuide.step.\(identifier)")
        #endif
    }
}
