import Testing
@testable import HashFleetDesktopCompatibility

struct FleetOverviewLayoutTests {
    @Test func desktopRetainsTheMacOverviewOrderAndDensity() {
        let demo = layout(width: 1_280, demo: true)
        #expect(!demo.paired)
        #expect(!demo.compact)
        #expect(demo.minersFirst)
        #expect(demo.spacing == 14)

        let saved = layout(width: 1_280, saved: true, numberFirst: true)
        #expect(!saved.paired)
        #expect(saved.minersFirst)
        #expect(saved.spacing == 8)

        let regular = layout(width: 1_280)
        #expect(!regular.minersFirst)
        #expect(regular.spacing == 14)
    }

    @Test func compactAndWideBoundariesPreserveExistingBehavior() {
        #expect(layout(width: 559).compact && layout(width: 559).spacing == 10)
        #expect(!layout(width: 560).compact && layout(width: 560).spacing == 14)
        #expect(!layout(width: 731, desktop: false, demo: true).paired)
        #expect(layout(width: 732, desktop: false, demo: true).paired)
        #expect(!layout(width: 732, desktop: false, accessibility: true, demo: true).paired)
        #expect(!layout(width: 732, desktop: false).paired)
    }

    private func layout(
        width: Double,
        desktop: Bool = true,
        accessibility: Bool = false,
        demo: Bool = false,
        saved: Bool = false,
        numberFirst: Bool = false
    ) -> FleetOverviewLayout {
        FleetOverviewLayout(
            viewportWidth: width,
            compactThreshold: 560,
            pagePadding: desktop ? 15 : 16,
            usesDesktopLayout: desktop,
            isAccessibilitySize: accessibility,
            usesDemoPresentation: demo,
            usesSavedFleetOverview: saved,
            usesNumberFirstOverview: numberFirst
        )
    }
}
