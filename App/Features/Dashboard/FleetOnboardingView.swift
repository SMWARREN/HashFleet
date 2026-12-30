#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#else
import SwiftUI
#endif

struct FleetOnboardingView: View {
    #if HASHFLEET_DESKTOP_ADAPTER
    let addMiner: @MainActor @Sendable () -> Void
    let exploreDemo: @MainActor @Sendable () -> Void
    @Environment(\.desktopReduceMotion) private var reduceMotion
    #else
    let addMiner: () -> Void
    let exploreDemo: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #endif
    var forceReduceMotion = false
    var width: CGFloat = 370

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
                    #if HASHFLEET_DESKTOP_ADAPTER
                    .desktopSidebarControl("Just looking? Try the demo", id: "dashboard.exploreDemo")
                    #endif
                    .buttonStyle(.plain)
                    .fleetFont(.subheadline, weight: .semibold)
                    .fleetOverviewInk(FleetTheme.accent)
                    .frame(minHeight: 44)
                    #if !HASHFLEET_DESKTOP_ADAPTER
                    .accessibilityIdentifier("dashboard.exploreDemo")
                    #endif
                Text("The sample data is clearly labeled, and you do not need a miner.")
                    .fleetFont(.footnote)
                    .fleetOverviewInk(FleetTheme.secondary)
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
            FleetWelcomeLighting(placement: .page)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .ignoresSafeArea()
                #endif
        } else {
            FleetTheme.canvas
        }
    }

    func welcomeContent(width: CGFloat) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        let addMiner = requestAddMiner
        #else
        let addMiner = { showingAddMiner = true }
        #endif
        return VStack(alignment: .leading, spacing: 0) {
            heading
                .padding(.horizontal, 12)
                .padding(.top, usesCompactHorizontalLayout ? -12 : 4)
                .padding(.bottom, 24)
            FleetOnboardingView(
                addMiner: addMiner,
                exploreDemo: { store.loadDemo() },
                width: width
            )
            #if !HASHFLEET_DESKTOP_ADAPTER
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
            #endif
        }
        .frame(maxWidth: width)
        .frame(maxWidth: .infinity)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("YOUR MINING COMPANION")
                .fleetFont(.caption, weight: .medium, design: .monospaced)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .tracking(1.6)
                .accessibilityHidden(true)
                #endif
                .fleetOverviewInk(FleetTheme.secondary)
            #if HASHFLEET_DESKTOP_ADAPTER
            RoundedRectangle(cornerRadius: 1.5).fill(FleetWelcomeLighting.amber)
                .frame(width: 34, height: 3).padding(.top, 3).desktopDecorativeArtwork()
            #else
            Capsule()
                .fill(FleetWelcomeLighting.amber)
                .frame(width: 34, height: 3)
                .padding(.top, 3)
                .accessibilityHidden(true)
            #endif
            Text("Fleet overview")
                #if HASHFLEET_DESKTOP_ADAPTER
                .fleetOverviewID("dashboard.firstMinerHeading", heading: true)
                .fleetFont(.largeTitle, weight: .bold)
                #else
                .font(.system(size: FleetTypography.pointSize(for: .largeTitle, category: dynamicTypeSize) * 1.2,
                              weight: .bold))
                .tracking(-1.25)
                #endif
            Text("Good things start with a single miner.")
                .fleetFont(.body)
                .fleetOverviewInk(FleetTheme.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("dashboard.firstMinerHeading")
        #endif
    }
}

#if !HASHFLEET_DESKTOP_ADAPTER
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
#endif
