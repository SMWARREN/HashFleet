import SwiftUI

struct FleetCelebrationArtwork: View {
    let isBlock: Bool
    let isWide: Bool
    let appeared: Bool
    let reduceMotion: Bool
    let hopTrigger: Int
    let confettiStart: Date?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let side: CGFloat = isWide ? 245 : (typeSize.isAccessibilitySize ? 118 : 192)
        mascot(side: side)
            .frame(maxWidth: .infinity)
            .frame(height: isWide ? 280 : (typeSize.isAccessibilitySize ? 156 : 228))
            .overlay {
                if !reduceMotion, let confettiStart {
                    ConfettiView(start: confettiStart, isBlock: isBlock)
                        .clipped()
                        .allowsHitTesting(false)
                }
            }
    }

    private func mascot(side: CGFloat) -> some View {
        let amber = FleetWelcomeLighting.amber
        return ZStack {
            Circle()
                .fill(amber.opacity(0.24))
                .frame(width: side * 1.05, height: side * 1.05)
                .blur(radius: 30)
                .scaleEffect(appeared && !reduceMotion ? 1.1 : 0.8)
                .animation(reduceMotion ? nil : .easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: appeared)
            ZStack {
                BitsyView(
                    mood: isBlock ? .party : .celebrate, size: side,
                    hopTrigger: hopTrigger, forceReduceMotion: reduceMotion
                )
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(isBlock ? "Bitsy is throwing a block party" : "Bitsy is celebrating")
            .accessibilityIdentifier("celebration.mascot")
            Image(systemName: isBlock ? "cube.fill" : "trophy.fill")
                .font(.system(size: isWide ? 37 : 28, weight: .bold))
                .foregroundStyle(FleetTheme.accent)
                .shadow(color: amber.opacity(0.42), radius: 14)
                .offset(x: side * 0.49, y: -side * 0.40)
                .symbolEffect(.bounce, options: .repeat(2), value: reduceMotion ? 0 : hopTrigger)
                .accessibilityHidden(true)
        }
        .scaleEffect(appeared || reduceMotion ? 1 : 0.3)
        .rotationEffect(.degrees(appeared || reduceMotion ? 0 : -12))
        .opacity(appeared ? 1 : 0)
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.55, dampingFraction: 0.58).delay(0.08), value: appeared)
    }
}

/// Full-window rays stay still when Reduce Motion is enabled.
struct FleetCelebrationRays: View {
    let isBlock: Bool
    let reduceMotion: Bool
    @Environment(\.colorScheme) private var colorScheme

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        Group {
            if reduceMotion {
                rays(rotation: -.pi / 2)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                    rays(rotation: context.date.timeIntervalSinceReferenceDate * (isBlock ? 0.22 : 0.14))
                }
            }
        }
        .blendMode(isDark ? .plusLighter : .multiply)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func rays(rotation: Double) -> some View {
        Canvas { canvas, size in
            let center = CGPoint(x: size.width / 2, y: size.height * 0.31)
            let count = isBlock ? 18 : 14
            let reach = max(size.width, size.height)
            let tint = FleetTheme.accent.opacity(isDark ? 0.28 : 0.14)
            for i in 0..<count {
                let angle = rotation + Double(i) / Double(count) * 2 * .pi
                let spread = 0.07
                var path = Path()
                path.move(to: center)
                path.addLine(to: CGPoint(x: center.x + cos(angle - spread) * reach, y: center.y + sin(angle - spread) * reach))
                path.addLine(to: CGPoint(x: center.x + cos(angle + spread) * reach, y: center.y + sin(angle + spread) * reach))
                path.closeSubpath()
                canvas.fill(path, with: .radialGradient(
                    Gradient(colors: [tint, .clear]), center: center, startRadius: 40, endRadius: reach * 0.76
                ))
            }
        }
    }
}

/// One-shot confetti burst driven by elapsed time, so it needs no per-particle state.
private struct ConfettiView: View {
    let start: Date
    let isBlock: Bool

    private struct Particle {
        let angle: Double
        let speed: Double
        let spin: Double
        let size: CGFloat
        let hue: Color
        let isCoin: Bool
    }

    private static func particles(isBlock: Bool) -> [Particle] {
        var generator = SeededGenerator(seed: isBlock ? 7 : 3)
        let palette: [Color] = [
            Color(red: 1, green: 0.76, blue: 0.2), Color(red: 1, green: 0.55, blue: 0.1),
            .white, Color(red: 1, green: 0.9, blue: 0.55)
        ]
        return (0..<(isBlock ? 90 : 64)).map { _ in
            Particle(
                angle: Double.random(in: -.pi * 0.95 ... -.pi * 0.05, using: &generator),
                speed: Double.random(in: 380...820, using: &generator),
                spin: Double.random(in: -8...8, using: &generator),
                size: CGFloat.random(in: 6...12, using: &generator),
                hue: palette[Int.random(in: 0..<palette.count, using: &generator)],
                isCoin: Double.random(in: 0...1, using: &generator) < (isBlock ? 0.4 : 0.2)
            )
        }
    }

    var body: some View {
        let particles = Self.particles(isBlock: isBlock)
        TimelineView(.animation) { context in
            let elapsed = context.date.timeIntervalSince(start)
            Canvas { canvas, size in
                guard elapsed < 3.2 else { return }
                let origin = CGPoint(x: size.width / 2, y: size.height * 0.38)
                let gravity = 900.0
                let fade = max(0, 1 - max(0, elapsed - 2.0) / 1.2)
                for p in particles {
                    let x = origin.x + cos(p.angle) * p.speed * elapsed
                    let y = origin.y + sin(p.angle) * p.speed * elapsed + 0.5 * gravity * elapsed * elapsed
                    var ctx = canvas
                    ctx.opacity = fade
                    ctx.translateBy(x: x, y: y)
                    ctx.rotate(by: .radians(p.spin * elapsed))
                    let rect = CGRect(x: -p.size / 2, y: -p.size / 4, width: p.size, height: p.isCoin ? p.size : p.size / 2)
                    if p.isCoin {
                        ctx.fill(Path(ellipseIn: rect), with: .color(Color(red: 1, green: 0.72, blue: 0.1)))
                        ctx.stroke(Path(ellipseIn: rect.insetBy(dx: 1.5, dy: 1.5)), with: .color(.white.opacity(0.6)), lineWidth: 1)
                    } else {
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(p.hue))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Deterministic confetti so screenshots and tests are stable.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }
    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}
