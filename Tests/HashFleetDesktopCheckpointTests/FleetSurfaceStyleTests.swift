@_spi(Backends) import SwiftCrossUI
import Testing
@testable import HashFleetDesktopCompatibility

#if os(macOS)
import AppKit
import AppKitBackend
#elseif os(Windows)
import WinUIBackend
#endif

@MainActor
struct FleetSurfaceStyleTests {
    @Test func productionPaletteKeepsTheApprovedLightAndDarkValues() {
        #if os(macOS)
        let backend = AppKitBackend()
        #elseif os(Windows)
        let backend = WinUIBackend()
        #endif
        var environment = EnvironmentValues(backend: backend)
        let palette: [(Color, UInt32, UInt32)] = [
            (FleetTheme.canvas, 0xFFFFFF, 0x02090C),
            (FleetTheme.surface, 0xF5F5F5, 0x10191D),
            (FleetTheme.raised, 0xE5E5E5, 0x182126),
            (FleetTheme.ink, 0x21201E, 0xF4F6F7),
            (FleetTheme.secondary, 0x595959, 0xBFC6CC),
            (FleetTheme.accent, 0x8A5000, 0xF5AC26),
            (FleetTheme.separator, 0xCCCCCC, 0x27343A),
            (FleetTheme.sidebarSurface, 0xF5F5F5, 0x162228),
            (FleetTheme.sidebarSelection, 0xE5E5E5, 0x2A363C),
            (FleetTheme.hashrateSurface, 0x111111, 0xF5F5F5)
        ]
        for scheme in [ColorScheme.light, .dark] {
            environment.colorScheme = scheme
            for (color, light, dark) in palette {
                let actual = color.resolve(in: environment)
                let expected = scheme == .light ? light : dark
                let rgb = UInt32((actual.red * 255).rounded()) << 16
                    | UInt32((actual.green * 255).rounded()) << 8
                    | UInt32((actual.blue * 255).rounded())
                #expect(rgb == expected)
                #expect(actual.opacity == 1)
            }
        }
    }

    #if os(macOS)
    @Test func compatibilitySurfaceKeepsPaddingRoundedCornersAndInsetBorder() throws {
        let backend = AppKitBackend()
        // Native AppKit views need a parent in the environment, but this window is never shown.
        let window = NSCustomWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
        var environment = EnvironmentValues(backend: backend)
        environment.window = window

        // Achromatic endpoints survive the display conversion during NSView capture.
        // The palette test above covers exact RGB channels independently.
        let card = Color.clear.frame(width: 90, height: 50)
            .fleetCard(padding: 16, fill: .white, border: .black, borderWidth: 4)
        let graph = ViewGraph(for: card, backend: backend, environment: environment)
        let widget: NSView = graph.rootNode.widget.into()
        let container = backend.createContainer()
        backend.insert(widget, into: container, at: 0)
        backend.setChild(ofWindow: window, to: container)
        let size = graph.computeLayout(proposedSize: .unspecified, environment: environment).size
        #expect(size.width == 122 && size.height == 82)
        graph.commit()
        backend.setPosition(ofChildAt: 0, in: container, to: .zero)
        window.setContentSize(NSSize(width: size.width, height: size.height))
        container.layoutSubtreeIfNeeded()

        let bitmap = try #require(widget.bitmapImageRepForCachingDisplay(in: widget.bounds))
        widget.cacheDisplay(in: widget.bounds, to: bitmap)
        let x = bitmap.pixelsWide / 2
        let center = try #require(bitmap.colorAt(x: x, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.genericRGB))
        let border = try #require(bitmap.colorAt(x: x, y: bitmap.pixelsHigh / 32)?.usingColorSpace(.genericRGB))
        let corner = try #require(bitmap.colorAt(x: 0, y: 0))
        #expect(center.redComponent > 0.9 && center.greenComponent > 0.9 && center.blueComponent > 0.9,
                "Center pixel: \(center)")
        #expect(border.redComponent < 0.1 && border.greenComponent < 0.1 && border.blueComponent < 0.1,
                "Border pixel: \(border)")
        #expect(center.alphaComponent > 0.95 && border.alphaComponent > 0.95)
        #expect(corner.alphaComponent < 0.05)
        #expect(!window.isVisible)
    }
    #endif
}
