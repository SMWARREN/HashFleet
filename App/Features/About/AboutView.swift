import SwiftUI

struct AboutView: View {
    let store: FleetStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.fleetStandalonePage) private var standalonePage
    @Environment(\.dynamicTypeSize) private var typeSize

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
            #if os(macOS)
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
            openSourceSection.fleetSectionFullWidth()
        }
        .fleetFont(.body)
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
    }

    private var aboutHero: some View {
        FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 12))
            layout {
                VStack(alignment: .leading, spacing: 9) {
                    Text("Your hash. Your hardware.")
                        .fleetFont(FleetLayout.isMac ? .largeTitle : .title, weight: .bold)
                        .tracking(-0.7)
                        .foregroundStyle(FleetTheme.ink)
                    Text(Self.heroTagline)
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                    Text("Version \(appVersion)")
                        .fleetFont(.caption, weight: .semibold, design: .monospaced)
                        .foregroundStyle(FleetTheme.accent)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

                Image("HashFleetLaunch")
                    .resizable()
                    .scaledToFit()
                    .frame(width: FleetLayout.isMac ? 222 : 126, height: FleetLayout.isMac ? 160 : 120)
                    .scaleEffect(1.22)
                    .accessibilityHidden(true)
            }
            .padding(FleetLayout.isMac ? 22 : 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { FleetWelcomeLighting(placement: .wideHero) }
            .clipShape(shape)
            .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("about.hero")
        }
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown"
    }

    private var privacySection: some View {
        FleetSettingsSection {
            FleetSettingsRow { Label("Direct connection to your miners", systemImage: "wifi") }
            FleetSettingsRow { Label("No Hash Fleet account or analytics", systemImage: "hand.raised") }
            FleetSettingsRow(showsSeparator: false) {
                Label("Miner addresses stay on this device", systemImage: FleetDeviceCopy.current.symbol)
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
            Button {
                if store.isDemo { store.clearDemo() } else { store.loadDemo() }
            } label: {
                MonitoringDestinationLabel(
                    title: store.isDemo ? "Leave demo and restore my fleet" : "Explore a sample fleet",
                    subtitle: store.isDemo ? "Return to your saved miners." : "Try the dashboard with sample readings.",
                    symbol: "sparkles", tint: .amber
                )
            }
            .buttonStyle(.plain)
            .fleetSettingsNavigationRow()
            .accessibilityIdentifier("about.demo")

            supportLink
                .fleetSettingsNavigationRow()
                .accessibilityIdentifier("about.support.link")
        } header: {
            sectionHeading("Explore & support", symbol: "heart")
        } footer: {
            note("Demo readings and controls run locally with sample data.")
        }
        .fleetSettingsSectionIdentifier("about.participation")
    }

    @ViewBuilder private var supportLink: some View {
        #if os(macOS)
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
            MonitoringDestinationLabel(
                title: "Support Hash Fleet",
                subtitle: "Help keep the independent project going.",
                symbol: "heart", tint: .indigo
            )
            #if os(macOS)
            Image(systemName: "chevron.right")
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityHidden(true)
            #endif
        }
        .contentShape(Rectangle())
    }

    private var monitoringSection: some View {
        FleetSettingsSection {
            FleetSettingsRow {
                MonitoringNoteRow(
                    symbol: "waveform", title: "Read-only snapshots and live readings",
                    message: "Fleet fetches a complete snapshot when opened. With Realtime miner readings enabled, "
                        + "supported miners stream while Fleet is active. Other miners use read-only HTTP. "
                        + "Turn Realtime off to use open and pull-to-refresh snapshots."
                )
            }
            FleetSettingsRow(showsSeparator: false) {
                MonitoringNoteRow(
                    symbol: "chart.xyaxis.line", title: "Charts and fleet totals",
                    message: "Session charts show the latest 360 observations. Fleet totals count online miners."
                )
            }
            #if os(iOS)
            FleetSettingsRow(showsSeparator: false) {
                MonitoringNoteRow(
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
            DisclosureGroup("Data providers") {
                VStack(alignment: .leading, spacing: 6) {
                    note(Self.publicDataNote)
                    FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 2,
                                         minimumColumnWidth: 120, spacing: 4) {
                        providerLink("mempool.space", destination: URL(string: "https://mempool.space/")!)
                        providerLink("Blockchair", destination: URL(string: "https://blockchair.com/")!)
                        providerLink("SoloFury", destination: URL(string: "https://solofury.com/")!)
                        providerLink("CKPool", destination: URL(string: "https://solo.ckpool.org/")!)
                    }
                }
                .padding(.vertical, 6)
            }
            .accessibilityIdentifier("about.dataProviders")

            DisclosureGroup("Pool account lookups") {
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

    private func providerLink(_ title: String, destination: URL) -> some View {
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
    }

    private var openSourceSection: some View {
        FleetSettingsSection {
            FleetSettingsRow {
                LabeledContent("License", value: "GPL-3.0")
                    .accessibilityRepresentation {
                        Text("License: GPL-3.0").accessibilityIdentifier("about.license")
                    }
            }
            FleetSettingsRow(showsSeparator: false) {
                Link(destination: URL(string: "https://github.com/bitaxeorg/ESP-Miner")!) {
                    Label("ESP-Miner firmware & community", systemImage: "arrow.up.right.square")
                }
            }
        } header: {
            sectionHeading("Open source", symbol: "chevron.left.forwardslash.chevron.right")
        } footer: {
            note(Self.independenceNote)
        }
    }

    private func sectionHeading(_ title: String, symbol: String) -> some View {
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
    }

    private func note(_ message: String) -> some View {
        Text(message)
            .fleetFont(.footnote)
            .foregroundStyle(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

#Preview("About") {
    NavigationStack { AboutView(store: FleetStore()) }
}
