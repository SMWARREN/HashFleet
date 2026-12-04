import SwiftUI

struct FleetSoloOddsAssumptionsSheet: View {
    let window: SoloOddsWindow
    let isDemo: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                FleetMinerDetailGrid(maximumColumns: FleetLayout.isMac && !textSize.isAccessibilitySize ? 2 : 1,
                                     minimumColumnWidth: 254, spacing: 12) {
                    assumption("Chance of a block", symbol: "percent", identifier: "chance",
                               detail: "The chance of finding at least one block assumes continuous mining at steady hashrate and difficulty. Each hash is independent of earlier shares.")
                    assumption("Hashrate used", symbol: "cpu", identifier: "hashrate",
                               detail: "Each active coin uses its miners’ combined hashrate. Other coins use the fresh fleet rate in separate scenarios. "
                               + "Pool rotation changes how long you mine each coin.")
                }
                assumption("Block reward & value", symbol: "cube", identifier: "reward",
                           detail: "Block reward is the base subsidy before network allocations, excluding transaction fees. The estimated USD value uses a recent coin price. "
                           + "Actual earnings depend on finding a block, pool terms, and costs.")

                Button("Done") { dismiss() }
                    .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: !FleetLayout.isMac))
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("soloAssumptions.done")
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .foregroundStyle(FleetTheme.ink)
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 640, height: 438, startsCompactOnPhone: true, compactPhoneHeight: 575)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityIdentifier("soloAssumptions.sheet")
    }

    private var header: some View {
        let shape = RoundedRectangle(cornerRadius: 20)
        return HStack(alignment: .top, spacing: 12) {
            if !textSize.isAccessibilitySize {
                Image(systemName: "chart.bar.xaxis")
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Solo odds assumptions")
                    .fleetFont(.title2, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("soloAssumptions.title")
                Text("\(window.title) scenario")
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .accessibilityIdentifier("soloAssumptions.period")
                if isDemo {
                    Text("Sample fleet readings and prices")
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityIdentifier("soloAssumptions.demo")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(15)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private func assumption(_ title: String, symbol: String, identifier: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol)
                    .foregroundStyle(FleetTheme.accent)
                    .accessibilityHidden(true)
            }
            .fleetFont(.headline)
            .accessibilityAddTraits(.isHeader)

            Text(detail)
                .fleetFont(.subheadline)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("soloAssumptions.\(identifier)")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: 13, border: FleetTheme.separator, cornerRadius: 16)
    }
}
