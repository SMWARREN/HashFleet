#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

/// Demo mode presentation on the dashboard: simulated readings notice banner and sample pool icon gallery.
extension DashboardView {
    @ViewBuilder internal var demoNotice: some View {
        if usesDemoDashboardPresentation {
            demoHeader
        } else {
            compactDemoNotice
        }
    }

    private var demoHeader: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        let layout = FleetHorizontalFit {
            HStack(spacing: 16) {
                demoHeading
                exitDemoButton.fixedSize()
            }
        } fallback: {
            VStack(alignment: .leading, spacing: 8) {
                demoHeading
                exitDemoButton
            }
        }
        return layout.padding(.horizontal, 4).padding(.bottom, 10)
        #else
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 16))
        return layout {
            demoHeading
            exitDemoButton
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 10)
        #endif
    }

    private var demoHeading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Demo fleet")
                #if !HASHFLEET_DESKTOP_ADAPTER
                .tracking(-0.85)
                #endif
                .fleetOverviewID("dashboard.demoHeading", heading: true)
                .fleetFont(.largeTitle, weight: .bold)
            #if HASHFLEET_DESKTOP_ADAPTER
            HStack(spacing: 8) {
                FleetOverviewGlyph(kind: .sparkles, tint: FleetTheme.accent)
                Text("Simulated readings")
                    .desktopTextAccessibility(id: "dashboard.bitsy", spokenText: "Demo · simulated readings")
            }
            .fleetFont(.subheadline, weight: .medium)
            .foregroundColor(FleetTheme.accent)
            #else
            Label("Simulated readings", systemImage: "sparkles")
                .fleetFont(.subheadline, weight: .medium)
                .foregroundStyle(FleetTheme.accent)
                .accessibilityLabel("Demo · simulated readings")
                .accessibilityIdentifier("dashboard.bitsy")
            #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    var exitDemoButton: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        Button { store.clearDemo() } label: {
            HStack(spacing: 7) {
                FleetOverviewGlyph(kind: .exit, size: 12)
                Text("Exit demo")
            }
            .fleetFont(.footnote, weight: .semibold)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .fleetCard(padding: 0, fill: FleetTheme.surface, border: FleetTheme.separator.opacity(0.65), cornerRadius: 18)
            .frame(minWidth: 44, minHeight: 44)
        }
        .desktopSidebarControl("Exit demo", id: "dashboard.exitDemo", compactFocus: true)
        .buttonStyle(.plain)
        #else
        Button(action: store.clearDemo) {
            Label("Exit demo", systemImage: "arrow.up.right")
                .fleetFont(.footnote, weight: .semibold)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(FleetTheme.surface, in: Capsule())
                .overlay { Capsule().strokeBorder(FleetTheme.separator.opacity(0.65)) }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("dashboard.exitDemo")
        #endif
    }

    private var compactDemoNotice: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopOverviewAxis(stacked: overviewUsesLargeText) {
            Text("Demo · simulated readings")
                .fleetOverviewID("dashboard.bitsy")
                .fleetFont(.caption, weight: .semibold)
                .foregroundColor(FleetTheme.accent)
                .frame(maxWidth: .infinity, alignment: .leading)
            exitDemoButton
        }.padding(.horizontal, 4)
        #else
        let layout =
            overviewTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: usesNumberFirstOverview ? 8 : 12))
        return layout {
            VStack(alignment: .leading, spacing: 3) {
                Label("Demo · simulated readings", systemImage: "sparkles")
                    .fleetFont(usesNumberFirstOverview ? .caption : .footnote, weight: .semibold)
                if !usesNumberFirstOverview {
                    Text("No changes are sent to your hardware.")
                        .fleetFont(.footnote)
                        .foregroundStyle(FleetTheme.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("dashboard.bitsy")
            Button("Exit demo", action: store.clearDemo)
                .fleetFont(usesNumberFirstOverview ? .caption : .footnote, weight: .semibold)
                .foregroundStyle(usesNumberFirstOverview ? FleetTheme.secondary : FleetTheme.accent)
                .frame(minWidth: 48, minHeight: usesNumberFirstOverview ? 44 : 48)
                .contentShape(Rectangle())
                .accessibilityIdentifier("dashboard.exitDemo")
        }
        .foregroundStyle(FleetTheme.accent)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        #endif
    }

}
