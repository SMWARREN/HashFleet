#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation

struct AboutView: View {
    let store: FleetStore
    #if HASHFLEET_DESKTOP_ADAPTER
    var onOpenSupport: @MainActor () -> Void
    @Environment(\.desktopTextScale) private var textScale
    @Environment(\.colorScheme) private var colorScheme
    #else
    @Environment(\.dismiss) private var dismiss
    @Environment(\.fleetStandalonePage) private var standalonePage
    @Environment(\.dynamicTypeSize) private var typeSize
    #endif

    private static let heroTagline = "An open-source app for monitoring and managing miners on your network."
    private static let privacyNote = "Use the same network as your miners or connect through a trusted VPN. Miner APIs typically use unencrypted HTTP. Keep miner APIs off the public internet."
    private static let publicDataNote = "While the app is open, Home can show free public data from these providers. "
        + "They receive your public IP. Aggregate requests exclude miner addresses, credentials, and wallet addresses."
    private static let poolDataNote = "Recognized configured pool slots, including fallback slots, use the payout address to fetch account statistics from that pool. "
        + "Worker suffixes and passwords stay local. The pool overview redacts addresses and keeps lookup results in memory. "
        + "Manual CKPool lookup is also available."
    private static let independenceNote = "Hash Fleet is an independent community project. Available controls depend on your miner firmware. Back up your settings before making changes."

