import SwiftCrossUI

/// SwiftCrossUI does not expose a List Section. Keep the native list's division between a
/// non-interactive heading and its rows, without giving the heading ownership of any actions.
struct DesktopSidebarSection<Content: View, Header: View>: View {
    let content: Content
    let header: Header

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            header
            VStack(alignment: .leading, spacing: 8) {
                content
            }
        }
    }
}
