#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

/// Section order and visibility for the real Fleet sidebar. The host owns its existing data,
/// selection, and commands. No renderer gets to reorder or synthesize rows.
struct FleetSidebarSections<
    SectionHeading: View, Overview: View, MinerHeading: View, Search: View, MinerRow: View,
    Empty: View, NoMatches: View, FixedRow: View, MoreTools: View
>: View {
    let visibleMinerCount: Int
    let results: [MinerDevice]
    let isEssentials: Bool
    let showsMoreTools: Bool
    let showsAsMenu: Bool
    @ViewBuilder let heading: (String) -> SectionHeading
    @ViewBuilder let overview: () -> Overview
    @ViewBuilder let minerHeading: (String) -> MinerHeading
    @ViewBuilder let search: () -> Search
    @ViewBuilder let minerRow: (MinerDevice) -> MinerRow
    @ViewBuilder let empty: () -> Empty
    @ViewBuilder let noMatches: () -> NoMatches
    @ViewBuilder let fixedRow: (FleetSidebarDestination) -> FixedRow
    @ViewBuilder let moreTools: () -> MoreTools

    var body: some View {
        section {
            overview()
        } header: {
            if !showsAsMenu { heading("Fleet") }
        }

        section {
            #if HASHFLEET_DESKTOP_ADAPTER
            minerHeading(minersTitle)
            #elseif os(macOS)
            // Keep Add a real button. Native outline headers flatten interactive children.
            minerHeading(minersTitle)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            #else
            if showsAsMenu { minerHeading(minersTitle) }
            #endif
            if showsAsMenu && visibleMinerCount > 1 { search() }
            ForEach(results, id: \.id) { device in
                minerRow(device)
            }
            if results.isEmpty {
                if visibleMinerCount == 0 { empty() } else { noMatches() }
            }
        } header: {
            #if !HASHFLEET_DESKTOP_ADAPTER && os(iOS)
            if !showsAsMenu { minerHeading(minersTitle) }
            #endif
        }

        if isEssentials {
            section {
                fixedRow(.monitoring)
                moreTools()
            } header: {
                if showsAsMenu { heading("Tools") }
            }
        }
        if !isEssentials || showsMoreTools {
            section {
                ForEach(FleetSidebarNavigation.analytics, id: \.id) { destination in
                    fixedRow(destination)
                }
            } header: {
                heading("Analytics & Insights")
            }

            section {
                ForEach(FleetSidebarNavigation.management(isEssentials: isEssentials), id: \.id) { destination in
                    fixedRow(destination)
                }
            } header: {
                heading("Management")
            }
        }
    }

    private var minersTitle: String { "Miners (\(visibleMinerCount))" }

    private func section<Content: View, Header: View>(
        @ViewBuilder content: () -> Content,
        @ViewBuilder header: () -> Header
    ) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopSidebarSection(content: content(), header: header())
        #else
        Section(content: content, header: header)
        #endif
    }
}
