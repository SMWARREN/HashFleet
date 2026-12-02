import SwiftUI

struct FleetWelcomeHardwareGuide: View {
    let addMiner: () -> Void

    @State private var isExpanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize

    private var usesStepColumns: Bool { FleetLayout.isMac && !textSize.isAccessibilitySize }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20)
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggleGuide) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Start with your local hardware")
                            .fleetFont(.headline, weight: .bold)
                            .foregroundStyle(FleetTheme.ink)
                        Text("One miner to start. Room to grow.")
                            .fleetFont(.subheadline)
                            .foregroundStyle(FleetTheme.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .fleetFont(.subheadline, weight: .semibold)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? Text("Expanded") : Text("Collapsed"))
            .accessibilityIdentifier("onboarding.hardwareGuide")

            if isExpanded {
                expandedGuide
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FleetTheme.surface, in: shape)
        .overlay {
            shape.strokeBorder(isExpanded ? FleetTheme.accent.opacity(0.32) : FleetTheme.ink.opacity(0.12))
                .allowsHitTesting(false)
        }
    }

    private var expandedGuide: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider().accessibilityHidden(true)
            FleetMinerDetailGrid(maximumColumns: usesStepColumns ? 3 : 1, minimumColumnWidth: 172, spacing: 8) {
                step("Connect to the same local network",
                     detail: FleetDeviceCopy.current.onboardingNetworkDetail,
                     symbol: "wifi", identifier: "network")
                step("Find your miner",
                     detail: "Scan on Wi-Fi or enter its IP address or .local hostname.",
                     symbol: "link", identifier: "address")
                step("Start monitoring",
                     detail: "Open the miner to see its hashrate, temperature, and status.",
                     symbol: "waveform.path", identifier: "monitor")
            }
            Button("Add a miner", systemImage: "plus", action: addMiner)
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact,
                                                    fullWidth: !usesStepColumns))
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("onboarding.hardwareGuide.addMiner")
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
    }

    private func toggleGuide() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
            isExpanded.toggle()
        }
    }

    private func step(_ title: String, detail: String, symbol: String, identifier: String) -> some View {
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
    }
}
