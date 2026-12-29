#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif

/// Shared card chrome used by Miner controls and its direct tuning editor.
struct MinerControlsCard<Content: View>: View {
    private let fillsHeight: Bool
    private let content: () -> Content

    init(fillsHeight: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.fillsHeight = fillsHeight
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            content()
        }
        .frame(maxWidth: .infinity, maxHeight: fillsHeight ? .infinity : nil, alignment: .topLeading)
        #if HASHFLEET_DESKTOP_ADAPTER
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 18)
        #else
        .padding(FleetSurfaceSpacing.cardInset)
        .background(
            LinearGradient(
                colors: [FleetTheme.surface, FleetTheme.raised.opacity(0.72)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(FleetTheme.controlBorder.opacity(0.55))
        )
        #endif
    }
}

struct MinerControlsHeader: View {
    let title: String
    let subtitle: String
    let symbol: String

    var body: some View {
        HStack(spacing: 11) {
            #if HASHFLEET_DESKTOP_ADAPTER
            FleetOverviewGlyph(kind: .controls, tint: FleetTheme.accent)
            #else
            Image(systemName: symbol).fleetFont(.title3).foregroundStyle(FleetTheme.accent)
                .accessibilityHidden(true)
            #endif
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fleetFont(.headline).fleetOverviewInk(FleetTheme.ink)
                Text(subtitle).fleetFont(.caption).fleetOverviewInk(FleetTheme.secondary)
            }
        }
    }
}