    var body: some View {
        FleetSettingsList {
            aboutHero
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopSettingsPair { privacySection } second: { participationSection }
            DesktopSettingsPair { monitoringSection } second: { publicDataSection }
            #elseif os(macOS)
            FleetSectionGrid(spacing: FleetLayout.sectionSpacing) {
                privacySection
                participationSection
            }
            .fleetSectionFullWidth()
            FleetSectionGrid(spacing: FleetLayout.sectionSpacing) {
                monitoringSection
                publicDataSection
            }
            .fleetSectionFullWidth()
            #else
            participationSection
            privacySection
            monitoringSection
            publicDataSection
            #endif
            #if HASHFLEET_DESKTOP_ADAPTER
            openSourceSection
            #else
            openSourceSection.fleetSectionFullWidth()
            #endif
        }
        .fleetFont(.body)
        #if HASHFLEET_DESKTOP_ADAPTER
        .background(FleetTheme.canvas)
        #else
        .scrollContentBackground(.hidden)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .fleetAppNavigation { $0.navigationTitle("About Hash Fleet") }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !standalonePage {
                ToolbarItem(placement: FleetToolbarLocation.trailing) {
                    Button("Done") { dismiss() }
                        .fleetToolbarButton()
                        .foregroundStyle(FleetTheme.accent)
                        .accessibilityIdentifier("about.done")
                }
                .fleetUnadornedToolbarBackground()
            }
        }
        .fleetPerformanceScreen("About")
        #endif
    }

    private var aboutHero: some View {
        FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopOverviewAxis(stacked: textScale >= 1.4, rowSpacing: 12, stackSpacing: 8) { aboutHeroContent }
                .padding(22)
                .fleetCard(padding: 0, border: FleetWelcomeLighting.amber.opacity(0.30), cornerRadius: 24)
            #else
            let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 12))
            layout { aboutHeroContent }
            .padding(FleetLayout.isMac ? 22 : 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { FleetWelcomeLighting(placement: .wideHero) }
            .clipShape(shape)
            .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("about.hero")
            #endif
        }
    }

    @ViewBuilder private var aboutHeroContent: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Your hash. Your hardware.")
                .fleetFont(FleetLayout.isMac ? .largeTitle : .title, weight: .bold)
                #if HASHFLEET_DESKTOP_ADAPTER
                .fleetOverviewID("about.hero", heading: true)
                #else
                .tracking(-0.7)
                #endif
                .fleetOverviewInk(FleetTheme.ink)
            Text(Self.heroTagline)
                .fleetFont(.subheadline)
                .fleetOverviewInk(FleetTheme.secondary)
            Text("Version \(appVersion)")
                .fleetFont(.caption, weight: .semibold, design: .monospaced)
                .fleetOverviewInk(FleetTheme.accent)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)

        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopBundledArtwork(resource: colorScheme == .dark ? "LaunchMinerTransparentDark" : "LaunchMinerTransparentLight",
                            width: 222, height: 160)
        #else
        Image("HashFleetLaunch")
            .resizable()
            .scaledToFit()
            .frame(width: FleetLayout.isMac ? 222 : 126, height: FleetLayout.isMac ? 160 : 120)
            .scaleEffect(1.22)
            .accessibilityHidden(true)
        #endif
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown"
    }

    private var privacySection: some View {
        FleetSettingsSection {
            FleetSettingsRow { aboutLabel("Direct connection to your miners", symbol: "wifi") }
            FleetSettingsRow { aboutLabel("No Hash Fleet account or analytics", symbol: "hand.raised") }
            FleetSettingsRow(showsSeparator: false) {
                aboutLabel("Miner addresses stay on this device", symbol: FleetDeviceCopy.current.symbol)
            }
        } header: {
            sectionHeading("Private by design", symbol: "lock.shield")
        } footer: {
            note(Self.privacyNote)
        }
        .fleetSettingsSectionIdentifier("about.privacy")
    }

    private var participationSection: some View {
        FleetSettingsSection {
            let title = store.isDemo ? "Leave demo and restore my fleet" : "Explore a sample fleet"
            Button(action: toggleDemo) {
                aboutDestinationLabel(title: title,
                    subtitle: store.isDemo ? "Return to your saved miners." : "Try the dashboard with sample readings.",
                    symbol: "sparkles", tint: .amber)
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            .desktopSidebarControl(title, id: "about.demo")
            #else
            .buttonStyle(.plain)
            .accessibilityIdentifier("about.demo")
            #endif
            .fleetSettingsNavigationRow()

            supportLink
                .fleetSettingsNavigationRow()
                #if !HASHFLEET_DESKTOP_ADAPTER
                .accessibilityIdentifier("about.support.link")
                #endif
        } header: {
            sectionHeading("Explore & support", symbol: "heart")
        } footer: {
            note("Demo readings and controls run locally with sample data.")
        }
        .fleetSettingsSectionIdentifier("about.participation")
    }

    private func toggleDemo() {
        if store.isDemo { store.clearDemo() } else { store.loadDemo() }
    }

    @ViewBuilder private var supportLink: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        Button { onOpenSupport() } label: { supportLabel }
            .desktopSidebarControl("Support Hash Fleet", id: "about.support.link")
        #elseif os(macOS)
        NavigationLink(value: FleetSupportRoute.page) { supportLabel }
        #else
        NavigationLink {
            DeveloperSupportView()
                .environment(\.fleetStandalonePage, true)
        } label: {
            supportLabel
        }
        #endif
    }

    private var supportLabel: some View {
        HStack(spacing: 8) {
            aboutDestinationLabel(
                title: "Support Hash Fleet",
                subtitle: "Help keep the independent project going.",
                symbol: "heart", tint: .indigo
            )
            #if os(macOS) && !HASHFLEET_DESKTOP_ADAPTER
            Image(systemName: "chevron.right")
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityHidden(true)
            #endif
        }
        #if !HASHFLEET_DESKTOP_ADAPTER
        .contentShape(Rectangle())
        #endif
    }

    private var monitoringSection: some View {
        FleetSettingsSection {
            FleetSettingsRow {
                aboutMonitoringNote(
                    symbol: "waveform", title: "Read-only snapshots and live readings",
                    message: "Fleet fetches a complete snapshot when opened. With Realtime miner readings enabled, "
                        + "supported miners stream while Fleet is active. Other miners use read-only HTTP. "
                        + "Turn Realtime off to use open and pull-to-refresh snapshots."
                )
            }
            FleetSettingsRow(showsSeparator: false) {
                aboutMonitoringNote(
                    symbol: "chart.xyaxis.line", title: "Charts and fleet totals",
                    message: "Session charts show the latest 360 observations. Fleet totals count online miners."
                )
            }
            #if os(iOS)
            FleetSettingsRow(showsSeparator: false) {
                aboutMonitoringNote(
                    symbol: "rectangle.3.group", title: "Widget refresh",
                    message: "When sharing is enabled, \(FleetDeviceCopy.current.systemName) may schedule background refreshes "
                        + "of the saved fleet snapshot."
                )
            }
            #endif
        } header: {
            sectionHeading("How monitoring works", symbol: "waveform.path")
        }
        .fleetSettingsSectionIdentifier("about.monitoring")
    }

    private var publicDataSection: some View {
        FleetSettingsSection {
            aboutDisclosure("Data providers", identifier: "about.dataProviders") {
                VStack(alignment: .leading, spacing: 6) {
                    note(Self.publicDataNote)
                    #if HASHFLEET_DESKTOP_ADAPTER
                    VStack(alignment: .leading, spacing: 4) { providerLinks }
                    #else
                    FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 2,
                                         minimumColumnWidth: 120, spacing: 4) { providerLinks }
                    #endif
                }
                .padding(.vertical, 6)
            }

            aboutDisclosure("Pool account lookups", identifier: "about.poolLookups", identifierOnApple: false) {
                note(Self.poolDataNote + " Providers have their own privacy policies and availability limits.")
                    .padding(.vertical, 6)
            }
        } header: {
            sectionHeading("Optional public data", symbol: "network")
        } footer: {
            note("Manage external data in Fleet preferences. Turn it off to keep monitoring local.")
        }
        .fleetSettingsSectionIdentifier("about.publicData")
    }

    @ViewBuilder private var providerLinks: some View {
        providerLink("mempool.space", destination: URL(string: "https://mempool.space/")!)
        providerLink("Blockchair", destination: URL(string: "https://blockchair.com/")!)
        providerLink("SoloFury", destination: URL(string: "https://solofury.com/")!)
        providerLink("CKPool", destination: URL(string: "https://solo.ckpool.org/")!)
    }

    @ViewBuilder private func providerLink(_ title: String, destination: URL) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopSettingsLink(destination: destination, title: title, identifier: "about.provider.\(title)") {
            HStack(spacing: 5) {
                Text(title).fleetOverviewInk(FleetTheme.accent)
                FleetOverviewGlyph(kind: .exit, tint: FleetTheme.accent, size: 10)
            }
        }
        #else
        Link(destination: destination) {
            HStack(spacing: 5) {
                Text(title)
                Image(systemName: "arrow.up.right")
                    .fleetFont(.caption2, weight: .semibold)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(FleetTheme.accent)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        #endif
    }

    private var openSourceSection: some View {
        FleetSettingsSection {
            FleetSettingsRow {
                #if HASHFLEET_DESKTOP_ADAPTER
                DesktopSettingsValue(title: "License", value: "GPL-3.0")
                    .fleetOverviewID("about.license")
                #else
                LabeledContent("License", value: "GPL-3.0")
                    .accessibilityRepresentation {
                        Text("License: GPL-3.0").accessibilityIdentifier("about.license")
                    }
                #endif
            }
            FleetSettingsRow(showsSeparator: false) {
                #if HASHFLEET_DESKTOP_ADAPTER
                providerLink("ESP-Miner firmware & community", destination: URL(string: "https://github.com/bitaxeorg/ESP-Miner")!)
                #else
                Link(destination: URL(string: "https://github.com/bitaxeorg/ESP-Miner")!) {
                    Label("ESP-Miner firmware & community", systemImage: "arrow.up.right.square")
                }
                #endif
            }
        } header: {
            sectionHeading("Open source", symbol: "chevron.left.forwardslash.chevron.right")
        } footer: {
            note(Self.independenceNote)
        }
    }

    @ViewBuilder private func sectionHeading(_ title: String, symbol: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        aboutLabel(title, symbol: symbol).fleetFont(.headline)
        #else
        Label {
            Text(title)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(FleetTheme.accent)
                .accessibilityHidden(true)
        }
        .labelStyle(.titleAndIcon)
        .fleetFont(.headline)
        .foregroundStyle(FleetTheme.ink)
        .accessibilityAddTraits(.isHeader)
        #endif
    }

    private func note(_ message: String) -> some View {
        Text(message)
            .fleetFont(.footnote)
            .fleetOverviewInk(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

@MainActor @ViewBuilder private func aboutLabel(_ title: String, symbol: String) -> some View {
    #if HASHFLEET_DESKTOP_ADAPTER
    HStack(spacing: 8) {
        FleetOverviewGlyph(kind: symbol == "network" || symbol == "wifi" ? .network : .check,
                           tint: FleetTheme.accent, size: 14)
        Text(title).fleetOverviewInk(FleetTheme.ink)
    }
    #else
    Label(title, systemImage: symbol)
    #endif
}

@MainActor @ViewBuilder private func aboutMonitoringNote(symbol: String, title: String, message: String) -> some View {
    #if HASHFLEET_DESKTOP_ADAPTER
    VStack(alignment: .leading, spacing: 3) {
        aboutLabel(title, symbol: symbol).fleetFont(.subheadline, weight: .semibold)
        Text(message).fleetFont(.footnote).fleetOverviewInk(FleetTheme.secondary)
    }
    .padding(.vertical, 4)
    #else
    MonitoringNoteRow(symbol: symbol, title: title, message: message)
    #endif
}

@MainActor @ViewBuilder private func aboutDisclosure<Content: View>(
    _ title: String, identifier: String, identifierOnApple: Bool = true,
    @ViewBuilder content: @escaping () -> Content
) -> some View {
    #if HASHFLEET_DESKTOP_ADAPTER
    DesktopAboutDisclosure(title: title, identifier: identifier, content: content())
    #else
    if identifierOnApple {
        DisclosureGroup(title, content: content).accessibilityIdentifier(identifier)
    } else {
        DisclosureGroup(title, content: content)
    }
    #endif
}

@MainActor @ViewBuilder func aboutDestinationLabel(title: String, subtitle: String, symbol: String,
                                                   tint: FleetSidebarTileTint) -> some View {
    #if HASHFLEET_DESKTOP_ADAPTER
    HStack(spacing: 14) {
        FleetSidebarIconTile(style: .init(symbol: symbol == "heart" ? "heart.fill" : symbol, tint: tint))
        VStack(alignment: .leading, spacing: 4) {
            Text(title).fleetFont(.headline).fleetOverviewInk(FleetTheme.ink)
            Text(subtitle).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
        }
    }
    .padding(.vertical, 6)
    .frame(maxWidth: .infinity, alignment: .leading)
    #else
    MonitoringDestinationLabel(title: title, subtitle: subtitle, symbol: symbol, tint: tint)
    #endif
}

#if HASHFLEET_DESKTOP_ADAPTER
private struct DesktopAboutDisclosure<Content: View>: View {
    let title: String
    let identifier: String
    let content: Content
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Button { expanded.toggle() } label: {
                HStack(spacing: 8) {
                    Text(title)
                    Spacer(minLength: 8)
                    FleetOverviewGlyph(kind: expanded ? .up : .down, tint: FleetTheme.secondary, size: 12)
                }
                .frame(minHeight: 44)
            }
            .desktopSidebarControl(title, id: identifier, status: expanded ? "Expanded" : "Collapsed")
            if expanded { content }
        }
    }
}
#endif

#if !HASHFLEET_DESKTOP_ADAPTER
#Preview("About") {
    NavigationStack { AboutView(store: FleetStore()) }
}
#endif
