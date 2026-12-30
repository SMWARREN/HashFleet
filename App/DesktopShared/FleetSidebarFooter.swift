#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

/// The persistent production sidebar footer, given a read-only projection of FleetStore.
struct FleetSidebarFooter: View {
    let onlineCount: Int
    let visibleMinerCount: Int
    let isDemo: Bool
    let totalHashrate: Double
    #if HASHFLEET_DESKTOP_ADAPTER
    var onRefresh: @MainActor @Sendable () -> Void
    #else
    var onRefresh: () -> Void
    #endif
    var showsAsMenu = false

    static let refreshTitle = "Refresh fleet"
    static let refreshID = "sidebar.refresh"

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(onlineCount > 0 ? FleetTheme.positive : FleetTheme.warning)
                            .frame(width: 6, height: 6)
                        Text(isDemo ? "Demo Fleet" : "\(onlineCount)/\(visibleMinerCount) Online")
                            .fleetFont(showsAsMenu ? .caption : .caption2, weight: .medium)
                            .fleetSidebarForeground(FleetTheme.secondary)
                    }

                    if totalHashrate > 0 {
                        rateReading
                            .font(FleetTheme.mono(showsAsMenu ? 14 : 12).weight(.bold))
                            .fleetSidebarForeground(FleetTheme.ink)
                    }
                }

                Spacer()

                Button {
                    onRefresh()
                } label: {
                    #if HASHFLEET_DESKTOP_ADAPTER
                    DesktopRefreshGlyph()
                        .stroke(FleetTheme.ink, style: .init(width: 1.35, cap: .round, join: .round))
                        .frame(width: 12, height: 12)
                        .frame(width: 28, height: 28)
                        .background { Circle().fill(FleetTheme.surface) }
                        .frame(minWidth: showsAsMenu ? 44 : 28, minHeight: showsAsMenu ? 44 : 28)
                    #else
                    Image(systemName: "arrow.clockwise")
                        .fleetFont(.caption, weight: .semibold)
                        .foregroundStyle(FleetTheme.ink)
                        .frame(width: 28, height: 28)
                        .background(FleetTheme.surface, in: Circle())
                        .frame(minWidth: showsAsMenu ? 44 : 28, minHeight: showsAsMenu ? 44 : 28)
                        .contentShape(Rectangle())
                    #endif
                }
                #if HASHFLEET_DESKTOP_ADAPTER
                .desktopRefreshAccessibility(title: Self.refreshTitle, id: Self.refreshID)
                .buttonStyle(.plain)
                #else
                .buttonStyle(.plain)
                .accessibilityLabel(Self.refreshTitle)
                .accessibilityIdentifier(Self.refreshID)
                .help("Refresh fleet (⌘R)")
                #endif
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background {
            #if HASHFLEET_DESKTOP_ADAPTER
            Rectangle().fill(FleetTheme.surface)
            #else
            FleetTheme.surface
                .ignoresSafeArea(.container, edges: .bottom)
            #endif
        }
        .overlay(alignment: .top) {
            Rectangle()
                .fill(FleetTheme.separator)
                .frame(height: 1)
        }
        #if !HASHFLEET_DESKTOP_ADAPTER
        .shadow(color: Color.black.opacity(0.12), radius: 8, y: -2)
        #endif
    }

    private var rateReading: some View {
        let text = FleetFormat.hashrateWithUnit(totalHashrate)
        #if HASHFLEET_DESKTOP_ADAPTER
        return DesktopReadingText(text: text, identifier: "sidebar.fleetHashrate")
        #else
        return Text(text)
        #endif
    }
}
