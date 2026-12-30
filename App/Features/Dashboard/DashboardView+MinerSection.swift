#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

extension DashboardView {
    @ViewBuilder
    func minersSection(viewportWidth: CGFloat) -> some View {
        let listSummary = dashboardListSummary
        let availableWidth = max(0, viewportWidth - (FleetLayout.pagePadding * 2))
        let preferredColumns = FleetLayout.isMac
            ? FleetLayout.macDashboardCardColumns(for: availableWidth, preferred: macMinerColumns)
            : FleetLayout.dashboardCardColumns(for: viewportWidth, regularSizeClass: !usesCompactHorizontalLayout)
        let columns = overviewUsesLargeText ? 1 : preferredColumns
        VStack(alignment: .leading, spacing: usesNumberFirstOverview ? 4 : 10) {
            minerSectionHeader(listSummary: listSummary, availableWidth: availableWidth, columns: columns)
            if filteredDevices.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    #if HASHFLEET_DESKTOP_ADAPTER
                    FleetOverviewGlyph(kind: searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .add : .find,
                                       tint: FleetTheme.accent, size: 20)
                    #else
                    Image(systemName: searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? "plus.circle"
                        : "magnifyingglass")
                        .fleetFont(.title3, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                        .accessibilityHidden(true)
                    #endif
                    Text(FleetDashboardListSummary.emptySearchTitle(for: searchText))
                        .fleetFont(.headline)
                    Text(FleetDashboardListSummary.emptySearchMessage(for: searchText))
                        .fleetFont(.subheadline)
                        .fleetOverviewInk(FleetTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .fleetCard(padding: 18, fill: FleetTheme.surface)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .accessibilityElement(children: .combine)
                #endif
                .fleetOverviewID("dashboard.minerSearchEmpty")
            }
            minerCardsContainer(
                columns: columns,
                devices: filteredDevices
            )
            #if !HASHFLEET_DESKTOP_ADAPTER
            .animation(
                reduceMotion ? nil : .easeOut(duration: 0.24),
                value: filteredDevices.map { $0.id }
            )
            #endif
        }
    }

    @ViewBuilder
    private func minerSectionHeader(
        listSummary: FleetDashboardListSummary,
        availableWidth: CGFloat,
        columns: Int
    ) -> some View {
        let sampleCount = usesNumberFirstOverview && store.isDemo && searchText.isEmpty
            ? "\(store.visibleDevices.count) sample miners" : nil
        #if HASHFLEET_DESKTOP_ADAPTER
        // A single-column card layout does not imply a narrow section heading.
        let stackCommands = overviewUsesLargeText && (availableWidth < 600 || !usesDemoDashboardPresentation || !searchText.isEmpty)
        DesktopOverviewAxis(stacked: stackCommands, rowSpacing: usesNumberFirstOverview ? 8 : 12,
                            rowAlignment: usesNumberFirstOverview ? .center : .top) {
            minerSectionHeading(listSummary: listSummary, sampleCount: sampleCount)
            if !stackCommands { Spacer(minLength: 8) }
            if dashboardMode == .essentials && !store.isDemo {
                Button("Add miner", action: requestAddMiner)
                    .desktopSidebarControl("Add miner", id: "dashboard.essentialsAddMiner")
                    .frame(minHeight: 44)
            }
            minerSectionControls(availableWidth: availableWidth, columns: columns)
        }
        #else
        let layout =
            overviewTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: usesNumberFirstOverview ? .center : .top,
                                    spacing: usesNumberFirstOverview ? 8 : 12))
        layout {
            minerSectionHeading(listSummary: listSummary, sampleCount: sampleCount)
            if !overviewTypeSize.isAccessibilitySize {
                Spacer(minLength: 8)
            }
            if dashboardMode == .essentials && !store.isDemo {
                Button {
                    showingAddMiner = true
                } label: {
                    Label("Add miner", systemImage: "plus")
                        .fleetFont(.subheadline, weight: .semibold)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(FleetTheme.accent)
                .accessibilityIdentifier("dashboard.essentialsAddMiner")
            }
            minerSectionControls(availableWidth: availableWidth, columns: columns)
        }
        #endif
    }

