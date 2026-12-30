#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif

struct FleetSoloOddsAssumptionsSheet: View {
    let window: SoloOddsWindow
    let isDemo: Bool
    #if !HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    #endif

    private struct Assumption: Identifiable {
        let id: String
        let title: String
        let symbol: String
        let detail: String
    }

    private static let rateAssumptions: [Assumption] = [
        .init(id: "chance", title: "Chance of a block", symbol: "percent",
              detail: "The chance of finding at least one block assumes continuous mining at steady hashrate and difficulty. Each hash is independent of earlier shares."),
        .init(id: "hashrate", title: "Hashrate used", symbol: "cpu",
              detail: "Each active coin uses its miners’ combined hashrate. Other coins use the fresh fleet rate in separate scenarios. "
              + "Pool rotation changes how long you mine each coin.")
    ]

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopScrollableSheet(id: "soloAssumptions", height: 470,
                               scrollLabel: "Solo odds assumptions", expandsToFitText: true) {
            sheetContent
        }
        #else
        ScrollView { sheetContent.fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth) }
        .fleetOverviewInk(FleetTheme.ink)
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 640, height: 438, startsCompactOnPhone: true, compactPhoneHeight: 575)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .fleetOverviewID("soloAssumptions.sheet")
        #endif
    }

    private var sheetContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopAdaptiveGrid(Self.rateAssumptions, minimumWidth: 254, columnSpacing: 12,
                                rowSpacing: 12, maximumColumns: 2) { item in
                assumption(item)
            }
            #else
            FleetMinerDetailGrid(maximumColumns: FleetLayout.isMac && !textSize.isAccessibilitySize ? 2 : 1,
                                 minimumColumnWidth: 254, spacing: 12) {
                ForEach(Self.rateAssumptions) { item in assumption(item) }
            }
            #endif
            assumption(.init(id: "reward", title: "Block reward & value", symbol: "cube",
                             detail: "Block reward is the base subsidy before network allocations, excluding transaction fees. The estimated USD value uses a recent coin price. "
                             + "Actual earnings depend on finding a block, pool terms, and costs."))

            #if !HASHFLEET_DESKTOP_ADAPTER
            Button("Done") { dismiss() }
                .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: !FleetLayout.isMac))
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("soloAssumptions.done")
                .frame(maxWidth: .infinity, alignment: .trailing)
            #endif
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            #if HASHFLEET_DESKTOP_ADAPTER
            FleetOverviewGlyph(kind: .network, tint: FleetTheme.accent, size: 24)
                .frame(width: 44, height: 44)
            #else
            if !textSize.isAccessibilitySize {
                Image(systemName: "chart.bar.xaxis")
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
                    .accessibilityHidden(true)
            }
            #endif
            VStack(alignment: .leading, spacing: 4) {
                Text("Solo odds assumptions")
                    .fleetFont(.title2, weight: .bold)
                    .fleetOverviewID("soloAssumptions.title", heading: true)
                Text("\(window.title) scenario")
                    .fleetFont(.subheadline, weight: .semibold)
                    .fleetOverviewInk(FleetTheme.accent)
                    .fleetOverviewID("soloAssumptions.period")
                if isDemo {
                    Text("Sample fleet readings and prices")
                        .fleetFont(.caption)
                        .fleetOverviewInk(FleetTheme.secondary)
                        .fleetOverviewID("soloAssumptions.demo")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .fleetCard(padding: 15, border: FleetWelcomeLighting.amber.opacity(0.30), cornerRadius: 20)
        #else
        .padding(15)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(RoundedRectangle(cornerRadius: 20)) }
        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
        #endif
    }

    private func assumption(_ item: Assumption) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            #if HASHFLEET_DESKTOP_ADAPTER
            Text(item.title).fleetFont(.headline).fleetOverviewID("soloAssumptions.\(item.id).title", heading: true)
            #else
            Label {
                Text(item.title)
            } icon: {
                Image(systemName: item.symbol)
                    .foregroundStyle(FleetTheme.accent)
                    .accessibilityHidden(true)
            }
            .fleetFont(.headline)
            .accessibilityAddTraits(.isHeader)
            #endif

            Text(item.detail)
                .fleetFont(.subheadline)
                .fleetOverviewInk(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .fleetOverviewID("soloAssumptions.\(item.id)")
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .frame(maxWidth: .infinity, alignment: .topLeading)
        #else
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        #endif
        .fleetCard(padding: 13, border: FleetTheme.separator, cornerRadius: 16)
    }
}
