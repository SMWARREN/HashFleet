#if HASHFLEET_DESKTOP_ADAPTER
import HashFleetCore
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation

enum FleetSupportRoute: Hashable {
    case page
}

/// A discoverable internal page, not an automatic payment redirect.
struct DeveloperSupportView: View {
    #if HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.desktopTextScale) private var textScale
    #else
    @State private var availability: DeveloperSupportAvailability
    @State private var tipJarService: DeveloperTipJarService?
    @State private var supportFailure: DeveloperSupportFailure?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.fleetStandalonePage) private var standalonePage
    @Environment(\.dynamicTypeSize) private var typeSize

    init(availability: DeveloperSupportAvailability = .init()) {
        _availability = State(initialValue: availability)
        #if DEBUG
        if DeveloperTipJarSection.requestedUITestOutcome != nil {
            _tipJarService = State(initialValue: DeveloperTipJarService(startUpdatesListener: false))
            return
        }
        #endif
        if availability.usesNativeTipJar {
            _tipJarService = State(initialValue: DeveloperTipJarService.shared)
        } else {
            _tipJarService = State(initialValue: nil)
        }
    }
    #endif

    var body: some View {
        FleetSettingsList {
            supportHero
            #if HASHFLEET_DESKTOP_ADAPTER
            // A Windows checkout policy is not implied by the Apple storefront rules.
            FleetSettingsSection("Thank you for being here") {
                FleetSettingsRow { Text(DeveloperSupport.explanation) }
                FleetSettingsRow(showsSeparator: false) {
                    Text("Tipping is not available in this Windows build. You can still share the project or report an issue.")
                        .fleetFont(.footnote)
                        .fleetOverviewInk(FleetTheme.secondary)
                        .fleetOverviewID("support.unavailable")
                }
            }
            communitySection
            #else
            if let tipJarService {
                DeveloperTipJarSection(service: tipJarService).fleetSectionFullWidth()
            } else {
                DeveloperSupportSection(showsUnavailableMessage: true, availability: availability) { failure in
                    supportFailure = failure
                }
                .fleetSectionFullWidth()
            }
            communitySection.fleetSectionFullWidth()
            #endif
        }
        .fleetFont(.body)
        #if HASHFLEET_DESKTOP_ADAPTER
        .background(FleetTheme.canvas)
        #else
        .scrollContentBackground(.hidden)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .fleetAppNavigation { $0.navigationTitle("Support Hash Fleet") }
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("support.page")
        .sheet(item: $supportFailure) { failure in
            switch failure {
            case .checkout:
                FleetAcknowledgementSheet(
                    title: "Couldn’t open PayPal",
                    context: "Support Hash Fleet",
                    symbol: "arrow.up.right.square",
                    message: "No payment was sent by Hash Fleet. You can try opening PayPal again from the support page.",
                    identifier: "support.checkoutFailure"
                )
            case .copyAddress(let destination):
                FleetAcknowledgementSheet(
                    title: "Couldn’t copy address",
                    context: "\(destination.name) (\(destination.rawValue))",
                    symbol: "doc.on.doc",
                    message: "Try copying the address again from the support page. No wallet was opened and no payment was sent.",
                    identifier: "support.copyFailure"
                )
            }
        }
        .toolbar {
            if !standalonePage {
                ToolbarItem(placement: FleetToolbarLocation.trailing) {
                    Button("Done") { dismiss() }
                        .fleetToolbarButton()
                        .foregroundStyle(FleetTheme.accent)
                        .accessibilityIdentifier("support.done")
                }
                .fleetUnadornedToolbarBackground()
            }
        }
        // Loading belongs to the page, not an offscreen lazy settings section.
        .task(id: scenePhase) {
            await availability.observe(while: scenePhase)
        }
        .fleetPerformanceScreen("Support")
        #endif
    }

    private var supportHero: some View {
        FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopOverviewAxis(stacked: textScale >= 1.4, rowSpacing: 14, stackSpacing: 10) { supportHeroContent }
                .padding(22)
                .fleetCard(padding: 0, border: FleetWelcomeLighting.amber.opacity(0.30), cornerRadius: 24)
            #else
            let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                : AnyLayout(HStackLayout(spacing: 14))
            layout { supportHeroContent }
            .padding(FleetLayout.isMac ? 22 : 16)
            .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
            .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("support.introduction")
            #endif
        }
    }

    @ViewBuilder private var supportHeroContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Support independent development")
                .fleetFont(FleetLayout.isMac ? .largeTitle : .title2, weight: .bold)
                #if HASHFLEET_DESKTOP_ADAPTER
                .fleetOverviewID("support.introduction", heading: true)
                #else
                .tracking(-0.5)
                #endif
                .fleetOverviewInk(FleetTheme.ink)
            Text("Optional tips help maintain Hash Fleet and fund open-source development. Every feature is available to everyone.")
                .fleetFont(.subheadline)
                .fleetOverviewInk(FleetTheme.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopBundledArtwork(resource: "BitsyWave", width: 174, height: 132)
        #else
        Image("BitsyWave")
            .resizable()
            .scaledToFit()
            .frame(width: FleetLayout.isMac ? 174 : 99, height: FleetLayout.isMac ? 132 : 110)
            .accessibilityHidden(true)
        #endif
    }

    private var communitySection: some View {
        FleetSettingsSection {
            communityLink("View the source", note: "Browse Hash Fleet on GitHub.", symbol: "chevron.left.forwardslash.chevron.right",
                          destination: URL(string: "https://github.com/SMWARREN/HashFleet")!, identifier: "support.source")
            communityLink("Report an issue", note: "Send feedback to the project on GitHub.", symbol: "text.bubble",
                          destination: URL(string: "https://github.com/SMWARREN/HashFleet/issues")!, identifier: "support.issues")
        } header: {
            #if HASHFLEET_DESKTOP_ADAPTER
            Text("Other ways to help").fleetFont(.headline)
            #else
            Label("Other ways to help", systemImage: "person.2")
                .labelStyle(.titleAndIcon)
                .fleetFont(.headline)
            #endif
        }
    }

    @ViewBuilder private func communityLink(_ title: String, note: String, symbol: String, destination: URL, identifier: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopSettingsLink(destination: destination, title: title, identifier: identifier) {
            communityLabel(title, note: note, symbol: symbol)
        }
        .fleetSettingsNavigationRow()
        #else
        Link(destination: destination) {
            communityLabel(title, note: note, symbol: symbol)
        }
        .buttonStyle(.plain)
        .fleetSettingsNavigationRow()
        .accessibilityIdentifier(identifier)
        #endif
    }

    private func communityLabel(_ title: String, note: String, symbol: String) -> some View {
        HStack(spacing: 8) {
            aboutDestinationLabel(title: title, subtitle: note, symbol: symbol, tint: .indigo)
            #if HASHFLEET_DESKTOP_ADAPTER
            FleetOverviewGlyph(kind: .exit, tint: FleetTheme.secondary, size: 12)
            #else
            Image(systemName: "arrow.up.right")
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityHidden(true)
            #endif
        }
        #if !HASHFLEET_DESKTOP_ADAPTER
        .contentShape(Rectangle())
        #endif
    }
}
