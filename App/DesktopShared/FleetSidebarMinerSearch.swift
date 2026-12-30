#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif

struct FleetSidebarMinerSearch: View {
    @Binding var text: String
    #if HASHFLEET_DESKTOP_ADAPTER
    let focus: DesktopSidebarFocus
    let close: @MainActor @Sendable () -> Void
    #else
    @FocusState.Binding var isFocused: Bool
    #endif
    let resultCount: Int?
    let identifier: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 9) {
                #if HASHFLEET_DESKTOP_ADAPTER
                DesktopSidebarGlyph(kind: .search).icon(FleetTheme.secondary)
                TextField("Find a miner", text: $text)
                    .desktopSidebarSearchField(id: identifier, focus: focus, close: close)
                    .foregroundColor(FleetTheme.ink)
                #else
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
                #endif
                if !text.isEmpty {
                    #if HASHFLEET_DESKTOP_ADAPTER
                    Button { text = "" } label: {
                        DesktopSidebarGlyph(kind: .clear).icon(FleetTheme.secondary)
                            .frame(width: 44, height: 44)
                    }
                    .desktopSidebarControl("Clear search", id: "\(identifier).clear")
                    .buttonStyle(.plain)
                    #else
                    Button("Clear search", systemImage: "xmark.circle.fill") { text = "" }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(FleetTheme.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("\(identifier).clear")
                    #endif
                }
            }
            .fleetFont(.subheadline)
            .padding(.leading, 12)
            .padding(.trailing, text.isEmpty ? 12 : 0)
            .frame(minHeight: 46)
            #if HASHFLEET_DESKTOP_ADAPTER
            .background {
                shape.fill(FleetTheme.raised)
                shape.inset(by: 0.5).stroke(FleetTheme.separator, style: .init(width: 1))
            }
            #else
            .background(FleetTheme.raised, in: shape)
            .overlay {
                shape.strokeBorder(isFocused ? FleetTheme.accent : FleetTheme.separator)
                    .allowsHitTesting(false)
            }
            #endif
            if let resultCount {
                Text(resultCount == 1 ? "1 match" : "\(resultCount) matches")
                    .fleetFont(.footnote, weight: .medium)
                    #if HASHFLEET_DESKTOP_ADAPTER
                    .foregroundColor(FleetTheme.secondary)
                    .desktopSidebarText(id: "\(identifier).count")
                    #else
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("\(identifier).count")
                    #endif
                    .padding(.horizontal, 2)
            }
        }
    }
}
