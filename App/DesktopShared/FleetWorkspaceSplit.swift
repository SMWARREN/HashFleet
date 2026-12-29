#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI

enum FleetWorkspaceVisibility {
    case all
    case detailOnly
}
#else
import SwiftUI

typealias FleetWorkspaceVisibility = NavigationSplitViewVisibility
#endif

enum FleetSidebarWidth {
    static let minimum = 260
    static let ideal = 300
    static let maximum = 400
}

/// The production workspace supplies both panes. This view only chooses the platform's split primitive.
struct FleetWorkspaceSplit<Sidebar: View, Detail: View>: View {
    @Binding var columnVisibility: FleetWorkspaceVisibility
    @ViewBuilder let sidebar: () -> Sidebar
    @ViewBuilder let detail: () -> Detail
    #if HASHFLEET_DESKTOP_ADAPTER
    @State private var sidebarWidth = Double(FleetSidebarWidth.ideal)
    private let measuredWidth: Binding<Double>?

    init(
        columnVisibility: Binding<FleetWorkspaceVisibility>,
        measuredWidth: Binding<Double>? = nil,
        @ViewBuilder sidebar: @escaping () -> Sidebar,
        @ViewBuilder detail: @escaping () -> Detail
    ) {
        _columnVisibility = columnVisibility
        self.measuredWidth = measuredWidth
        self.sidebar = sidebar
        self.detail = detail
    }
    #endif

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopSplitContainer(
            isSidebarVisible: columnVisibility == .all,
            sidebarWidth: measuredWidth ?? $sidebarWidth,
            sidebar: sidebar(),
            detail: detail()
        )
        #else
        NavigationSplitView(columnVisibility: $columnVisibility) {
            sidebar().navigationSplitViewColumnWidth(
                min: CGFloat(FleetSidebarWidth.minimum),
                ideal: CGFloat(FleetSidebarWidth.ideal),
                max: CGFloat(FleetSidebarWidth.maximum)
            )
        } detail: {
            detail()
        }
        #endif
    }
}
