import SwiftUI
import HashFleetCore

struct MinerTelemetryLoadingCard: View {
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                    .tint(FleetTheme.accent)
                    .accessibilityHidden(true)
                Text("Loading miner readings…")
                    .fleetFont(.headline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            FleetMinerDetailGrid(maximumColumns: textSize.isAccessibilitySize ? 1 : 2,
                                 minimumColumnWidth: 300, spacing: 12) {
                BitsySays(mood: .thinking, message: "Hold tight. I'm fetching this miner's readings.",
                          size: 64, usesWelcomeBubble: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .accessibilityIdentifier("detail.bitsyLoading")

                VStack(alignment: .leading, spacing: 10) {
                    FleetLoadingSkeleton(width: 150, height: 44, cornerRadius: 10, label: "Loading hashrate")
                    FleetLoadingSkeleton(height: 16, cornerRadius: 6, label: "Loading shares and uptime")
                }
                .frame(maxHeight: .infinity, alignment: .leading)
                .padding(12)
                .background(FleetTheme.raised, in: RoundedRectangle(cornerRadius: 14))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 16, border: FleetTheme.accent.opacity(0.28), cornerRadius: 20)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("detail.loading")
    }
}

struct MinerTelemetryUnavailableCard: View {
    let error: String?
    let isRefreshing: Bool
    let onRetry: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20)
        return VStack(alignment: .leading, spacing: 14) {
            heading
            Button(action: onRetry) {
                if isRefreshing {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small).accessibilityHidden(true)
                        Text("Checking readings…")
                    }
                } else {
                    Label("Retry readings", systemImage: "arrow.clockwise")
                }
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: FleetLayout.isMac ? .compact : .comfortable))
            .disabled(isRefreshing)
            .accessibilityIdentifier("detail.unavailable.retry")

            if let error {
                DisclosureGroup {
                    Text(error)
                        .fleetFont(.footnote)
                        .foregroundStyle(FleetTheme.secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                        .accessibilityIdentifier("detail.telemetryError")
                } label: {
                    Text("Connection details")
                        .fleetFont(.subheadline, weight: .medium)
                        .foregroundStyle(FleetTheme.ink)
                }
                .tint(FleetTheme.accent)
                .accessibilityIdentifier("detail.unavailable.connection")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetTheme.accent.opacity(0.24)).allowsHitTesting(false) }
    }

    private var heading: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
        return layout {
            VStack(alignment: .leading, spacing: 6) {
                Text("Readings unavailable")
                    .fleetFont(.title2, weight: .bold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("detail.unavailable.title")
                Text("Check the miner’s power and network connection, then retry.")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            BitsyView(mood: .worried, size: 76, forceReduceMotion: true)
                .allowsHitTesting(false)
        }
    }
}

#Preview("Miner detail · demo") {
    let store = FleetStore(defaults: UserDefaults(suiteName: "app.hashfleet.miner-detail-preview")!)
    store.loadDemo()
    return NavigationStack {
        MinerDetailView(device: store.devices[0], store: store)
    }
}

/// Quantizes measured detail width to the thresholds that change its arrangement, with
/// hysteresis so a width hovering at a boundary cannot flip the column count back and forth.
enum MinerDetailWidthPolicy {
    static let hysteresis: CGFloat = 16

    static func thresholds(isMac: Bool, regularSizeClass: Bool = false) -> [CGFloat] {
        let padding = FleetLayout.pagePadding * 2
        if isMac {
            return [FleetLayout.macDetailTwoColumnThreshold + padding, FleetLayout.macDetailThreeColumnThreshold + padding]
        }
        if regularSizeClass {
            return [FleetLayout.tier1Threshold + padding, FleetLayout.twoColumnThreshold]
        }
        return [FleetLayout.twoColumnThreshold]
    }

    static func settledWidth(previous: CGFloat, measured: CGFloat, isMac: Bool, regularSizeClass: Bool = false) -> CGFloat {
        guard measured.isFinite, measured >= 0 else { return previous }
        guard previous > 0 else { return measured }
        let limits = thresholds(isMac: isMac, regularSizeClass: regularSizeClass)
        func level(_ width: CGFloat) -> Int { limits.filter { width >= $0 }.count }
        let current = level(previous)
        let target = level(measured)
        if target == current { return previous }
        let cleared = target > current ? level(measured - hysteresis) : level(measured + hysteresis)
        return (target > current ? cleared > current : cleared < current) ? measured : previous
    }
}
