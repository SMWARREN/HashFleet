import SwiftUI

/// The original iPad wordmark. Native chrome reuses the view, not a smaller
/// platform title or a separately approximated font recipe.
struct FleetHeaderTitle: View {
    #if os(iOS)
    let colorScheme: ColorScheme
    #endif

    var body: some View {
        Text("Hash Fleet")
            .fleetFont(.headline)
            #if os(iOS)
            .foregroundStyle(colorScheme == .light ? FleetTheme.charcoal : FleetTheme.panelInk)
            #endif
            .lineLimit(1)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            #if os(iOS)
            .accessibilityShowsLargeContentViewer { Text("Hash Fleet") }
            #endif
    }
}
