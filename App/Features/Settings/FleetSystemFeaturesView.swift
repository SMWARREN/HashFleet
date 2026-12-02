import AppIntents
import SwiftUI
#if os(iOS)
import UIKit
#endif

struct FleetSystemFeaturesView: View {
    let sharesSavedReadings: Bool
    #if os(iOS)
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    #endif

    var body: some View {
        FleetSettingsList {
            shortcutsHero
            FleetSettingsSection {
                NavigationLink {
                    FleetSiriShortcutsView(sharesSavedReadings: sharesSavedReadings)
                } label: {
                    Label("Siri & Shortcuts guide", systemImage: "waveform")
                }
                .accessibilityIdentifier("systemFeatures.siriShortcuts")
            }
            .fleetSectionFullWidth()
            #if os(macOS)
            FleetSectionGrid(spacing: FleetLayout.sectionSpacing) {
                sharingSection
                launcherSection
            }
            .fleetSectionFullWidth()
            confirmedControls.fleetSectionFullWidth()
            #else
            sharingSection
            confirmedControls
            if #available(iOS 18, *) {
                launcherSection
            } else if UIDevice.current.userInterfaceIdiom == .phone {
                FleetSettingsSection { actionButtonSetupLink }
            }
            #endif
        }
        .fleetFont(.body)
        .scrollContentBackground(.hidden)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .fleetAppNavigation { $0.navigationTitle("Shortcuts & Controls") }
        .navigationBarTitleDisplayMode(.inline)
        .fleetPerformanceScreen("Shortcuts & Controls")
    }

    private var shortcutsHero: some View {
        FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Shortcuts & Controls")
                            .fleetFont(FleetLayout.isMac ? .largeTitle : .title, weight: .bold)
                            .tracking(-0.7)
                            .foregroundStyle(FleetTheme.ink)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("systemFeatures.title")
                        Text(introductionNote)
                            .fleetFont(.subheadline)
                            .foregroundStyle(FleetTheme.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Image(systemName: "square.stack.3d.up")
                        .font(.system(size: 23, weight: .semibold))
                        .foregroundStyle(FleetTheme.accent)
                        .frame(width: 48, height: 48)
                        .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 13))
                        .overlay {
                            RoundedRectangle(cornerRadius: 13)
                                .strokeBorder(FleetTheme.accent.opacity(0.35))
                                .allowsHitTesting(false)
                        }
                        .accessibilityHidden(true)
                }
                shortcutsControl
            }
            .padding(FleetLayout.isMac ? 20 : 16)
            .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
            .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
        }
    }

    private var shortcutsControl: some View {
        #if os(macOS)
        FleetMacOpenShortcutsButton(identifier: "systemFeatures.shortcuts")
        #else
        ShortcutsLink()
            .shortcutsLinkStyle(.automaticOutline)
            .accessibilityIdentifier("systemFeatures.shortcuts")
        #endif
    }

    private var sharingSection: some View {
        FleetSettingsSection {
            FleetSettingsRow(showsSeparator: false) {
                LabeledContent("Saved-reading access", value: sharingStatus)
                    .accessibilityRepresentation {
                        Text("Saved-reading access. \(sharingStatus)")
                            .accessibilityIdentifier("systemFeatures.sharing")
                    }
            }
            note(sharingNote)
        } header: {
            heading("Saved fleet summary", symbol: "lock.shield")
        }
        .fleetSettingsSectionIdentifier("systemFeatures.sharingGroup")
    }

    private var confirmedControls: some View {
        FleetSettingsSection {
            FleetSettingsRow { Label("Restart Fleet Miner", systemImage: "arrow.clockwise") }
            FleetSettingsRow { Label("Set Fleet Miner Frequency", systemImage: "speedometer") }
            FleetSettingsRow(showsSeparator: false) { Label("Set Fleet Miner Fan Speed", systemImage: "fan") }
        } header: {
            heading("Confirmed miner controls", symbol: "checkmark.shield")
        } footer: {
            VStack(alignment: .leading, spacing: 7) {
                note(
                    "Choose a saved miner and enter the exact MHz or fan percentage in Shortcuts. "
                        + "Each action checks the connection, authenticates your device, and asks you to confirm the target and change."
                )
                Text(
                    "Manual fan speed turns off automatic cooling. Unsafe frequency or cooling settings can overheat or damage hardware."
                )
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.warning)
                .fixedSize(horizontal: false, vertical: true)
                note("Hardware actions require a real fleet. Siri still asks for approval when Quick Confirmation is enabled.")
            }
        }
        .fleetSettingsSectionIdentifier("systemFeatures.minerControls")
    }

    private var launcherSection: some View {
        FleetSettingsSection {
            HStack(spacing: 12) {
                FleetBrandMark(size: 30)
                note(launcherNote)
            }
            FleetSettingsRow(showsSeparator: false) { openFleetControl }
            #if os(iOS)
            if UIDevice.current.userInterfaceIdiom == .phone {
                FleetSettingsRow(showsSeparator: false) { actionButtonSetupLink }
            }
            #endif
        } header: {
            heading(launcherTitle, symbol: launcherSymbol)
        } footer: {
            #if os(iOS)
            note("Opening Hash Fleet may require your device to be unlocked.")
            #endif
        }
        .fleetSettingsSectionIdentifier("systemFeatures.launcherGroup")
    }

    #if os(iOS)
    private var actionButtonSetupLink: some View {
        NavigationLink {
            FleetActionButtonSetupView()
        } label: {
            Label("Action Button setup", systemImage: "iphone")
        }
        .accessibilityIdentifier("systemFeatures.actionButtonSetup")
    }
    #endif

    @ViewBuilder private var openFleetControl: some View {
        #if os(macOS)
        openFleetButton.buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
        #else
        if #available(iOS 26, *), !reduceTransparency {
            openFleetButton.buttonStyle(.glass)
        } else {
            openFleetButton.buttonStyle(.bordered)
        }
        #endif
    }

    private var openFleetButton: some View {
        Button(intent: OpenFleetIntent()) {
            Label("Open Hash Fleet", systemImage: "arrow.up.forward.app")
                .frame(minHeight: 44)
                .padding(.horizontal, 12)
        }
        .accessibilityHint("Returns to your fleet dashboard")
        .accessibilityIdentifier("systemFeatures.openFleet")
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
    private let introductionNote = "Open Hash Fleet from Shortcuts and set up confirmed actions for saved miners."
    private let sharingStatus = "On iPhone and iPad"
    private let sharingNote = "Enable Share fleet readings in App settings › Widgets on the iPhone or iPad that runs the saved-summary shortcut."
    private let launcherTitle = "Fleet launcher"
    private let launcherSymbol = "macwindow"
    private let launcherNote = "Try the same shortcut here to return to your fleet dashboard."
    #else
    private let introductionNote = "Open your fleet, read a saved summary, or set up confirmed miner actions with Siri and Shortcuts."
    private var sharingStatus: String { sharesSavedReadings ? "Sharing enabled" : "Off" }
    private let sharingNote = "The summary uses the same read-only cache as widgets. It requires device authentication "
        + "and includes only hashrate, power, counts, and the saved time. Stale and sample readings are labeled. "
        + "Manage access in App settings › Widgets."
    private let launcherTitle = "Control Center & Lock Screen"
    private let launcherSymbol = "switch.2"
    private let launcherNote = "In Control Center, touch and hold, then choose Add a Control. "
        + "On the Lock Screen, touch and hold, tap Customize, then replace either bottom control with Open Hash Fleet."
    #endif
}

