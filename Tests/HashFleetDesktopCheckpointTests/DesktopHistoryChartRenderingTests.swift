#if os(macOS) && SWIFT_PACKAGE
import AppKit
import HashFleetCore
import SwiftCrossUI
import Testing
@testable import HashFleetDesktopCompatibility

/// Mount the actual chart entry point. Windows uses the same selection mapping with native events.
@MainActor
struct DesktopHistoryChartRenderingTests {
    @Test func originalTrendStillPaintsAfterWindowResize() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let points = [2_950.0, 2_930, 2_960, 3_015, 3_070, 3_110].enumerated().map { index, value in
            HashratePoint(date: start.addingTimeInterval(Double(index) * 12), value: value)
        }
        let chart = FleetHistoryChart(histories: [MinerHistorySeries(name: "Fleet", points: points)],
                                      segments: [FleetHistorySegment(id: 0, points: points)], window: .daily,
                                      recentRange: .oneMinute, isDemo: true, isFleetView: true,
                                      isMinerDetail: false, numberFirst: true, effectiveChartHeight: 92,
                                      rangeTitle: "Last minute", selection: nil,
                                      rawSelectedDate: Binding(get: { nil }, set: { _ in }), textScale: 1)
        let harness = DesktopCompatibilityHarness(view: chart)
        harness.layout(width: 880)
        let originalInput = try #require(input(in: harness.root))
        let overview = try #require(originalInput.accessibilityValue() as? String)

        for (index, width) in [880.0, 624.0, 880.0].enumerated() {
            if index != 0 { harness.layout(width: width, probeMinimum: true) }
            #expect(input(in: harness.root) === originalInput)
            #expect(originalInput.accessibilityValue() as? String == overview)
            #expect(abs(originalInput.bounds.width - (width - 34)) <= 1)
            let bitmap = try #require(harness.root.bitmapImageRepForCachingDisplay(in: harness.root.bounds))
            harness.root.cacheDisplay(in: harness.root.bounds, to: bitmap)
            // Only the series stroke is orange. Grid, fill, and text use neutral colors.
            let columns = Array(stride(from: 0, to: bitmap.pixelsWide, by: 8))
            let painted = columns.filter { x in
                (0..<bitmap.pixelsHigh).contains { y in
                    guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.genericRGB) else { return false }
                    return color.alphaComponent > 0.6 && color.redComponent - color.greenComponent > 0.12
                        && color.greenComponent - color.blueComponent > 0.12
                }
            }.count
            #expect(painted > columns.count * 3 / 4, "Painted only \(painted) columns at \(width) points")
        }
    }

    @Test func originalChartReportsSelectionAndIgnoresEmptySpace() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let second = start.addingTimeInterval(60)
        let last = start.addingTimeInterval(10_800)
        let points = [HashratePoint(date: start, value: 2_950), HashratePoint(date: second, value: 2_980),
                      HashratePoint(date: last, value: 3_090)]
        let histories = [MinerHistorySeries(name: "Fleet", points: points)]
        let segments = [FleetHistorySegment(id: 0, points: Array(points.prefix(2))),
                        FleetHistorySegment(id: 1, points: Array(points.suffix(1)))]
        var rawDate: Date?
        let binding = Binding(get: { rawDate }, set: { rawDate = $0 })
        func chart(textScale: Double = 1) -> FleetHistoryChart {
            let selection = rawDate.flatMap { date in
                FleetChartSelection.resolve(at: date, in: histories, tolerance: HistoryWindow.daily.selectionTolerance)
            }
            return FleetHistoryChart(histories: histories, segments: segments, window: .daily,
                                     recentRange: .fiveHours, isDemo: true, isFleetView: true,
                                     isMinerDetail: false, numberFirst: true, effectiveChartHeight: 92,
                                     rangeTitle: "5 hours", selection: selection,
                                     rawSelectedDate: binding, textScale: textScale)
        }
        let harness = DesktopCompatibilityHarness(view: chart())
        harness.layout(width: 880)
        let control = try #require(input(in: harness.root))
        #expect(!harness.window.isVisible)
        #expect(control.bounds.width > 700 && control.bounds.height > 30)
        #expect(control.accessibilityRole() == .group)
        #expect(control.accessibilityIdentifier() == "dashboard.historyChart")
        #expect(control.accessibilityLabel() == "Simulated fleet hashrate history")
        let overview = try #require(control.accessibilityValue() as? String)
        #expect(overview.hasPrefix("5 hours."))
        #expect(control.accessibilityHelp()?.contains("Escape to clear") == true)

        let scale = DesktopHistoryGeometry.HorizontalScale(width: Double(control.bounds.width))
        control.mouseDown(with: try mouse(.leftMouseDown, at: scale.position(for: 0), in: control))
        #expect(rawDate == start)

        // The middle of this three-hour span lies well outside the 30-minute snap radius.
        control.mouseDragged(with: try mouse(.leftMouseDragged, at: scale.position(for: 0.5), in: control))
        #expect(rawDate == start)
        control.mouseDragged(with: try mouse(.leftMouseDragged, at: scale.position(for: 1), in: control))
        #expect(rawDate == last)

        harness.layout(width: 880, view: chart())
        #expect(input(in: harness.root) === control)
        let selected = try #require(control.accessibilityValue() as? String)
        #expect(selected.contains("Selected reading at"))
        #expect(selected.contains(FleetFormat.hashrateWithUnit(3_090)))
        control.keyDown(with: try key(123, in: control)) // Left: previous reading, not the gap.
        #expect(rawDate == second)
        harness.layout(width: 880, view: chart())
        control.keyDown(with: try key(115, in: control)) // Home: first reading.
        #expect(rawDate == start)
        control.keyDown(with: try key(119, in: control)) // End: last reading.
        #expect(rawDate == last)
        control.keyDown(with: try key(53, in: control)) // Escape: return to overview.
        #expect(rawDate == nil)
        harness.layout(width: 880, view: chart())
        #expect(control.accessibilityValue() as? String == overview)
    }

    private func input(in root: NSView) -> DesktopHistoryPlotControl? {
        var pending = [root]
        while let view = pending.popLast() {
            if let control = view as? DesktopHistoryPlotControl { return control }
            pending.append(contentsOf: view.subviews)
        }
        return nil
    }

    private func mouse(_ kind: NSEvent.EventType, at x: Double, in control: NSView) throws -> NSEvent {
        let window = try #require(control.window)
        let point = control.convert(NSPoint(x: x, y: control.bounds.midY), to: nil)
        return try #require(NSEvent.mouseEvent(with: kind, location: point, modifierFlags: [], timestamp: 0,
                                             windowNumber: window.windowNumber, context: nil,
                                             eventNumber: 0, clickCount: 1, pressure: 1))
    }

    private func key(_ code: UInt16, in control: NSView) throws -> NSEvent {
        let window = try #require(control.window)
        return try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                           windowNumber: window.windowNumber, context: nil,
                                           characters: "", charactersIgnoringModifiers: "",
                                           isARepeat: false, keyCode: code))
    }
}
#endif
