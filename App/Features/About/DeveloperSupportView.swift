import SwiftUI

enum FleetSupportRoute: Hashable {
    case page
}

/// A discoverable internal page, not an automatic payment redirect.
struct DeveloperSupportView: View {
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

    var body: some View {
        FleetSettingsList {
            supportHero
            if let tipJarService {
                DeveloperTipJarSection(service: tipJarService).fleetSectionFullWidth()
            } else {
                DeveloperSupportSection(showsUnavailableMessage: true, availability: availability) { failure in
                    supportFailure = failure
                }
                .fleetSectionFullWidth()
            }
            communitySection.fleetSectionFullWidth()
        }
        .fleetFont(.body)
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
    }

    private var supportHero: some View {
        FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                : AnyLayout(HStackLayout(spacing: 14))
            layout {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Support independent development")
                        .fleetFont(FleetLayout.isMac ? .largeTitle : .title2, weight: .bold)
                        .tracking(-0.5)
                        .foregroundStyle(FleetTheme.ink)
                    Text("Optional tips help maintain Hash Fleet and fund open-source development. Every feature is available to everyone.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image("BitsyWave")
                    .resizable()
                    .scaledToFit()
                    .frame(width: FleetLayout.isMac ? 174 : 99, height: FleetLayout.isMac ? 132 : 110)
                    .accessibilityHidden(true)
            }
            .padding(FleetLayout.isMac ? 22 : 16)
            .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
            .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("support.introduction")
        }
    }

    private var communitySection: some View {
        FleetSettingsSection {
            communityLink("View the source", note: "Browse Hash Fleet on GitHub.", symbol: "chevron.left.forwardslash.chevron.right",
                          destination: URL(string: "https://github.com/SMWARREN/HashFleet")!, identifier: "support.source")
            communityLink("Report an issue", note: "Send feedback to the project on GitHub.", symbol: "text.bubble",
                          destination: URL(string: "https://github.com/SMWARREN/HashFleet/issues")!, identifier: "support.issues")
        } header: {
            Label("Other ways to help", systemImage: "person.2")
                .labelStyle(.titleAndIcon)
                .fleetFont(.headline)
        }
    }

    private func communityLink(_ title: String, note: String, symbol: String, destination: URL, identifier: String) -> some View {
        Link(destination: destination) {
            HStack(spacing: 8) {
                MonitoringDestinationLabel(title: title, subtitle: note, symbol: symbol, tint: .indigo)
                Image(systemName: "arrow.up.right")
                    .fleetFont(.caption, weight: .semibold)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fleetSettingsNavigationRow()
        .accessibilityIdentifier(identifier)
    }
}
