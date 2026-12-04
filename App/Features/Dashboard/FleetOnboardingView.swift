import SwiftUI

struct FleetOnboardingView: View {
    let addMiner: () -> Void
    let exploreDemo: () -> Void
    var forceReduceMotion = false
    var width: CGFloat = 370

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The test-only override complements the user's read-only system accessibility setting.
    private var effectiveReduceMotion: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return reduceMotion || forceReduceMotion
            || (arguments.contains("--ui-testing") && arguments.contains("--ui-test-reduce-motion"))
    }

    var body: some View {
        VStack(spacing: 18) {
            FleetWelcomeHero(width: width, reduceMotion: effectiveReduceMotion, addMiner: addMiner)
            FleetWelcomeHardwareGuide(addMiner: addMiner)
            VStack(spacing: 2) {
                Button("Just looking? Try the demo", action: exploreDemo)
                    .buttonStyle(.plain)
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("dashboard.exploreDemo")
                Text("The sample data is clearly labeled, and you do not need a miner.")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 8)
        }
    }
}

extension DashboardView {
    @ViewBuilder
    var dashboardBackground: some View {
        if store.visibleDevices.isEmpty {
            FleetWelcomeLighting(placement: .page).ignoresSafeArea()
        } else {
            FleetTheme.canvas
        }
    }

    func welcomeContent(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            heading
                .padding(.horizontal, 12)
                .padding(.top, usesCompactHorizontalLayout ? -12 : 4)
                .padding(.bottom, 24)
            FleetOnboardingView(
                addMiner: { showingAddMiner = true },
                exploreDemo: { store.loadDemo() },
                width: width
            )
            Button {
                showingFeatureTour = true
            } label: {
                Label("New here? Start the feature tour", systemImage: "sparkles")
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("dashboard.onboardingTour")
        }
        .frame(maxWidth: width)
        .frame(maxWidth: .infinity)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("YOUR MINING COMPANION")
                .fleetFont(.caption, weight: .medium, design: .monospaced)
                .tracking(1.6)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityHidden(true)
            Capsule()
                .fill(FleetWelcomeLighting.amber)
                .frame(width: 34, height: 3)
                .padding(.top, 3)
                .accessibilityHidden(true)
            Text("Fleet overview")
                .font(.system(size: FleetTypography.pointSize(for: .largeTitle, category: dynamicTypeSize) * 1.2,
                              weight: .bold))
                .tracking(-1.25)
            Text("Good things start with a single miner.")
                .fleetFont(.body)
                .foregroundStyle(FleetTheme.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("dashboard.firstMinerHeading")
    }
}

#Preview("Welcome") {
    ScrollView {
        FleetOnboardingView(addMiner: {}, exploreDemo: {})
            .padding(16)
    }
    .background { FleetWelcomeLighting(placement: .page).ignoresSafeArea() }
    .preferredColorScheme(.dark)
}

#Preview("Welcome · Light, Reduce Motion") {
    ScrollView {
        FleetOnboardingView(addMiner: {}, exploreDemo: {}, forceReduceMotion: true)
            .padding(16)
    }
    .background { FleetWelcomeLighting(placement: .page).ignoresSafeArea() }
    .preferredColorScheme(.light)
}
