import SwiftUI

struct FleetWidgetSettingsPage: View {
    let store: FleetStore
    @Bindable var coordinator: FleetGlanceCoordinator
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        FleetSettingsForm {
            showcase
            #if os(macOS)
            FleetSectionGrid(spacing: FleetLayout.sectionSpacing) {
                FleetMenuBarSettingsSection(storage: store.menuBarPreferenceStorage)
                availabilitySection
            }
            .fleetSectionFullWidth()
            #else
            sharingSection
            refreshSection
            addWidgetsSection
            freshnessSection
            if !coordinator.widgetStorageAvailable {
                setupSection
            }
            #endif
        }
        .fleetFont(.body)
        .scrollContentBackground(.hidden)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .fleetAppNavigation { $0.navigationTitle("Widgets") }
        .navigationBarTitleDisplayMode(.inline)
        .modifier(MonitoringErrorPresentation(coordinator: coordinator))
    }

    private var showcase: some View {
        FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
            FleetMinerDetailGrid(maximumColumns: FleetLayout.isMac && !typeSize.isAccessibilitySize ? 2 : 1,
                                 minimumColumnWidth: 275, spacing: 14) {
                introduction
                VStack(alignment: .leading, spacing: 7) {
                    Text(previewTitle)
                        .fleetFont(.caption, weight: .semibold)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityAddTraits(.isHeader)
                    FleetGlancePreviewCard(glance: store.glance, showsDetails: false, usesWidgetAppearance: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(FleetLayout.isMac ? 20 : 14)
            .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
            .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
        }
    }

    private var introduction: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Widgets")
                    .fleetFont(FleetLayout.isMac ? .largeTitle : .title, weight: .bold)
                    .foregroundStyle(FleetTheme.ink)
                Text(introductionNote)
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "rectangle.3.group")
                .font(.system(size: 23, weight: .semibold))
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 47, height: 47)
                .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 13))
                .overlay {
                    RoundedRectangle(cornerRadius: 13)
                        .strokeBorder(FleetTheme.accent.opacity(0.35))
                        .allowsHitTesting(false)
                }
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("widgetSettings.hero")
    }

    private func heading(_ title: String, symbol: String) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(FleetTheme.accent)
                .accessibilityHidden(true)
        }
        .fleetFont(.headline)
        .foregroundStyle(FleetTheme.ink)
        .accessibilityAddTraits(.isHeader)
    }

    private func note(_ message: String) -> some View {
        Text(message)
            .fleetFont(.footnote)
            .foregroundStyle(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    #if os(macOS)
    private let previewTitle = "iPhone widget preview"
    private let introductionNote = "See a fleet snapshot and manage quick access from your Mac menu bar."

    private var availabilitySection: some View {
        FleetSettingsSection {
            MonitoringNoteRow(
                symbol: "iphone", title: "iPhone and iPad",
                message: "Open App settings › Widgets on your iPhone or iPad to share readings and find setup instructions.",
                tint: FleetTheme.accent
            )
        } header: {
            heading("Widget availability", symbol: "info.circle")
        } footer: {
            note("Home Screen and Lock Screen widgets come with the iPhone and iPad app.")
        }
        .fleetSettingsSectionIdentifier("widgetSettings.availability")
    }
    #else
    private let previewTitle = "Widget preview"
    private let introductionNote = "See saved fleet readings on your Home and Lock Screens."

    private var sharingSection: some View {
        FleetSettingsSection {
            FleetSettingsRow(showsSeparator: false) {
                Toggle(
                    "Share fleet readings",
                    isOn: Binding(
                        get: { coordinator.sharesWithWidgets },
                        set: { coordinator.setWidgetSharing($0, glance: store.glance) }
                    )
                )
            }
            .accessibilityIdentifier("monitoring.widgetSharing")
        } header: {
            heading("Snapshot sharing", symbol: "square.and.arrow.up")
        } footer: {
            note("Shares saved fleet hashrate, power, and miner counts with the widget.")
        }
    }

    private var refreshSection: some View {
        FleetSettingsSection {
            FleetSettingsRow {
                Toggle("Allow widget refresh", isOn: Binding(
                    get: { coordinator.allowsWidgetRefresh },
                    set: { coordinator.setWidgetRefreshEnabled($0,
                        devices: store.visibleDevices, snapshots: store.snapshots, isDemo: store.isDemo) }
                ))
            }
            .disabled(!coordinator.sharesWithWidgets || store.isDemo || !coordinator.widgetStorageAvailable)
            .accessibilityIdentifier("monitoring.widgetRefresh")
            FleetSettingsRow {
                Toggle("Refresh automatically", isOn: Binding(
                    get: { coordinator.allowsAutomaticWidgetRefresh },
                    set: { coordinator.setAutomaticWidgetRefreshEnabled($0,
                        devices: store.visibleDevices, snapshots: store.snapshots, isDemo: store.isDemo) }
                ))
            }
            .disabled(!coordinator.allowsWidgetRefresh || store.isDemo || !coordinator.widgetStorageAvailable)
            .accessibilityIdentifier("monitoring.automaticWidgetRefresh")
            Text(coordinator.widgetRefreshStatus)
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityIdentifier("monitoring.widgetRefreshStatus")
        } header: {
            heading("Optional local refresh", symbol: "arrow.clockwise")
        } footer: {
            note(
                "Off by default. Allow widget refresh enables read-only checks when you tap Refresh. "
                    + "Refresh automatically lets \(FleetDeviceCopy.current.systemName) schedule checks without a tap. "
                    + "Local refresh shares miner IP addresses and MAC identity pins with the bundled widget. "
                    + "Miner names and credentials stay private. Checks stay on your network and leave miner settings untouched. "
                    + "Requires a recent connection from Hash Fleet and Local Network permission."
            )
        }
    }

    private var addWidgetsSection: some View {
        FleetSettingsSection {
            installDisclosure(
                title: "Add to Home Screen", subtitle: "Find Hash Fleet in the widget gallery.",
                symbol: "square.grid.2x2",
                instruction: "Touch and hold the Home Screen. Choose Edit → Add Widget, then search for Hash Fleet."
            )
            .accessibilityIdentifier("widgetSettings.addHome")
            installDisclosure(
                title: "Add to Lock Screen", subtitle: "Place fleet readings next to the clock.",
                symbol: "lock.rectangle",
                instruction: "Touch and hold the Lock Screen, choose Customize, then add a Hash Fleet widget."
            )
            .accessibilityIdentifier("widgetSettings.addLock")
        } header: {
            heading("Add widgets", symbol: "plus.rectangle")
        }
    }

    private func installDisclosure(title: String, subtitle: String, symbol: String, instruction: String) -> some View {
        DisclosureGroup {
            note(instruction).padding(.vertical, 4)
        } label: {
            MonitoringDestinationLabel(title: title, subtitle: subtitle, symbol: symbol, tint: .blue)
        }
    }

    private var freshnessSection: some View {
        FleetSettingsSection {
            DisclosureGroup("How readings stay fresh") {
                note(
                    "With sharing enabled, Hash Fleet requests best-effort background updates about every 15 minutes. "
                        + "\(FleetDeviceCopy.current.systemName) controls the timing and may delay them. "
                        + "Readings are marked stale after 60 seconds. Open Hash Fleet to refresh immediately. "
                        + "A widget Refresh tap needs an unlocked device and makes one bounded read-only attempt. "
                        + "An incomplete check keeps the last saved snapshot and timestamp."
                )
            }
        } header: {
            heading("Reading freshness", symbol: "clock")
        }
    }

    private var setupSection: some View {
        FleetSettingsSection("Widget availability") {
            MonitoringNoteRow(
                symbol: "exclamationmark.triangle", title: "Widget sharing unavailable in this build",
                message: "The app and widget extension need access to the same App Group."
            )
            DisclosureGroup("Setup details") {
                note("Enable the same App Group for both targets in Xcode Signing & Capabilities.")
            }
        }
    }
    #endif
}
