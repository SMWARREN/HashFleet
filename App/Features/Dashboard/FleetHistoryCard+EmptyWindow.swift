#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

extension FleetHistoryCard {
    func emptyWindow(for window: HistoryWindow) -> some View {
        let missingAlignment = isFleetView && !minerSeries(for: window).isEmpty
        let guidance = missingAlignment
            ? "A fleet total needs a reading from each miner within 30 seconds."
            : (window == .daily
               ? "Hashrate history appears as connected miners report readings."
               : "Longer ranges use telemetry saved on this device.")
        #if HASHFLEET_DESKTOP_ADAPTER
        return FleetHorizontalFit {
            HStack(spacing: 14) { desktopEmptyWindowContent(missingAlignment, guidance: guidance, window: window) }
        } fallback: {
            VStack(alignment: .leading, spacing: 10) {
                desktopEmptyWindowContent(missingAlignment, guidance: guidance, window: window)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
        .fleetOverviewInk(chartInk)
        .fleetCard(padding: 12, fill: FleetTheme.raised, border: chartAccent.opacity(0.18), cornerRadius: 12)
        .desktopSidebarText(id: "dashboard.historyEmpty")
        #else
        let layout = FleetLayout.isMac && !dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(alignment: .center, spacing: 14))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
        let buttonStyle = FleetPrimaryButtonStyle(tone: .secondary, size: .compact,
                                                  fullWidth: !FleetLayout.isMac || dynamicTypeSize.isAccessibilitySize)
        return layout {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: missingAlignment ? "square.stack.3d.up" : "chart.xyaxis.line")
                    .fleetFont(.headline, weight: .semibold)
                    .fleetOverviewInk(chartAccent)
                    .frame(width: 38, height: 38)
                    .background(chartAccent.opacity(0.11), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(missingAlignment ? "No complete fleet samples in this window." : "No readings in this time window yet.")
                        .fleetFont(.subheadline, weight: .semibold)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("dashboard.historyEmpty.title")
                    Text(guidance)
                        .fleetFont(.caption)
                        .fleetOverviewInk(chartSecondary)
                        .accessibilityIdentifier("dashboard.historyEmpty.guidance")
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if missingAlignment {
                Button("View individual miners", systemImage: "cpu") { displayMode = .miners }
                    .buttonStyle(buttonStyle)
                    .accessibilityIdentifier("dashboard.historyEmpty.individual")
            } else if window != .daily {
                Button("Return to recent range", systemImage: "clock.arrow.circlepath") {
                    normalizeRecentRange()
                    selectedWindow = .daily
                    showsHistoryControls = false
                }
                .buttonStyle(buttonStyle)
                .accessibilityIdentifier("dashboard.historyEmpty.recent")
            }
        }
        .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
        .fleetOverviewInk(chartInk)
        .fleetCard(padding: 12, fill: FleetTheme.raised, border: chartAccent.opacity(0.18), cornerRadius: 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard.historyEmpty")
        #endif
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    @ViewBuilder private func desktopEmptyWindowContent(
        _ missingAlignment: Bool, guidance: String, window: HistoryWindow
    ) -> some View {
        HStack(alignment: .top, spacing: 10) {
            DesktopFleetHistoryGlyph(kind: missingAlignment ? .stack : .trend, tint: chartAccent, size: 20)
                .frame(width: 38, height: 38)
                .background { RoundedRectangle(cornerRadius: 10).fill(chartAccent.opacity(0.11)) }
            VStack(alignment: .leading, spacing: 4) {
                Text(missingAlignment ? "No complete fleet samples in this window." : "No readings in this time window yet.")
                    .fleetFont(.subheadline, weight: .semibold)
                    .desktopSidebarText(id: "dashboard.historyEmpty.title", isHeading: true)
                Text(guidance).desktopTextAccessibility(id: "dashboard.historyEmpty.guidance")
                    .fleetFont(.caption).fleetOverviewInk(chartSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if missingAlignment {
            Button("View individual miners") { displayMode = .miners }
                .desktopSidebarControl("View individual miners", id: "dashboard.historyEmpty.individual")
        } else if window != .daily {
            Button("Return to recent range") {
                normalizeRecentRange()
                selectedWindow = .daily
                showsHistoryControls = false
            }
            .desktopSidebarControl("Return to recent range", id: "dashboard.historyEmpty.recent")
        }
    }
    #endif
}