#if os(iOS)
private struct FleetActionButtonSetupView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var stepSize = 32.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                introduction
                instructions
                launcher
            }
            .frame(maxWidth: 480)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
        }
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .navigationTitle("Action Button setup")
        .navigationBarTitleDisplayMode(.inline)
        .fleetPerformanceScreen("Action Button setup")
    }

    private var introduction: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 9) {
                Text("Open Hash Fleet")
                    .fleetFont(.title, weight: .bold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("actionButtonSetup.title")
                Text("Press and hold the Action Button to jump straight to your fleet dashboard.")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)

            if !typeSize.isAccessibilitySize { phoneIllustration }
        }
        .padding(18)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.32)).allowsHitTesting(false) }
    }

    private var phoneIllustration: some View {
        let phone = RoundedRectangle(cornerRadius: 15, style: .continuous)

        return ZStack {
            phone.fill(FleetTheme.raised)
            phone.strokeBorder(FleetTheme.controlBorder, lineWidth: 2)
            Capsule()
                .fill(FleetTheme.ink.opacity(0.85))
                .frame(width: 20, height: 5)
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, 9)

            Image(systemName: "fan.fill")
                .font(.system(size: 23, weight: .semibold))
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 42, height: 42)
                .background(FleetTheme.canvas, in: Circle())
                .overlay { Circle().strokeBorder(FleetTheme.accent.opacity(0.27)) }
        }
        .frame(width: 68, height: 116)
        .overlay(alignment: .topLeading) {
            ZStack {
                Circle().strokeBorder(FleetTheme.accent.opacity(0.18))
                    .frame(width: 30, height: 30)
                Circle().strokeBorder(FleetTheme.accent.opacity(0.32))
                    .frame(width: 22, height: 22)
                Capsule().fill(FleetTheme.accent)
                    .frame(width: 5, height: 15)
            }
            .offset(x: -13, y: 14)
        }
        .padding(.leading, 13)
        .accessibilityHidden(true)
    }

    private var instructions: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Assign the Action Button")
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.ink)
                .accessibilityAddTraits(.isHeader)

            FleetSettingsCard {
                step(1, "Open iPhone Settings", "On an iPhone with an Action Button, tap Action Button in Settings.")
                Divider()
                if #available(iOS 18, *) {
                    step(2, "Choose a control", "Swipe to Controls, then tap the choice below it.")
                    Divider()
                    step(3, "Select Open Hash Fleet", "Find it under Hash Fleet in the control picker.")
                } else {
                    step(2, "Choose a shortcut", "Swipe to Shortcut, then tap Choose a Shortcut.")
                    Divider()
                    step(3, "Select Open Hash Fleet", "Look for Open Hash Fleet in the shortcut picker.")
                }
            }

            if #available(iOS 18, *) {
                Text("You can also swipe to Shortcut, tap Choose a Shortcut, and pick Open Hash Fleet.")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func step(_ number: Int, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number, format: .number)
                .fleetFont(.subheadline, weight: .bold)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: stepSize, height: stepSize)
                .background(FleetTheme.accent.opacity(0.12), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                Text(detail)
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var launcher: some View {
        VStack(spacing: 8) {
            Button(intent: OpenFleetIntent()) {
                Label("Try opening Hash Fleet", systemImage: "arrow.up.forward.app")
            }
            .buttonStyle(FleetPrimaryButtonStyle())
            .accessibilityHint("Returns to your fleet dashboard")
            .accessibilityIdentifier("actionButtonSetup.tryLauncher")

            Text("Your iPhone may ask you to unlock before opening Hash Fleet.")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }
}
#endif

#Preview("Shortcuts & controls") {
    NavigationStack {
        FleetSystemFeaturesView(sharesSavedReadings: false)
    }
}
