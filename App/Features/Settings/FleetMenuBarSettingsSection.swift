import SwiftUI
import Foundation
import HashFleetCore

#if !HASHFLEET_DESKTOP_ADAPTER
/// The native status item uses the same stored preference from either settings page.
struct FleetMenuBarSettingsSection: View {
#if !os(macOS)
    @Environment(\.openURL) private var openURL
#endif
    @Environment(\.scenePhase) private var scenePhase
    let storage: FleetMenuBarPreferenceStorage
    @State private var menuBarVisibility: FleetMenuBarVisibilityMode
    @State private var menuBarStatusMessage: String?

    init(storage: FleetMenuBarPreferenceStorage) {
        self.storage = storage
        _menuBarVisibility = State(initialValue: storage.load())
    }

    var body: some View {
        FleetSettingsSection {
            FleetSettingsRow(showsSeparator: false) {
                Toggle("Show fleet status", isOn: Binding(
                    get: { menuBarVisibility == .always },
                    set: { setMenuBarVisibility($0 ? .always : .hidden) }
                ))
            }
            .accessibilityIdentifier("preferences.macMenuBarVisibility")
            if let menuBarStatusMessage {
                Text(menuBarStatusMessage)
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("preferences.macMenuBarStatus")
            }
        } header: {
            Label {
                Text("Mac menu bar")
            } icon: {
                Image(systemName: "menubar.rectangle")
                    .foregroundStyle(FleetTheme.accent)
                    .accessibilityHidden(true)
            }
            .fleetFont(.headline)
            .foregroundStyle(FleetTheme.ink)
        } footer: {
#if os(macOS)
            Text("Fleet status keeps updating after you close the workspace window and stops when you quit Hash Fleet.")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
#else
            Text(
                "The read-only fleet summary stays in the Mac menu bar after Hash Fleet closes. "
                    + "Turn this off to hide the system item. The companion never changes miner settings."
            )
            .fleetFont(.footnote)
            .foregroundStyle(FleetTheme.secondary)
#endif
        }
        .fleetSettingsSectionIdentifier("preferences.menuBarGroup")
        .onChange(of: scenePhase, initial: true) { _, phase in
            guard phase == .active else { return }
            menuBarVisibility = storage.load()
        }
        .task(id: scenePhase) {
            while !Task.isCancelled {
                if scenePhase == .active {
                    menuBarVisibility = storage.load()
                }
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            }
        }
    }

    private func setMenuBarVisibility(_ mode: FleetMenuBarVisibilityMode) {
        menuBarVisibility = mode
        guard storage.save(mode) else {
            menuBarStatusMessage = "Hash Fleet could not save the menu-bar preference."
            return
        }
        guard mode.shouldShow else {
            menuBarStatusMessage = "Fleet status is hidden from the Mac menu bar."
            return
        }

#if os(macOS)
        menuBarStatusMessage = "The native Hash Fleet menu bar is enabled. It continues until you quit the app."
#else
        Task { @MainActor in
            let accepted = await FleetExternalURL.open(FleetMenuBarLaunch.showURL, using: openURL)
            guard !Task.isCancelled else { return }
            menuBarStatusMessage = accepted
                ? "Fleet status is starting in the Mac menu bar."
                : "The separate Hash Fleet Menu Bar companion is not installed. Install it separately, then try again."
        }
#endif
    }
}

#Preview("Fleet preferences") {
    NavigationStack {
        FleetPreferencesView(
            preferences: FleetPreferences(defaults: UserDefaults(suiteName: "app.hashfleet.preferences-preview")!)
        )
    }
}
#endif
