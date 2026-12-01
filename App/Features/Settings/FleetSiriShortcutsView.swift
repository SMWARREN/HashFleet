import AppIntents
import SwiftUI
#if os(macOS)
import AppKit
#endif

struct FleetSiriShortcutsView: View {
    let sharesSavedReadings: Bool

    @Environment(\.dynamicTypeSize) private var typeSize
    #if os(iOS)
    @State private var showsMinerShortcuts = false
    #endif

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 19) {
                introduction
                #if os(macOS)
                FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 2,
                                     minimumColumnWidth: 300, spacing: FleetLayout.sectionSpacing) {
                    voiceExamples
                    minerShortcuts
                }
                savedReadings
                #else
                voiceExamples
                savedReadings
                minerShortcuts
                #endif
            }
            #if os(macOS)
            .fleetPageContainer()
            #else
            .frame(maxWidth: 480)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
            #endif
        }
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .navigationTitle("Siri & Shortcuts")
        .navigationBarTitleDisplayMode(.inline)
        .fleetPerformanceScreen("Siri & Shortcuts")
    }

    private var introduction: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your fleet, hands-free")
                        .fleetFont(FleetLayout.isMac ? .title : .title2, weight: .bold)
                        .foregroundStyle(FleetTheme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(FleetLayout.isMac ? "Open your fleet dashboard with Siri or add Hash Fleet actions in Shortcuts."
                         : "Open the dashboard or hear the last saved readings with Siri.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

                if !typeSize.isAccessibilitySize {
                    symbol("waveform", size: 60)
                        .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(FleetTheme.accent.opacity(0.28)) }
                }
            }

            #if os(macOS)
            FleetMacOpenShortcutsButton(identifier: "siriShortcuts.openGallery")
            #else
            ShortcutsLink()
                .shortcutsLinkStyle(.automaticOutline)
                .accessibilityHint("Opens the Hash Fleet collection in Shortcuts")
                .accessibilityIdentifier("siriShortcuts.openGallery")
            #endif
        }
        .padding(FleetLayout.isMac ? 20 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.32)).allowsHitTesting(false) }
    }

    @ViewBuilder private var voiceExamples: some View {
        #if os(macOS)
        MinerControlsCard(fillsHeight: true) {
            Text("Try asking Siri")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            phrase("Open Hash Fleet", "Open my fleet in Hash Fleet", icon: "fan.fill")
            Text("When editing a shortcut, choose Apps, then Hash Fleet to find its actions.")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        #else
        VStack(alignment: .leading, spacing: 8) {
            Text("Try asking Siri")
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.ink)
                .accessibilityAddTraits(.isHeader)

            FleetSettingsCard {
                phrase("Open Hash Fleet", "Open my fleet in Hash Fleet", icon: "fan.fill")
                Divider()
                phrase("Saved fleet summary", "Read my last saved fleet summary in Hash Fleet",
                       icon: "gauge.with.dots.needle.67percent")
            }
        }
        #endif
    }

    private func phrase(_ title: String, _ example: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            symbol(icon, size: 36)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                Text("“\(example)”")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var savedReadings: some View {
        FleetSettingsCard {
            #if os(macOS)
            Label("Saved fleet summary on iPhone and iPad", systemImage: "lock.shield")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            Text("Enable Share fleet readings in App Settings → Widgets on the iPhone or iPad that runs this shortcut.")
                .fleetFont(.subheadline)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            #else
            LabeledContent {
                Text(sharesSavedReadings ? "On" : "Off")
                    .foregroundStyle(FleetTheme.secondary)
            } label: {
                Label("Saved-reading access", systemImage: "lock.shield")
                    .foregroundStyle(FleetTheme.ink)
            }
            .fleetFont(.subheadline, weight: .semibold)
            .accessibilityRepresentation {
                Text(sharesSavedReadings ? "Saved-reading access. On" : "Saved-reading access. Off")
                    .accessibilityIdentifier("siriShortcuts.readingAccess")
            }

            Text("The summary uses saved fleet readings and requires device authentication. Manage access under App Settings → Widgets.")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            #endif
        }
    }

    @ViewBuilder private var minerShortcuts: some View {
        #if os(macOS)
        MinerControlsCard(fillsHeight: true) {
            Label("Miner shortcuts", systemImage: "checkmark.shield")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            minerShortcutList
        }
        #else
        FleetSettingsCard {
            DisclosureGroup(isExpanded: $showsMinerShortcuts) {
                minerShortcutList.padding(.top, 10)
            } label: {
                Label("Miner shortcuts", systemImage: "checkmark.shield")
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                    .frame(minHeight: 24)
            }
            .accessibilityIdentifier("siriShortcuts.minerActions")
        }
        #endif
    }

    private var minerShortcutList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Restart Miner", systemImage: "arrow.clockwise.circle.fill")
            Label("Set Miner Frequency", systemImage: "speedometer")
            Label("Set Miner Fan Speed", systemImage: "fanblades.fill")
            Text("These shortcuts require a saved miner, device authentication, and confirmation before a hardware change.")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
        }
        .fleetFont(.subheadline)
        .foregroundStyle(FleetTheme.ink)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func symbol(_ name: String, size: CGFloat) -> some View {
        Image(systemName: name)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(FleetTheme.accent)
            .frame(width: size, height: size)
            .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: size / 4))
            .accessibilityHidden(true)
    }
}

#if os(macOS)
struct FleetMacOpenShortcutsButton: View {
    let identifier: String
    @State private var shortcutsUnavailable = false

    var body: some View {
        Button {
            shortcutsUnavailable = !openShortcuts()
        } label: {
            Label("Open Shortcuts", systemImage: "arrow.up.forward.app")
        }
        .buttonStyle(FleetPrimaryButtonStyle(size: .compact))
        .accessibilityIdentifier(identifier)
        .sheet(isPresented: $shortcutsUnavailable) {
            FleetAcknowledgementSheet(
                title: "Couldn’t open Shortcuts", context: "Hash Fleet actions", symbol: "square.stack.3d.up",
                message: "Open Shortcuts from Applications. In the shortcut editor, choose Apps → Hash Fleet to find the available actions.",
                identifier: "shortcutsUnavailable"
            )
        }
    }

    private func openShortcuts() -> Bool {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--ui-testing"), arguments.contains("--ui-test-shortcuts-unavailable") {
            return false
        }
        #endif
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.shortcuts") else {
            return false
        }
        return NSWorkspace.shared.open(url)
    }
}
#endif
