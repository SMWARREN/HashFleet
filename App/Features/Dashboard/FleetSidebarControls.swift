import SwiftUI
#if os(macOS)
import AppKit
#endif
import HashFleetCore

/// Navigation targets accessible directly from the Mac / wide sidebar.
enum FleetSidebarDestination: Hashable, Identifiable, Sendable {
    case overview
    case miner(UUID)
    case network
    case energy
    case achievements
    case reports
    case backup
    case monitoring
    case preferences
    case about
    case support

    var id: String {
        switch self {
        case .overview: return "overview"
        case .miner(let id): return "miner-\(id.uuidString)"
        case .network: return "network"
        case .energy: return "energy"
        case .achievements: return "achievements"
        case .reports: return "reports"
        case .backup: return "backup"
        case .monitoring: return "monitoring"
        case .preferences: return "preferences"
        case .about: return "about"
        case .support: return "support"
        }
    }
}

struct FleetSidebarMinerSearch: View {
    @Binding var text: String
    @FocusState.Binding var isFocused: Bool
    let resultCount: Int?
    let identifier: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(isFocused ? FleetTheme.accent : FleetTheme.secondary)
                    .accessibilityHidden(true)
                TextField("Find a miner", text: $text,
                          prompt: Text("Find a miner").foregroundStyle(FleetTheme.secondary))
                    .textFieldStyle(.plain)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused($isFocused)
                    .onSubmit { isFocused = false }
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityIdentifier(identifier)
                if !text.isEmpty {
                    Button("Clear search", systemImage: "xmark.circle.fill") { text = "" }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(FleetTheme.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("\(identifier).clear")
                }
            }
            .fleetFont(.subheadline)
            .padding(.leading, 12)
            .padding(.trailing, text.isEmpty ? 12 : 0)
            .frame(minHeight: 46)
            .background(FleetTheme.raised, in: shape)
            .overlay {
                shape.strokeBorder(isFocused ? FleetTheme.accent : FleetTheme.separator)
                    .allowsHitTesting(false)
            }
            if let resultCount {
                Text(resultCount == 1 ? "1 match" : "\(resultCount) matches")
                    .fleetFont(.footnote, weight: .medium)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("\(identifier).count")
                    .padding(.horizontal, 2)
            }
        }
    }
}

/// The same content and explicit selection state drive both targets. Native rows
/// are real Buttons with a themed selection surface, not AppKit accent-filled rows.
struct FleetSidebarList<Content: View>: View {
    @Binding var selection: FleetSidebarDestination?
    let showsAsMenu: Bool
    @ViewBuilder var content: Content

    var body: some View {
        #if os(macOS)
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
