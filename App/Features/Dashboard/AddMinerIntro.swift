#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#else
import SwiftUI
#endif

struct AddMinerIntro: View {
    let isWide: Bool
    let isShort: Bool
    let isHardware: Bool
    let isScanning: Bool
    #if HASHFLEET_DESKTOP_ADAPTER
    let allowsDeviceConnections: Bool
    @Environment(\.desktopTextScale) private var textScale

    private var usesExpandedText: Bool { textScale >= FleetTypography.expandedTextScale }
    #else
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    #endif

    var body: some View {
        #if !HASHFLEET_DESKTOP_ADAPTER
        let shape = RoundedRectangle(cornerRadius: 22)
        #endif
        Group {
            if isWide {
                HStack(spacing: 24) {
                    VStack(alignment: .leading, spacing: 12) {
                        heading
                        greeting
                    }
                    artwork
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    compactHeading
                    greeting
                }
            }
        }
        .padding(isWide ? 24 : (isShort ? 12 : 16))
        #if HASHFLEET_DESKTOP_ADAPTER
        .background { FleetWelcomeLighting(placement: .wideHero) }
        .fleetOverviewID("addMiner.intro")
        #else
        .background {
            FleetWelcomeLighting(placement: .wideHero)
                .clipShape(shape)
        }
        .overlay {
            shape.strokeBorder(
                LinearGradient(
                    colors: [FleetWelcomeLighting.amber.opacity(0.42), FleetTheme.ink.opacity(0.12),
                             FleetWelcomeLighting.amber.opacity(0.30)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            )
            .allowsHitTesting(false)
        }
        #endif
    }

    private var compactHeading: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopOverviewAxis(stacked: usesExpandedText, rowSpacing: 6, stackSpacing: 4) {
            heading
            artwork
        }
        #else
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 6))
        return layout {
            heading
            artwork
        }
        #endif
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 6) {
            Capsule()
                .fill(FleetWelcomeLighting.amber)
                .frame(width: 28, height: 3)
                #if HASHFLEET_DESKTOP_ADAPTER
                .desktopDecorativeArtwork()
                #else
                .accessibilityHidden(true)
                #endif
            Text(isHardware ? "Connect a miner" : "Connect XMRig")
                #if HASHFLEET_DESKTOP_ADAPTER
                .desktopSidebarText(id: "addMiner.introHeading", isHeading: true)
                .fleetFont(isWide ? .largeTitle : .title, weight: .bold)
                #else
                .font(.system(
                    size: FleetTypography.pointSize(for: isWide ? .largeTitle : .title, category: dynamicTypeSize),
                    weight: .bold
                ))
                .tracking(-0.7)
                .accessibilityAddTraits(.isHeader)
                #endif
            Text("See its hashrate, temperatures, and status.")
                .fleetFont(.subheadline)
                .fleetOverviewInk(FleetTheme.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var greetingMessage: String {
        #if HASHFLEET_DESKTOP_ADAPTER
        guard allowsDeviceConnections else { return "Connections are disabled in this offline preview." }
        #endif
        return isHardware
            ? "I can find miners nearby, or you can enter an address."
            : "Use the XMRig HTTP API to read status and review pause or resume commands."
    }

    private var greeting: some View {
        let size = isWide ? 68 : (isShort ? 44 : 56)
        #if HASHFLEET_DESKTOP_ADAPTER
        return DesktopOverviewAxis(stacked: usesExpandedText, rowSpacing: 9, stackSpacing: 4) {
            DesktopBundledArtwork(resource: "BitsyThinking", width: Double(size), height: Double(size))
            Text(greetingMessage)
                .desktopTextAccessibility(id: "addMiner.bitsy")
                .fleetFont(.subheadline, weight: .medium)
                .fleetOverviewInk(FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .fleetCard(padding: 10, border: FleetTheme.accent.opacity(0.80), cornerRadius: 16)
        }
        #else
        return BitsySays(
            mood: .thinking,
            message: greetingMessage,
            size: CGFloat(size),
            usesWelcomeBubble: true
        )
        .accessibilityIdentifier("addMiner.bitsy")
        #endif
    }

    private var artwork: some View {
        let width: CGFloat = isWide ? 264 : (isShort ? 104 : 144)
        #if HASHFLEET_DESKTOP_ADAPTER
        return DesktopFleetLoadAnimatedArt(
            size: CGSize(width: width, height: width * 683 / 1024),
            verticalCrop: isWide ? 14 : 8,
            isForcePlaying: isScanning,
            accessibilityIdentifier: "addMiner.minerCluster"
        )
        #else
        return FleetLoadAnimatedArt(
            loop: .fleetCluster,
            size: CGSize(width: width, height: width * 683 / 1024),
            verticalCrop: isWide ? 14 : 8,
            isForcePlaying: isScanning,
            accessibilityIdentifier: "addMiner.minerCluster"
        )
        #endif
    }
}
