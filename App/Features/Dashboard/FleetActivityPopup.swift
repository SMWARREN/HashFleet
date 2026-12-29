#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

/// A unified activity surface. Reading the history never changes delivery or inbox state.
struct FleetActivityPopup: View {
    let store: FleetStore
    @Bindable var preferences: FleetPreferences
    #if HASHFLEET_DESKTOP_ADAPTER
    private let allowsPreferenceChanges: Bool
    @Environment(\.desktopTextScale) private var textScale

    init(store: FleetStore, allowsPreferenceChanges: Bool = false) {
        self.store = store
        self.preferences = store.preferences
        self.allowsPreferenceChanges = allowsPreferenceChanges
    }
    #else
    init(store: FleetStore) {
        self.store = store
        self.preferences = store.preferences
    }
    #endif

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                #if HASHFLEET_DESKTOP_ADAPTER
                Text(store.isDemo ? "Fleet activity · DEMO" : "Fleet activity")
                    .fleetOverviewID("activity.popup", heading: true)
                    .fleetFont(.headline)
                desktopPreferences
                Text("This history is local to Hash Fleet. It does not send Windows notifications.")
                    .desktopTextAccessibility(id: "activity.localOnly")
                    .fleetFont(.caption)
                    .fleetOverviewInk(FleetTheme.secondary)
                #else
                Label(store.isDemo ? "Fleet activity · DEMO" : "Fleet activity", systemImage: "bell.badge")
                    .fleetFont(.headline)
                Toggle("Session-best alerts", isOn: $preferences.sessionBestNotificationsEnabled)
                    .disabled(!preferences.bestShareNotificationsEnabled)
                    .accessibilityIdentifier("activity.sessionAlerts")
                if !preferences.bestShareNotificationsEnabled {
                    Text("Best-share alerts are off. Enable them in Preferences to allow session-best alerts.")
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("Showing a session record does not send an alert. Alert delivery still requires system permission.")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                #endif
                // Legacy display choices must not hide miners or block-found history.
                // Only read-only values age on this clock. Keep interactive controls outside
                // its subtree so a freshness refresh cannot interrupt an in-flight gesture.
                #if HASHFLEET_DESKTOP_ADAPTER
                FleetActivityFreshnessClock { now in sessionSection(now: now) }
                #else
                TimelineView(.periodic(from: .now, by: 5)) { context in
                    sessionSection(now: context.date)
                }
                #endif
                notificationsSection
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            .fleetOverviewID("activity.content")
            .fleetPageContainer()
            #else
            .padding(16)
            #endif
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .background(FleetTheme.canvas)
        .fleetOverviewInk(FleetTheme.ink)
        #else
        .frame(idealWidth: 360, maxHeight: 520)
        .background(FleetTheme.canvas)
        .foregroundStyle(FleetTheme.ink)
        .tint(FleetTheme.accent)
        .accessibilityIdentifier("activity.popup")
        #endif
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    private var canEditSessionAlerts: Bool {
        allowsPreferenceChanges && !store.isDemo && preferences.bestShareNotificationsEnabled
    }

    @ViewBuilder private var desktopPreferences: some View {
        if canEditSessionAlerts {
            DesktopOverviewAxis(stacked: textScale >= FleetTypography.expandedTextScale, rowSpacing: 12) {
                Text("Include session-best alerts in history").desktopDecorativeText()
                DesktopLabeledSwitch(title: "Include session-best alerts in history", id: "activity.sessionAlerts",
                    isOn: Binding(get: { preferences.sessionBestNotificationsEnabled }, set: { enabled in
                        guard canEditSessionAlerts else { return }
                        preferences.sessionBestNotificationsEnabled = enabled
                    }))
            }
            .fleetFont(.callout)
        } else {
            Text(!allowsPreferenceChanges || store.isDemo
                ? "Session-best alert preferences are read-only in this workspace."
                : "Best-share alerts are off, so session-best alerts are not included in history.")
                .desktopTextAccessibility(id: "activity.sessionAlertsUnavailable")
                .fleetFont(.caption)
                .fleetOverviewInk(FleetTheme.secondary)
        }
    }
    #endif

    private var notificationsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Recent notifications")
                #if HASHFLEET_DESKTOP_ADAPTER
                .fleetOverviewID("activity.notifications", heading: true)
                #endif
                .fleetFont(.subheadline, weight: .semibold)
            #if HASHFLEET_DESKTOP_ADAPTER
            let entries = store.isDemo ? [] : FleetActivityPresentation.notifications(from: store)
            #else
            let entries = FleetActivityPresentation.notifications(from: store)
            #endif
            if entries.isEmpty {
                Text("No recent notifications")
                    #if HASHFLEET_DESKTOP_ADAPTER
                    .desktopTextAccessibility(id: "activity.emptyNotifications")
                    #endif
                    .fleetFont(.callout)
                    .fleetOverviewInk(FleetTheme.secondary)
                    #if !HASHFLEET_DESKTOP_ADAPTER
                    .accessibilityIdentifier("activity.emptyNotifications")
                    #endif
            } else {
                ForEach(entries) { entry in
                    // Miner name is primary so each history row is anchored to its miner, matching
                    // the session-best list above. An empty name falls back to an explicit label,
                    // never a title-only row.
                    VStack(alignment: .leading, spacing: 3) {
                        let name = entry.minerName.trimmingCharacters(in: .whitespacesAndNewlines)
                        Text(name.isEmpty ? "Unknown miner" : name).fleetFont(.callout, weight: .medium)
                        Text(entry.title)
                            #if HASHFLEET_DESKTOP_ADAPTER
                            .desktopTextAccessibility(id: "activity.notification.\(entry.id)")
                            #endif
                            .fleetFont(.caption)
                        #if HASHFLEET_DESKTOP_ADAPTER
                        Text(entry.occurredAt.formatted(date: .abbreviated, time: .shortened))
                            .fleetFont(.caption2)
                            .fleetOverviewInk(FleetTheme.secondary)
                        #else
                        Text(entry.occurredAt, style: .relative)
                            .fleetFont(.caption2)
                            .foregroundStyle(FleetTheme.secondary)
                        #endif
                    }
                    #if !HASHFLEET_DESKTOP_ADAPTER
                    .accessibilityElement(children: .combine)
                    #endif
                }
            }
        }
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityIdentifier("activity.notifications")
        #endif
    }

    private func sessionSection(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Session best")
                #if HASHFLEET_DESKTOP_ADAPTER
                .fleetOverviewID("activity.sessionBest", heading: true)
                #endif
                .fleetFont(.subheadline, weight: .semibold)
            Text("Each miner's best share since its last session reset. This is not a solved-block claim.")
                .fleetFont(.caption)
                .fleetOverviewInk(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if store.visibleDevices.isEmpty {
                Text("Add a miner to see its session best.")
                    .fleetFont(.callout)
                    .fleetOverviewInk(FleetTheme.secondary)
            }
            ForEach(store.visibleDevices) { device in
                let value = FleetActivityPresentation.sessionBest(
                    snapshot: store.snapshot(for: device.id), isDemo: store.isDemo, now: now)
                #if HASHFLEET_DESKTOP_ADAPTER
                DesktopOverviewAxis(stacked: textScale >= FleetTypography.expandedTextScale, rowSpacing: 12, stackSpacing: 3) {
                    Text(device.name).desktopDecorativeText().lineLimit(2)
                    if textScale < FleetTypography.expandedTextScale { Spacer(minLength: 0) }
                    Text(value ?? "Not reported")
                        .desktopTextAccessibility(id: "activity.session.\(device.id)",
                            spokenText: "\(device.name), session best \(value ?? "not currently reported")")
                        .fleetOverviewInk(value == nil ? FleetTheme.secondary : FleetTheme.ink)
                }
                .fleetFont(.callout)
                #else
                HStack(alignment: .firstTextBaseline) {
                    Text(device.name).lineLimit(2)
                    Spacer(minLength: 12)
                    Text(value ?? "Not reported")
                        .monospacedDigit()
                        .foregroundStyle(value == nil ? FleetTheme.secondary : FleetTheme.ink)
                }
                .fleetFont(.callout)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(device.name), session best \(value ?? "not currently reported")")
                #endif
            }
        }
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityIdentifier("activity.sessionBest")
        #endif
    }
}

#if HASHFLEET_DESKTOP_ADAPTER
/// This clock is active only while the read-only session list is mounted. It never polls a miner.
private struct FleetActivityFreshnessClock<Content: View>: View {
    @ViewBuilder let content: (Date) -> Content
    @State private var now = Date.now

    var body: some View {
        content(now)
            .task {
                now = .now
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(5)) } catch { return }
                    now = .now
                }
            }
    }
}
#endif
