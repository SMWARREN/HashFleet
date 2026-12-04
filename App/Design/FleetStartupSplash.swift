import SwiftUI

/// Completes the launch artwork while the workspace initializes underneath.
struct FleetStartupSplash: View {
    let holdForTesting: Bool
    let onContinue: () -> Void
    var previewReducedMotion = false

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var revealed = false
    @State private var completed = false

    static func shouldPresent(isTesting: Bool) -> Bool {
        !isTesting || ProcessInfo.processInfo.arguments.contains("--show-launch-splash")
    }

    static var holdsForUITesting: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("--ui-testing") && arguments.contains("--ui-test-hold-splash")
    }

    static func reducesMotion(systemSetting: Bool) -> Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return systemSetting || (arguments.contains("--ui-testing") && arguments.contains("--ui-test-reduce-motion"))
    }

    private var reduceMotion: Bool { previewReducedMotion || Self.reducesMotion(systemSetting: systemReduceMotion) }
    private var displaysBrand: Bool { holdForTesting || reduceMotion || revealed }

    var body: some View {
        GeometryReader { viewport in
            composition(viewport.size)
                .padding(.horizontal, 28)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background {
            FleetTheme.canvas.overlay {
                FleetWelcomeLighting(placement: .page)
                    .opacity(displaysBrand ? 1 : 0)
            }
        }
        .overlay {
            Button(action: finish) {
                Rectangle().fill(.clear).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            #if os(macOS)
            .keyboardShortcut(.cancelAction)
            #endif
            .accessibilityLabel("Open Hash Fleet")
            .accessibilityHint("Skip the introduction")
            .accessibilityIdentifier("launch.continue")
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("launch.splash")
        .task {
            guard !holdForTesting else { return }
            if !reduceMotion {
                withAnimation(.easeOut(duration: 0.36)) { revealed = true }
            }
            do {
                try await Task.sleep(for: .milliseconds(reduceMotion ? 450 : 1250))
                try Task.checkCancellation()
                finish()
            } catch {
                // Disappearing cancels the automatic continuation.
            }
        }
    }

    @ViewBuilder private func composition(_ viewport: CGSize) -> some View {
        if viewport.width >= 720 && !dynamicTypeSize.isAccessibilitySize {
            HStack(spacing: 78) {
                wordmark(wide: true)
                artwork(size: min(310, max(150, viewport.height * 0.57)))
            }
        } else {
            let wordmarkGap: CGFloat = 48
            ViewThatFits(in: .vertical) {
                VStack(spacing: 0) {
                    // Balance the lockup below the art to match the iPhone storyboard center.
                    wordmark(wide: false)
                        .padding(.bottom, wordmarkGap)
                        .hidden()
                        .accessibilityHidden(true)
                    artwork(size: 220)
                    wordmark(wide: false)
                        .padding(.top, wordmarkGap)
                }
                VStack(spacing: 20) {
                    artwork(size: min(168, max(80, viewport.height * 0.37)))
                    wordmark(wide: false)
                }
            }
        }
    }

    private func artwork(size: CGFloat) -> some View {
        FleetSplashMinerArtwork(size: size, showsLighting: displaysBrand, animates: !reduceMotion && scenePhase == .active)
    }

    private func wordmark(wide: Bool) -> some View {
        VStack(alignment: wide ? .leading : .center, spacing: 8) {
            Capsule()
                .fill(FleetWelcomeLighting.amber)
                .frame(width: wide ? 44 : 32, height: 3)
                .accessibilityHidden(true)
            Text("Hash Fleet")
                .font(.system(
                    size: FleetTypography.pointSize(for: .largeTitle, category: dynamicTypeSize) * (wide ? 1.65 : 1.17),
                    weight: .bold
                ))
                .tracking(wide ? -1.8 : -1.1)
                .foregroundStyle(FleetTheme.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("launch.wordmark")
            Text("Your miners. One clear view.")
                .fleetFont(wide ? .title3 : .body)
                .foregroundStyle(FleetTheme.secondary)
        }
        .multilineTextAlignment(wide ? .leading : .center)
        .fixedSize(horizontal: false, vertical: true)
        .opacity(displaysBrand ? 1 : 0)
        .accessibilityHidden(!displaysBrand)
    }

    private func finish() {
        guard !completed else { return }
        completed = true
        onContinue()
    }
}

#Preview("Splash · Dark") {
    FleetStartupSplash(holdForTesting: true, onContinue: {})
        .preferredColorScheme(.dark)
}

#Preview("Splash · Light, Reduce Motion") {
    FleetStartupSplash(holdForTesting: true, onContinue: {}, previewReducedMotion: true)
        .preferredColorScheme(.light)
}
