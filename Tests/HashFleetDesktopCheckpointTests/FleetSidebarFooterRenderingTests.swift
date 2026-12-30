#if os(macOS)
import AppKit
import AppKitBackend
import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor
struct FleetSidebarFooterRenderingTests {
    @Test func updatesReadingsWithoutRecreatingTheRefreshControl() throws {
        let action = RefreshAction()
        let fixture = FleetSidebarFooter(onlineCount: 3, visibleMinerCount: 3, isDemo: true,
                                       totalHashrate: 3_018, onRefresh: { action.invoke() })
        let harness = DesktopCompatibilityHarness(view: fixture)
        harness.layout(width: 300, height: nil)

        let refresh = try #require(descendants(of: harness.root, matching: NSCustomButton.self).first)
        #expect(refresh.accessibilityRole() == .button)
        #expect(refresh.accessibilityIdentifier() == FleetSidebarFooter.refreshID)
        #expect(refresh.toolTip == FleetSidebarFooter.refreshTitle)
        #expect(refresh.frame.size == NSSize(width: 28, height: 28))
        #expect(refresh.accessibilityPerformPress())
        #expect(action.count == 1)

        let initial = descendants(of: harness.root, matching: NSTextField.self)
        #expect(initial.map(\.stringValue) == ["Demo Fleet", FleetFormat.hashrateWithUnit(3_018)])
        let rate = try #require(initial.last)
        #expect(rate.accessibilityIdentifier() == "sidebar.fleetHashrate")
        #expect(rate.stringValue == rate.accessibilityLabel())
        let font = try #require(rate.attributedStringValue.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
        #expect(font.isFixedPitch)

        let empty = FleetSidebarFooter(onlineCount: 0, visibleMinerCount: 2, isDemo: false,
                                     totalHashrate: 0, onRefresh: { action.invoke() }, showsAsMenu: true)
        harness.layout(width: 244, height: nil, view: empty)
        #expect(descendants(of: harness.root, matching: NSCustomButton.self).first === refresh)
        #expect(descendants(of: harness.root, matching: NSTextField.self).map(\.stringValue) == ["0/2 Online"])
        #expect(refresh.frame.size == NSSize(width: 44, height: 44))
        #expect(refresh.accessibilityPerformPress())
        #expect(action.count == 2)
        #expect(!harness.window.isVisible)
    }

    @Test func preservesReadingAndButtonClearanceAtMinimumSidebarWidth() throws {
        let view = FleetSidebarFooter(onlineCount: 12, visibleMinerCount: 112, isDemo: false,
                                    totalHashrate: 3_018, onRefresh: {})
        let harness = DesktopCompatibilityHarness(view: view)
        for width in [220.0, 300.0, 384.0] {
            harness.layout(width: width, height: nil)
            let refresh = try #require(descendants(of: harness.root, matching: NSCustomButton.self).first)
            let refreshRect = refresh.convert(refresh.bounds, to: harness.root)
            #expect(refreshRect.maxX <= width - 11.99)
            let labels = descendants(of: harness.root, matching: NSTextField.self)
            #expect(labels.map(\.stringValue) == ["12/112 Online", FleetFormat.hashrateWithUnit(3_018)])
            for label in labels {
                let parent = try #require(label.superview)
                let rect = parent.convert(label.alignmentRect(forFrame: label.frame), to: harness.root)
                #expect(rect.minX >= 11.99 && rect.maxX <= refreshRect.minX)
            }
        }
    }

    private func descendants<T: NSView>(of view: NSView, matching type: T.Type) -> [T] {
        if let element = view as? T { return [element] }
        return view.subviews.flatMap { descendants(of: $0, matching: type) }
    }

    @MainActor private final class RefreshAction {
        var count = 0
        func invoke() { count += 1 }
    }
}
#endif
