#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

/// Wide-window arrangement for the dashboard (iPad and the iPad app on a Mac). Phones keep the
/// existing single column because their width never reaches the two-column threshold.
extension DashboardView {
    #if !HASHFLEET_DESKTOP_ADAPTER
    func fleetMenu(onRefresh: @escaping () -> Void) -> some View {
        FleetPageNavigationStack {
            FleetSidebarView(
                selection: Binding(
                    get: { nil },
                    set: { if let destination = $0 { selectFleetMenuDestination(destination) } }
                ),
                store: store,
                insights: insights,
                showingAddMiner: Binding(
                    get: { false },
                    set: { if $0 { routeToDashboardPage(.addMiner) } }
                ),
                onRefresh: onRefresh,
                showsAsMenu: true
            )
            .navigationTitle("Fleet Menu")
            .navigationBarTitleDisplayMode(.inline)
            .fleetPerformanceScreen("Fleet Menu")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { showingSideMenu = false }
                        .accessibilityIdentifier("fleetMenu.done")
                }
            }
        }
        .fleetPageSheet()
    }

    private func selectFleetMenuDestination(_ destination: FleetSidebarDestination) {
        switch destination {
        case .overview: routeToDashboardPage(.overview)
        case .miner(let id): routeToDashboardPage(.miner(id))
        case .network: routeToDashboardPage(.network)
        case .energy: routeToDashboardPage(.energy)
        case .achievements: routeToDashboardPage(.achievements)
        case .reports: routeToDashboardPage(.reports)
        case .backup: routeToDashboardPage(.backup)
        case .monitoring, .preferences: routeToDashboardPage(.settings)
        case .about: routeToDashboardPage(.about)
        case .support: routeToDashboardPage(.support)
        }
    }
    #endif

    func isWideDashboard(_ viewportWidth: CGFloat) -> Bool {
        FleetLayout.usesTwoColumns(
            width: FleetLayout.dashboardAvailableWidth(for: viewportWidth),
            regularSizeClass: !usesCompactHorizontalLayout
        ) && !overviewUsesLargeText
    }

    /// Places two related cards side by side on wide windows, stacked otherwise.
    @ViewBuilder
    func dashboardPair<Leading: View, Trailing: View>(
        wide: Bool,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        let leadingView = leading()
        let trailingView = trailing()
        DesktopOverviewAxis(stacked: !wide, rowSpacing: 14, rowAlignment: .top) {
            leadingView.frame(maxWidth: .infinity, alignment: .topLeading)
            trailingView.frame(maxWidth: .infinity, alignment: .topLeading)
        }
        #else
        if wide && FleetLayout.isMac {
            FleetMinerDetailGrid(maximumColumns: 2, minimumColumnWidth: 320, spacing: 14) {
                leading()
                trailing()
            }
        } else if wide {
            HStack(alignment: .top, spacing: 14) {
                leading().frame(maxWidth: .infinity, alignment: .top)
                trailing().frame(maxWidth: .infinity, alignment: .top)
            }
        } else {
            leading()
            trailing()
        }
        #endif
    }
}
