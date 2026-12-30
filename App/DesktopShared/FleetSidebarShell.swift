#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif

/// The list can scroll independently of the production sidebar's footer.
struct FleetSidebarShell<Content: View, Footer: View>: View {
    @ViewBuilder let content: () -> Content
    @ViewBuilder let footer: () -> Footer

    var body: some View {
        VStack(spacing: 0) {
            content()
            footer()
        }
    }
}

/// Rows own explicit activation. This container never translates a section into a selectable row.
struct FleetSidebarList<Content: View>: View {
    @Binding var selection: FleetSidebarDestination?
    let showsAsMenu: Bool
    @ViewBuilder var content: Content

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        // SwiftCrossUI's data-only List cannot preserve the existing section and button hierarchy.
        // The native scroll container keeps the actual headings, disclosure, and row views intact.
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 20) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.top, 16)
        }
        #elseif os(macOS)
        List { content }.listStyle(.sidebar)
        #else
        if showsAsMenu {
            List { content }
                .listStyle(.plain)
                .scrollDismissesKeyboard(.interactively)
        } else {
            List(selection: $selection) { content }.listStyle(.sidebar)
        }
        #endif
    }
}