    private func minerSectionHeading(listSummary: FleetDashboardListSummary, sampleCount: String?) -> some View {
        VStack(alignment: .leading, spacing: usesNumberFirstOverview ? 2 : 4) {
            Text(usesDemoDashboardPresentation ? "Sample miners" : "Your miners")
                .fleetOverviewID("dashboard.minerSectionTitle", heading: true)
                .fleetFont(usesNumberFirstOverview ? .headline : .title3, weight: .semibold)
            if !usesDemoDashboardPresentation || !searchText.isEmpty {
                Text(sampleCount ?? listSummary.subtitle)
                    #if HASHFLEET_DESKTOP_ADAPTER
                    .desktopTextAccessibility(id: "dashboard.minerSectionSubtitle", spokenText: sampleCount ?? listSummary.accessibilityLabel)
                    #else
                    .accessibilityLabel(sampleCount ?? listSummary.accessibilityLabel)
                    #endif
                    .fleetFont(usesNumberFirstOverview ? .footnote : .subheadline)
                    .fleetOverviewInk(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Keep the control menus behind a stable type-erasure boundary on physical iOS 26.6.
    ///
    /// The nested menu labels and state-dependent branches otherwise become part of the
    /// already-large generic type produced by `minersSection`. On the affected device,
    /// Swift metadata resolution recurses through that type tree until the main-thread
    /// stack guard is hit during the first dashboard render.
    private func minerSectionControls(availableWidth: CGFloat, columns: Int) -> AnyView {
        AnyView(HStack(alignment: .center, spacing: 8) {
            minerDisplayButton
            if FleetLayout.isMac {
                #if HASHFLEET_DESKTOP_ADAPTER && os(Windows)
                DesktopMinerColumnPicker(fittingColumns: FleetLayout.macDashboardCardColumns(for: availableWidth, preferred: 0),
                                         columns: columns, preferred: $macMinerColumns)
                #elseif HASHFLEET_DESKTOP_ADAPTER
                Menu("Columns") {
                    Button(macMinerColumns == 0 ? "Automatic (selected)" : "Automatic") { macMinerColumns = 0 }
                    let fitting = FleetLayout.macDashboardCardColumns(for: availableWidth, preferred: 0)
                    ForEach(1...max(1, fitting), id: \.self) { limit in
                        Button("\(limit) \(limit == 1 ? "column" : "columns")" + (macMinerColumns == limit ? " (selected)" : "")) {
                            macMinerColumns = limit
                        }
                    }
                }
                #else
                FleetMacColumnPicker(scope: .dashboard,
                                     fittingColumns: FleetLayout.macDashboardCardColumns(for: availableWidth, preferred: 0),
                                     columns: columns, preferred: $macMinerColumns)
                #endif
            }

            if !store.visibleDevices.isEmpty {
                #if HASHFLEET_DESKTOP_ADAPTER
                Button(action: openDesktopMinerActions) {
                    FleetOverviewGlyph(kind: .more)
                        .frame(width: 34, height: 18)
                        .background { Capsule().fill(FleetTheme.raised) }
                        .frame(minWidth: 48, minHeight: 48)
                }
                .desktopSidebarControl("Miner actions", id: "dashboard.minerActions")
                .buttonStyle(.plain)
                #else
                Button {
                    showingMinerActions = true
                } label: {
                    Image(systemName: "ellipsis")
                        .fleetFont(.caption, weight: .semibold)
                        .foregroundStyle(FleetTheme.ink)
                        .fleetPillPadding()
                        .background(FleetTheme.raised, in: Capsule())
                        .frame(minWidth: 48, minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Miner actions")
                .accessibilityIdentifier("dashboard.minerActions")
                #endif
            }
        })
    }
}
