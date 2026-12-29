#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif

/// The populated Overview's layout policy. Keep ordering and spacing here, not in either host.
struct FleetOverviewLayout: Equatable {
    let compact: Bool
    let paired: Bool
    let minersFirst: Bool
    let spacing: Int

    init(
        viewportWidth: Double,
        compactThreshold: Double,
        pagePadding: Double,
        usesDesktopLayout: Bool,
        isAccessibilitySize: Bool,
        usesDemoPresentation: Bool,
        usesSavedFleetOverview: Bool,
        usesNumberFirstOverview: Bool
    ) {
        compact = viewportWidth < compactThreshold
        paired = !usesDesktopLayout && usesDemoPresentation
            && viewportWidth - 2 * pagePadding >= 700 && !isAccessibilitySize
        minersFirst = usesDemoPresentation || usesSavedFleetOverview
        spacing = usesDemoPresentation ? 14 : (usesNumberFirstOverview ? 8 : (compact ? 10 : 14))
    }
}

/// Production Overview composition. The caller supplies the existing views, not substitutes
/// for them. Closures keep optional section work inside the branch where it is displayed.
struct FleetOverviewSections<
    Status: View, Notice: View, Hero: View, Alerts: View, History: View,
    Miners: View, Comparison: View, Chain: View, Errors: View, Secondary: View, Footer: View
>: View {
    let layout: FleetOverviewLayout
    @ViewBuilder let status: () -> Status
    @ViewBuilder let notice: () -> Notice
    @ViewBuilder let hero: () -> Hero
    @ViewBuilder let alerts: () -> Alerts
    @ViewBuilder let history: () -> History
    @ViewBuilder let miners: () -> Miners
    @ViewBuilder let comparison: () -> Comparison
    @ViewBuilder let chain: () -> Chain
    @ViewBuilder let errors: () -> Errors
    @ViewBuilder let secondary: () -> Secondary
    @ViewBuilder let footer: () -> Footer

    var body: some View {
        VStack(alignment: .leading, spacing: .init(layout.spacing)) {
            status()
            notice()
            if layout.paired {
                HStack(alignment: .top, spacing: 14) {
                    hero()
                    history()
                }
                .fixedSize(horizontal: false, vertical: true)
                alerts()
            } else {
                hero()
                alerts()
                history()
            }
            if layout.minersFirst { miners() }
            comparison()
            chain()
            errors()
            if !layout.minersFirst { miners() }
            secondary()
            footer()
        }
    }
}
