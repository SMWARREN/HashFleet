#if SWIFT_PACKAGE && os(macOS)
import AppKit
import AppKitBackend
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor
struct DesktopDashboardWelcomeScreenTests {
    @Test func originalChoicesReflowWithoutMakingASelection() throws {
        let actions = Actions()
        let harness = DesktopCompatibilityHarness(view: actions.sheet)
        harness.layout(width: 540, height: 390)
        let root = harness.root
        let content = descendants(root)
        let labels = content.compactMap { ($0 as? NSTextField)?.stringValue }
        for text in ["Welcome to Hash Fleet", "Choose your dashboard view.", "Essentials",
                     "Miner health, alerts, and charts", "Full View", "Adds comparisons, diagnostics, and API tools",
                     "Not now", "Change anytime in App settings."] {
            #expect(labels.contains(text), "Missing original copy: \(text)")
        }
        #expect(content.contains { $0.accessibilityIdentifier() == "dashboard.chooseView" })
        #expect(!content.contains { $0.accessibilityIdentifier() == "dashboard.chooseView.walkthrough" })
        let bitsy = try #require(content.compactMap { $0 as? NSImageView }.first { $0.image != nil })
        #expect(!bitsy.isAccessibilityElement())
        let left = try frame("essentials", in: root)
        let right = try frame("full", in: root)
        #expect(left.maxX <= right.minX)

        harness.layout(width: 280, height: 230, textScale: 1.75)
        let essentials = try frame("essentials", in: root)
        let full = try frame("full", in: root)
        #expect(abs(essentials.minX - full.minX) <= 1)
        #expect(!essentials.intersects(full))
        for rect in [essentials, full, try frame("skip", in: root)] {
            #expect(rect.width > 0 && rect.height >= 44)
            #expect(rect.minX >= -1 && rect.maxX <= 281)
        }
        let narrow = descendants(root)
        #expect(!narrow.compactMap { $0 as? NSImageView }.contains { $0.image != nil })
        let scroll = try #require(narrow.compactMap { $0 as? NSScrollView }.first)
        let document = try #require(scroll.documentView)
        #expect(document.bounds.height > scroll.contentView.bounds.height)
        #expect(document.bounds.width <= scroll.contentView.bounds.width + 1)
        #expect(actions.events.isEmpty)
        #expect(!harness.window.isVisible)
    }

    @Test func nativePressDispatchesExactlyOneExplicitAction() throws {
        let actions = Actions()
        let harness = DesktopCompatibilityHarness(view: actions.sheet)
        harness.layout(width: 280, height: 300, textScale: 1.75)
        for (suffix, announcement) in [("essentials", "Essentials. Miner health, alerts, and charts"),
                                       ("full", "Full View. Adds comparisons, diagnostics, and API tools"),
                                       ("skip", "Not now")] {
            let control = try button(suffix, in: harness.root)
            #expect(control.accessibilityTitle() == announcement)
            #expect(control.accessibilityPerformPress())
        }
        #expect(actions.events == [.choose(.essentials), .choose(.full), .continueWithCurrent])
        #expect(!harness.window.isVisible)
    }

    private enum Event: Equatable {
        case choose(FleetPreferences.DashboardMode), continueWithCurrent
    }

    @MainActor private final class Actions {
        var events: [Event] = []

        var sheet: DesktopDashboardWelcomeSheet {
            DesktopDashboardWelcomeSheet(choose: { self.events.append(.choose($0)) },
                                         continueWithCurrent: { self.events.append(.continueWithCurrent) })
        }
    }

    private func descendants(_ view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap { descendants($0) }
    }

    private func button(_ suffix: String, in root: NSView) throws -> NSCustomButton {
        let matches = descendants(root).compactMap { $0 as? NSCustomButton }.filter {
            $0.accessibilityIdentifier() == "dashboard.chooseView.\(suffix)"
        }
        try #require(matches.count == 1, "Expected exactly one \(suffix) button")
        return try #require(matches.first)
    }

    private func frame(_ suffix: String, in root: NSView) throws -> NSRect {
        let view = try button(suffix, in: root)
        return view.convert(view.bounds, to: root)
    }
}
#endif
