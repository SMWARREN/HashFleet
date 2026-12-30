#if !HASHFLEET_DESKTOP_ADAPTER
import SwiftUI
import LucideSwift

extension DashboardView {
    @ToolbarContentBuilder
    var dashboardToolbar: some ToolbarContent {
        #if os(macOS)
        ToolbarItem(placement: .principal) {
            if showsSearch {
                minerSearch
            } else {
                FleetMacToolbarBrand()
            }
        }
        .fleetUnadornedToolbarBackground()
        .fleetPersistentToolbarItem()
        #else
        ToolbarItem(placement: .principal) {
            if showsSearch {
                minerSearch
            } else {
                FleetHeaderTitle(colorScheme: store.preferences.appearance.colorScheme ?? colorScheme)
                    .accessibilityIdentifier("dashboard.title")
            }
        }
        .fleetUnadornedToolbarBackground()
        #endif
        brandToolbarItem
        #if os(iOS)
        if usesNumberFirstOverview && !store.isDemo {
            // Pull-to-search can replace the title without removing either action.
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 2) {
                    dashboardSettingsMenu
                    dashboardAddButton
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
            }
        } else {
            standardDashboardActions
        }
        #else
        standardDashboardActions
        #endif
    }

    @ToolbarContentBuilder
    private var standardDashboardActions: some ToolbarContent {
        if !showsSearch {
            ToolbarItem(placement: FleetToolbarLocation.trailing) {
                dashboardSettingsMenu
            }
            .fleetUnadornedToolbarBackground()
        }
        ToolbarItem(placement: FleetToolbarLocation.trailing) {
            dashboardAddButton
        }
        .fleetUnadornedToolbarBackground()
    }

    var dashboardSettingsMenu: some View {
        Menu {
            Button {
                searchIsFocused = false
                routeToDashboardPage(.settings)
            } label: {
                Label("App settings", systemImage: "gearshape")
            }
            .keyboardShortcut(",", modifiers: .command)
            .accessibilityIdentifier("dashboard.openSettings")
            Button {
                Task { await refreshDashboard() }
            } label: {
                Label("Refresh fleet", systemImage: "arrow.clockwise")
            }
            .keyboardShortcut("r", modifiers: .command)
            Button {
                routeToDashboardPage(.about)
            } label: {
                Label("About", systemImage: "info.circle")
            }
            .accessibilityIdentifier("dashboard.openAbout")
            Button {
                routeToDashboardPage(.support)
            } label: {
                Label("Support Hash Fleet", systemImage: "heart")
            }
            .accessibilityIdentifier("dashboard.openSupport")
            if !store.isDemo, !store.devices.isEmpty {
                Divider()
                Button(role: .destructive) {
                    confirmingDeleteAll = true
                } label: {
                    Label("Delete all miners…", systemImage: "trash")
                }
                .accessibilityIdentifier("dashboard.deleteAllMiners")
            }
            Divider()
            dashboardViewModeMenu
            Menu {
                Button {
                    store.preferences.appearance = .system
                } label: {
                    Label("System (Auto)", systemImage: store.preferences.appearance == .system ? "checkmark" : "circle")
                }
                Button {
                    store.preferences.appearance = .light
                } label: {
                    Label("Light Mode", systemImage: store.preferences.appearance == .light ? "checkmark" : "sun.max")
                }
                Button {
                    store.preferences.appearance = .dark
                } label: {
                    Label("Dark Mode", systemImage: store.preferences.appearance == .dark ? "checkmark" : "moon")
                }
            } label: {
                Label(
                    "Appearance",
                    systemImage: store.preferences.appearance == .system ? "circle.righthalf.filled" : (colorScheme == .dark ? "moon" : "sun.max")
                )
            }
            .accessibilityValue(store.preferences.appearance.title)
        } label: {
            settingsToolbarIcon
                .foregroundStyle(FleetTheme.ink)
                #if !os(macOS)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
                #endif
        }
        .fleetToolbarMenu()
        .accessibilityLabel("App settings and preferences")
        .accessibilityValue(
            store.preferences.appearance == .system
                ? "System · \(colorScheme == .dark ? "Dark" : "Light")"
                : store.preferences.appearance.title
        )
        .accessibilityIdentifier("dashboard.settingsMenu")
    }

    var dashboardAddButton: some View {
        Button {
            searchIsFocused = false
            showingAddMiner = true
        } label: {
            Image(systemName: "plus")
                .fleetFont(.body, weight: .semibold)
                #if !os(macOS)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
                #endif
        }
        .fleetToolbarButton()
        .accessibilityLabel("Add a miner")
        .accessibilityIdentifier("dashboard.addMiner")
        .keyboardShortcut("n", modifiers: .command)
    }

    @ViewBuilder
    private var settingsToolbarIcon: some View {
        #if os(macOS)
        // AppKit menu labels need an image, rather than the mobile vector-view label.
        Image(systemName: "gearshape")
            .font(.system(size: 14, weight: .medium))
        #else
        LucideIcon(FleetIcon.settings, size: FleetLayout.iconSize(22))
        #endif
    }
}
#endif
