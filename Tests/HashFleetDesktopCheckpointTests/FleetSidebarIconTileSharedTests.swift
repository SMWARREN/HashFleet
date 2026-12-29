import Foundation
import Testing
#if SWIFT_PACKAGE
import SwiftCrossUI
@testable import HashFleetDesktopCompatibility
#else
@testable import HashFleetMac
#endif
#if SWIFT_PACKAGE && os(macOS)
import AppKit
#endif

@Suite("Shared sidebar destination tiles")
struct FleetSidebarIconTileSharedTests {
    @Test func fixedDestinationsKeepOriginalSymbolAndTintMappings() {
        let expected: [(FleetSidebarDestination, String, FleetSidebarTileTint)] = [
            (.overview, "gauge.with.needle", .amber),
            (.network, "point.3.connected.trianglepath.dotted", .blue),
            (.energy, "bolt.fill", .yellow),
            (.achievements, "trophy.fill", .orange),
            (.reports, "doc.text.fill", .green),
            (.backup, "arrow.triangle.2.circlepath", .teal),
            (.monitoring, "gearshape.fill", .gray),
            (.preferences, "gearshape.fill", .gray),
            (.about, "info.circle.fill", .indigo),
            (.support, "heart.fill", .pink)
        ]
        #expect(FleetSidebarTileTint.allCases.map(\.rawValue) == [
            "amber", "blue", "yellow", "orange", "green", "teal", "gray", "indigo", "pink"
        ])
        let expectedRGB: [(FleetSidebarTileTint, Double, Double, Double)] = [
            (.amber, 0xF5 / 255, 0xAC / 255, 0x26 / 255),
            (.blue, 0x2F / 255, 0x7F / 255, 0xE0 / 255),
            (.yellow, 0xE8 / 255, 0xB4 / 255, 0x00 / 255),
            (.orange, 0xF0 / 255, 0x6E / 255, 0x1E / 255),
            (.green, 0x2A / 255, 0xAE / 255, 0x68 / 255),
            (.teal, 0x1F / 255, 0xA2 / 255, 0xB0 / 255),
            (.gray, 0x7C / 255, 0x86 / 255, 0x8E / 255),
            (.indigo, 0x5E / 255, 0x5C / 255, 0xE6 / 255),
            (.pink, 0xE0 / 255, 0x4F / 255, 0x86 / 255)
        ]
        for (tint, red, green, blue) in expectedRGB {
            #expect(tint.rgb.0 == red)
            #expect(tint.rgb.1 == green)
            #expect(tint.rgb.2 == blue)
        }
        for (destination, symbol, tint) in expected {
            #expect(destination.iconStyle == FleetSidebarIconStyle(symbol: symbol, tint: tint))
        }
        #expect(FleetSidebarDestination.miner(UUID()).iconStyle == nil)
    }

    @Test @MainActor func originalTileDimensionsAndSymbolFontRemainStable() {
        #expect(FleetSidebarIconTile.tileSize == 20)
        #expect(FleetSidebarIconTile.symbolSize == 11)
    }

    #if SWIFT_PACKAGE
    @Test @MainActor func everyVisibleFixedDestinationHasDistinctFontIndependentArtwork() {
        let bounds = SwiftCrossUI.Path.Rect(x: 0, y: 0, width: 11, height: 11)
        let symbols = [FleetSidebarDestination.overview, .network, .energy, .achievements,
                       .reports, .backup, .monitoring, .about, .support].compactMap(\.iconStyle)
        let paths = symbols.map { DesktopSidebarTileGlyph(symbol: $0.symbol).path(in: bounds).actions }
        #expect(paths.count == FleetSidebarTileTint.allCases.count)
        for (index, path) in paths.enumerated() {
            #expect(path.count >= 2)
            #expect(!paths.dropFirst(index + 1).contains(path))
        }
    }

    #if os(macOS)
    @Test @MainActor func decorativeArtworkStaysOffTheAccessibilityTreeAndClearOfTheTitle() throws {
        let harness = DesktopCompatibilityHarness(view: FleetSidebarTileLabel(
            title: "Network insights", destination: .network
        ))
        for scale in [1.0, 2.0] {
            harness.layout(width: 244, height: nil, textScale: scale)
            let views = descendants(harness.root)
            let labels = views.compactMap { $0 as? NSTextField }
            #expect(labels.map(\.stringValue) == ["Network insights"])
            let label = try #require(labels.first)
            #expect(label.isAccessibilityElement())
            let tile = try #require(views.first { $0.layer?.cornerRadius == 5 })
            #expect(tile.frame.size == NSSize(width: 20, height: 20))
            #expect(!tile.isAccessibilityElement())
            let glyph = try #require(views.first {
                $0.frame.size == NSSize(width: 11, height: 11) && $0 !== label
            })
            #expect(!glyph.isAccessibilityElement())
            let tileEnd = tile.convert(tile.bounds, to: harness.root).maxX
            let parent = try #require(label.superview)
            let labelStart = parent.convert(label.alignmentRect(forFrame: label.frame), to: harness.root).minX
            #expect(abs(labelStart - tileEnd - 8) < 1.01)
        }
    }

    @MainActor private func descendants(_ view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap { descendants($0) }
    }
    #endif
    #endif
}
