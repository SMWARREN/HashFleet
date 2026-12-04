import SwiftUI

struct FleetSplashMinerArtwork: View {
    let size: CGFloat
    let showsLighting: Bool
    let animates: Bool

    @Environment(\.colorScheme) private var colorScheme
    @State private var poweredUp = false

    private var moving: Bool { animates && poweredUp }
    private var powerAnimation: Animation? {
        animates ? .easeInOut(duration: 0.60).repeatForever(autoreverses: true) : nil
    }

    var body: some View {
        Color.clear
            .frame(width: size, height: size)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isImage)
            .accessibilityLabel("Hash Fleet miner")
            .accessibilityIdentifier("launch.miner")
            .overlay {
                miner
                    .frame(width: size, height: size)
                    .scaleEffect(moving ? 1.09 : 1)
                    .offset(y: moving ? -size * 0.035 : 0)
                    .animation(powerAnimation, value: moving)
                    .accessibilityHidden(true)
            }
            .background {
                aperture
                    .opacity(showsLighting ? 1 : 0)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
            .task(id: animates) { poweredUp = animates }
    }

    @ViewBuilder private var miner: some View {
        if animates, let data = FleetArtLoop.brand.loopData {
            AnimatedWebPImage(
                data: data, isPlaying: true,
                displaySize: CGSize(width: size, height: size),
                posterName: FleetArtLoop.brand.staticImageName
            )
        } else {
            Image(FleetArtLoop.brand.staticImageName)
                .renderingMode(.original)
                .resizable()
                .scaledToFit()
        }
    }

    private var aperture: some View {
        let isDark = colorScheme == .dark
        let amber = FleetWelcomeLighting.amber
        let ringInk = isDark ? amber : FleetTheme.accent
        return ZStack {
            Circle()
                .fill(RadialGradient(
                    colors: [amber.opacity(isDark ? 0.27 : 0.18), amber.opacity(isDark ? 0.08 : 0.07), .clear],
                    center: .center, startRadius: size * 0.16, endRadius: size * 0.82
                ))
                .frame(width: size * 1.64, height: size * 1.64)
                .scaleEffect(moving ? 1.08 : 1)
                .opacity(moving ? 1 : 0.76)
                .animation(powerAnimation, value: moving)

            Circle()
                .strokeBorder(FleetTheme.ink.opacity(0.10), lineWidth: 1)
                .frame(width: size * 1.08, height: size * 1.08)

            Circle()
                .strokeBorder(ringInk.opacity(isDark ? 0.22 : 0.17), lineWidth: 1)
                .frame(width: size * 1.36, height: size * 1.36)

            if animates {
                Circle()
                    .strokeBorder(ringInk.opacity(isDark ? 0.55 : 0.40), lineWidth: 1.5)
                    .frame(width: size * 1.12, height: size * 1.12)
                    .scaleEffect(moving ? 1.34 : 1)
                    .opacity(moving ? 0 : 0.85)
                    .animation(.easeOut(duration: 1.10).repeatForever(autoreverses: false), value: moving)
            }

            Circle()
                .trim(from: 0, to: 0.29)
                .stroke(
                    AngularGradient(colors: [
                        ringInk.opacity(isDark ? 0.95 : 0.73),
                        ringInk.opacity(0.04)
                    ], center: .center, startAngle: .zero, endAngle: .degrees(105)),
                    style: StrokeStyle(lineWidth: 2, lineCap: .round)
                )
                .frame(width: size * 1.36, height: size * 1.36)
                .rotationEffect(.degrees(moving ? 557 : 197))
                .animation(animates ? .linear(duration: 2.8).repeatForever(autoreverses: false) : nil, value: moving)

            Circle()
                .trim(from: 0, to: 0.13)
                .stroke(ringInk.opacity(isDark ? 0.52 : 0.30), style: StrokeStyle(lineWidth: 1, lineCap: .round))
                .frame(width: size * 1.08, height: size * 1.08)
                .rotationEffect(.degrees(moving ? -336 : 24))
                .animation(animates ? .linear(duration: 2.3).repeatForever(autoreverses: false) : nil, value: moving)
        }
    }
}
