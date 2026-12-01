import SwiftUI

struct AddMinerIntro: View {
    let isWide: Bool
    let isShort: Bool
    let isHardware: Bool
    let isScanning: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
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
                    let layout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                        : AnyLayout(HStackLayout(spacing: 6))
                    layout {
                        heading
                        artwork
                    }
                    greeting
                }
            }
        }
        .padding(isWide ? 24 : (isShort ? 12 : 16))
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
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 6) {
            Capsule()
                .fill(FleetWelcomeLighting.amber)
                .frame(width: 28, height: 3)
                .accessibilityHidden(true)
            Text(isHardware ? "Connect a miner" : "Connect XMRig")
                .font(.system(
                    size: FleetTypography.pointSize(for: isWide ? .largeTitle : .title, category: dynamicTypeSize),
                    weight: .bold
                ))
                .tracking(-0.7)
                .accessibilityAddTraits(.isHeader)
            Text("See its hashrate, temperatures, and status.")
                .fleetFont(.subheadline)
                .foregroundStyle(FleetTheme.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var greeting: some View {
        BitsySays(
            mood: .thinking,
            message: isHardware
                ? "I can find miners nearby, or you can enter an address."
                : "Use the XMRig HTTP API to read status and review pause or resume commands.",
            size: isWide ? 68 : (isShort ? 44 : 56),
            usesWelcomeBubble: true
        )
        .accessibilityIdentifier("addMiner.bitsy")
    }

    private var artwork: some View {
        let width: CGFloat = isWide ? 264 : (isShort ? 104 : 144)
        return FleetLoadAnimatedArt(
            loop: .fleetCluster,
            size: CGSize(width: width, height: width * 683 / 1024),
            verticalCrop: isWide ? 14 : 8,
            isForcePlaying: isScanning,
            accessibilityIdentifier: "addMiner.minerCluster"
        )
    }
}
