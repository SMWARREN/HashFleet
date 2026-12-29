#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI

/// The OS retains its real caption buttons. This adapter supplies only the commands
/// that the original workspace places in its unified toolbar.
struct DesktopWorkspaceChrome: View {
    let pageTitle: String
    let isSidebarVisible: Bool
    let sidebarWidth: Double
    let focus: DesktopSidebarFocus
    let onToggle: @MainActor @Sendable () -> Void
    let onFind: @MainActor @Sendable () -> Void
    let onSettings: @MainActor @Sendable () -> Void
    let onAdd: @MainActor @Sendable () -> Void
    let onBack: (@MainActor @Sendable () -> Void)?
    @Environment(\.desktopTextScale) private var textScale

    var body: some View {
        FleetHorizontalFit {
            HStack(spacing: 10) {
                navigationCommands
                    .frame(width: isSidebarVisible ? sidebarWidth : nil, alignment: .trailing)
                    .frame(minHeight: 48)
                brandAndPage.fixedSize(horizontal: true, vertical: false)
                if textScale < FleetTypography.expandedTextScale {
                    Text("Hash Fleet").fleetFont(.headline, weight: .semibold).fixedSize()
                        .desktopSidebarText(id: "workspace.wordmark")
                        .frame(maxWidth: .infinity, alignment: .center)
                } else {
                    Spacer(minLength: 0)
                }
                pageCommands
            }
        } fallback: {
            VStack(alignment: .leading, spacing: 2) {
                brandAndPage
                HStack(spacing: 4) {
                    navigationCommands
                    Spacer(minLength: 0)
                    pageCommands
                }
            }
        }
        .padding(.horizontal, 5)
        .foregroundColor(FleetTheme.ink)
        .background(FleetTheme.canvas)
    }

    private var navigationCommands: some View {
        HStack(spacing: 5) {
            if let onBack { command("Back", id: "workspace.back", glyph: .back, action: onBack) }
            command("Find a miner", id: "sidebar.findMiner", glyph: .find, help: "Find a miner (Ctrl+F)", find: true,
                    action: onFind)
            command(isSidebarVisible ? "Hide fleet sidebar" : "Show fleet sidebar",
                    id: "workspace.sidebarToggle", glyph: .split,
                    status: isSidebarVisible ? "Expanded" : "Collapsed", action: onToggle)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var pageCommands: some View {
        HStack(spacing: 5) {
            command("App settings", id: "dashboard.openSettings", glyph: .settings, action: onSettings)
            command("Add miner", id: "dashboard.addMiner", glyph: .add, action: onAdd)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var brandAndPage: some View {
        HStack(spacing: 4) {
            FleetHeaderArtwork()
            Text(textScale >= FleetTypography.expandedTextScale ? "Hash Fleet · \(pageTitle)" : pageTitle)
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundColor(FleetTheme.ink)
                .desktopSidebarText(id: "workspace.pageTitle")
        }
    }

    private func command(_ title: String, id: String, glyph: FleetOverviewGlyph.Kind,
                         help: String? = nil, status: String = "", find: Bool = false,
                         action: @MainActor @Sendable @escaping () -> Void) -> some View {
        Button(action: action) {
            FleetOverviewGlyph(kind: glyph, size: 16)
                .frame(width: 36, height: 36)
                .fleetCard(padding: 0, fill: FleetTheme.canvas, border: FleetTheme.ink.opacity(0.16),
                           cornerRadius: 12)
                .frame(width: 44, height: 44)
        }
        .desktopSidebarControl(title, id: id, help: help ?? title, status: status,
                               focus: find ? focus : nil, target: find ? .find : nil)
        .buttonStyle(.plain)
    }
}

/// An explicit scope boundary, not a replacement destination or a simulated action.
struct DesktopWorkspaceUnavailable: View {
    let title: String
    let explanation: String
    let actionTitle: String
    let action: @MainActor @Sendable () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(title)
                    .desktopSidebarText(id: "workspace.unavailable.title", isHeading: true)
                    .fleetFont(.title2, weight: .bold)
                Text(explanation).fleetFont(.body).foregroundColor(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(actionTitle, action: action)
                    .desktopSidebarControl(actionTitle, id: "workspace.unavailable.back")
                    .frame(minHeight: 44)
            }
            .frame(maxWidth: 460, alignment: .leading)
            .fleetCard(padding: 22, border: FleetTheme.separator, cornerRadius: 18)
            .padding(16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundColor(FleetTheme.ink)
        .background(FleetTheme.canvas)
    }
}
#endif
