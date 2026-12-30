#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#else
import SwiftUI
#endif

enum DashboardPageDestination: Equatable {
    case overview
    case miner(UUID)
    case addMiner
    case settings
    case about
    case support
    case featureTour
    case energy
    case network
    case reports
    case backup
    case achievements
}

struct DashboardMinerActionsSheet: View {
    let store: FleetStore
    #if HASHFLEET_DESKTOP_ADAPTER
    let onSetExpanded: @MainActor @Sendable (Bool) -> Void
    let onReviewDeleteAll: (@MainActor @Sendable () -> Void)?
    #else
    let onSetExpanded: (Bool) -> Void
    let onReviewDeleteAll: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize
    #endif
    @Environment(\.dismiss) private var dismiss

    private var canReviewDeletion: Bool { !store.isDemo && !store.devices.isEmpty }

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Miner actions").fleetOverviewID("minerActions.title", heading: true).fleetFont(.title2, weight: .bold)
                Text(cardCount).fleetFont(.footnote).foregroundColor(FleetTheme.secondary)
                Button("Expand all") { onSetExpanded(true); dismiss() }
                    .desktopSidebarControl("Expand all", id: "minerActions.expand", help: "Show more readings on every card.")
                Button("Collapse all") { onSetExpanded(false); dismiss() }
                    .desktopSidebarControl("Collapse all", id: "minerActions.collapse", help: "Keep the main readings visible.")
                if canReviewDeletion, let onReviewDeleteAll {
                    Button("Delete all miners…", action: onReviewDeleteAll)
                        .desktopSidebarControl("Delete all miners…", id: "dashboard.minersDeleteAll", help: "Review removal of all saved miners.")
                }
                Button("Close") { dismiss() }.desktopSidebarControl("Close", id: "minerActions.close")
            }.fleetPageContainer()
        }.frame(idealWidth: 440, idealHeight: 300).presentationBackground(FleetTheme.canvas)
        #else
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "Miner actions", deviceName: cardCount, symbol: "square.stack",
                                  identifier: "minerActions.title")
                FleetMinerDetailGrid(maximumColumns: FleetLayout.isMac && !textSize.isAccessibilitySize ? 2 : 1,
                                     minimumColumnWidth: 220, spacing: 12) {
                    actionCard("Expand all", detail: "Show more readings on every card.", symbol: "chevron.down.circle",
                               identifier: "minerActions.expand") {
                        onSetExpanded(true)
                        dismiss()
                    }
                    actionCard("Collapse all", detail: "Keep the main readings visible.", symbol: "chevron.up.circle",
                               identifier: "minerActions.collapse") {
                        onSetExpanded(false)
                        dismiss()
                    }
                }

                if canReviewDeletion {
                    actionCard("Delete all miners…", detail: "Review removal of all saved miners.", symbol: "trash",
                               identifier: "dashboard.minersDeleteAll", role: .destructive) {
                        onReviewDeleteAll()
                        dismiss()
                    }
                }

                Button("Close", role: .cancel) { dismiss() }
                    .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: FleetLayout.isMac ? .compact : .comfortable,
                                                       fullWidth: !FleetLayout.isMac))
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("minerActions.close")
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 560, height: canReviewDeletion ? 358 : 268, startsCompactOnPhone: true,
                          compactPhoneHeight: canReviewDeletion ? 480 : 375)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityIdentifier("minerActions.sheet")
        #endif
    }

    private var cardCount: String {
        let count = store.visibleDevices.count
        if store.isDemo { return count == 1 ? "1 sample miner" : "\(count) sample miners" }
        return count == 1 ? "1 miner card" : "\(count) miner cards"
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    private func actionCard(
        _ title: String, detail: String, symbol: String, identifier: String, role: ButtonRole? = nil,
        action: @escaping () -> Void
    ) -> some View {
        let destructive = role == .destructive
        let color = destructive ? FleetTheme.destructive : FleetTheme.accent
        return Button(role: role, action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(color)
                    .frame(width: 38, height: 38)
                    .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .fleetFont(.headline)
                        .foregroundStyle(destructive ? color : FleetTheme.ink)
                    Text(detail)
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

                if destructive && !textSize.isAccessibilitySize {
                    Image(systemName: "chevron.right")
                        .fleetFont(.caption, weight: .semibold)
                        .foregroundStyle(color)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .fleetCard(padding: 13, border: destructive ? color.opacity(0.32) : FleetTheme.separator, cornerRadius: 16)
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
        .accessibilityIdentifier(identifier)
    }
    #endif
}

#if !HASHFLEET_DESKTOP_ADAPTER
extension DashboardView {
    /// iPhone and iPad shortcut grid. Built as its own `View` type: when it was an inline
    /// `some View` property, the nested generic type of five modified buttons was resolved from
    /// its mangled name inside the dashboard's already deep body call, which overflowed the
    /// main-thread stack on launch in Debug phone builds once miners were saved
    /// (EXC_BAD_ACCESS in `swift_getTypeByMangledName`, 2026-11-07).
    var fleetToolsSection: some View {
        FleetToolsSection(
            compact: usesCompactHorizontalLayout,
            onRoute: { routeToDashboardPage($0) },
            onTour: { showingFeatureTour = true }
        )
    }
}

struct FleetToolsSection: View {
    let compact: Bool
    let onRoute: (DashboardPageDestination) -> Void
    let onTour: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    struct Tool: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let symbol: String
        let tint: FleetSidebarTileTint
        let destination: DashboardPageDestination
    }

    static let tools: [Tool] = [
        Tool(id: "network", title: "Network insights", subtitle: "Public network and pool data",
             symbol: "point.3.connected.trianglepath.dotted", tint: .blue, destination: .network),
        Tool(id: "energy", title: "Energy", subtitle: "Power and cost", symbol: "bolt.fill", tint: .yellow,
             destination: .energy),
        Tool(id: "achievements", title: "Achievements", subtitle: "Records and milestones",
             symbol: "trophy.fill", tint: .orange, destination: .achievements),
        Tool(id: "reports", title: "Reports", subtitle: "Share fleet status", symbol: "doc.text.fill", tint: .green,
             destination: .reports),
        Tool(id: "backup", title: "Backup", subtitle: "Export and restore", symbol: "arrow.triangle.2.circlepath",
             tint: .teal, destination: .backup)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Fleet tools")
                    .fleetFont(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text("Network insights, reports, and backup are always within reach.")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(Self.tools) { tool in
                    FleetToolButton(tool: tool) { onRoute(tool.destination) }
                        .accessibilityIdentifier("dashboard.tools.\(tool.id)")
                }
            }
            Button(action: onTour) {
                Label("Show me around", systemImage: "sparkles")
                    .fleetFont(.subheadline, weight: .semibold)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("dashboard.tools.featureTour")
        }
        .fleetCard(padding: FleetSurfaceSpacing.cardInset, fill: FleetTheme.surface)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard.fleetTools")
    }

    private var columns: [GridItem] {
        compact
            ? [GridItem(.flexible(), spacing: 10)]
            : [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 220 : 145), spacing: 10)]
    }
}
private struct FleetToolButton: View {
    let tool: FleetToolsSection.Tool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: tool.symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(tool.tint.color.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tool.title)
                        .fleetFont(.subheadline, weight: .semibold)
                        .foregroundStyle(FleetTheme.ink)
                    Text(tool.subtitle)
                        .fleetFont(.caption2)
                        .foregroundStyle(FleetTheme.secondary)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .fleetFont(.caption, weight: .bold)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .padding(.horizontal, 12)
            .background(FleetTheme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fleetPointerHover()
        .accessibilityLabel(tool.title)
        .accessibilityHint(tool.subtitle)
    }
}
#endif
