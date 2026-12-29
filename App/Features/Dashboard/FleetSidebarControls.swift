import SwiftUI
#if os(macOS)
import AppKit
#endif
import HashFleetCore

struct FleetSidebarSearchModifier: ViewModifier {
    @Binding var text: String
    let showsAsMenu: Bool

    func body(content: Content) -> some View {
        #if os(macOS)
        content
        #else
        if showsAsMenu {
            content
        } else {
            content.searchable(text: $text, placement: .sidebar, prompt: "Filter miners...")
        }
        #endif
    }
}

struct FleetMenuRowInsets: ViewModifier {
    let enabled: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if enabled {
            content
                .listRowInsets(EdgeInsets(top: 3, leading: 16, bottom: 3, trailing: 16))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        } else {
            content
        }
    }
}

struct FleetMenuRowSurface: ViewModifier {
    let featured: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: featured ? 18 : 12)
        return content
            .padding(.horizontal, featured ? 13 : 11)
            .padding(.vertical, featured ? 10 : 3)
            .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            .background {
                if featured {
                    FleetWelcomeLighting(placement: .wideHero).clipShape(shape)
                } else {
                    shape.fill(FleetTheme.surface)
                }
            }
            .overlay {
                shape.strokeBorder(featured ? FleetWelcomeLighting.amber.opacity(0.30) : FleetTheme.separator)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
    }
}

struct FleetSidebarLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon
                .font(.system(size: FleetLayout.sidebarIconSize, weight: .semibold))
                .frame(width: FleetLayout.sidebarIconWidth, alignment: .center)
            configuration.title
        }
    }
}
