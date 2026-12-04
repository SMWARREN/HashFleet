import SwiftUI

struct FleetWelcomeHero: View {
    let width: CGFloat
    let reduceMotion: Bool
    let addMiner: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isWide: Bool { width >= 670 && dynamicTypeSize <= .xLarge }
    private var inset: CGFloat { isWide ? 30 : 18 }
    private var artWidth: CGFloat {
        let innerWidth = max(0, width - 2 * inset)
        return isWide ? min(416, (innerWidth - 28) * 0.52) : min(254, innerWidth)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        Group {
            if isWide {
                HStack(spacing: 28) {
                    message
                        .frame(maxWidth: 440, alignment: .leading)
                    artwork
                        .frame(maxWidth: .infinity)
                }
            } else {
                VStack(spacing: 4) {
                    artwork
                    message
                }
            }
        }
        .padding(.horizontal, inset)
        .padding(.top, isWide ? 26 : 12)
        .padding(.bottom, isWide ? 26 : 16)
        .frame(maxWidth: .infinity)
        .background {
            FleetWelcomeLighting(placement: isWide ? .wideHero : .hero)
                .clipShape(shape)
        }
        .overlay {
            shape.strokeBorder(
                LinearGradient(
                    stops: [
                        .init(color: FleetWelcomeLighting.amber.opacity(colorScheme == .dark ? 0.56 : 0.42), location: 0),
                        .init(color: FleetTheme.ink.opacity(0.14), location: 0.38),
                        .init(color: FleetTheme.ink.opacity(0.14), location: 0.68),
                        .init(color: FleetWelcomeLighting.amber.opacity(colorScheme == .dark ? 0.38 : 0.30), location: 1)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1
            )
            .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding.hero")
    }

    private var artwork: some View {
        VStack(spacing: 0) {
            BitsySays(
                mood: .wave,
                message: greeting,
                size: 104,
                offersGreetingAction: !reduceMotion,
                forceReduceMotion: reduceMotion,
                usesWelcomeBubble: true
            )
            .accessibilityIdentifier("onboarding.bitsy")

            FleetLoadAnimatedArt(
                loop: .fleetCluster,
                size: CGSize(width: artWidth, height: artWidth * 683 / 1024),
                verticalCrop: isWide ? 18 : 23,
                isEnabled: !reduceMotion,
                accessibilityIdentifier: "onboarding.minerCluster"
            )
            .background {
                Ellipse()
                    .fill(FleetWelcomeLighting.amber.opacity(colorScheme == .dark ? 0.32 : 0.26))
                    .frame(width: artWidth * 0.83, height: artWidth * 0.14)
                    .blur(radius: 18)
                    .offset(y: artWidth * 0.20)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var greeting: String {
        if reduceMotion { return "Hi, I'm Bitsy! I'll help you get your first miner set up." }
        #if os(macOS)
        return "Hi, I'm Bitsy! Click me for a little hop."
        #else
        return "Hi, I'm Bitsy! Tap me for a little hop."
        #endif
    }

    private var message: some View {
        VStack(alignment: .leading, spacing: isWide ? 16 : 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Your miners.")
                    .foregroundStyle(FleetTheme.ink)
                Text("One clear view.")
                    .foregroundStyle(colorScheme == .dark ? FleetWelcomeLighting.amber : FleetTheme.accent)
            }
            .font(.system(
                size: FleetTypography.pointSize(for: isWide ? .largeTitle : .title, category: dynamicTypeSize) * 1.22,
                weight: .bold
            ))
            .tracking(-0.9)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, isWide ? 0 : 5)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            Text(
                "Connect compatible open-source miners on your network. See hashrate and temperatures, then "
                    + "review each settings change before it is sent."
            )
            .fleetFont(isWide ? .body : .callout)
            .foregroundStyle(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, isWide ? 0 : 5)

            Button("Connect your first miner", systemImage: "plus", action: addMiner)
                .buttonStyle(FleetPrimaryButtonStyle(tone: .darkPanel))
                .frame(maxWidth: isWide ? 315 : .infinity, alignment: .leading)
                .accessibilityIdentifier("dashboard.connectFirstMiner")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
