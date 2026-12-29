import SwiftCrossUI
#if os(Windows)
import WinUI
import WinUIBackend
#elseif os(macOS)
import AppKit
import AppKitBackend
#endif

extension SwiftCrossUI.View {
    /// Native rounded shape background for the original secondary cards.
    func fleetPillPadding() -> some View {
        padding(FleetSurfaceSpacing.pill)
    }
}

@MainActor extension SwiftCrossUI.Button {
    func desktopMilestonesActionAccessibility(title: String, id: String) -> some View {
        #if os(Windows)
        inspect(.onCreate) { (button: WinUI.Button) in
            AutomationProperties.setName(button, title)
            AutomationProperties.setAutomationId(button, id)
            button.useSystemFocusVisuals = true
        }
        #elseif os(macOS)
        inspect(.onCreate) { (button: NSView) in
            button.setAccessibilityLabel(title)
            button.setAccessibilityIdentifier(id)
        }
        #endif
    }
}

/// Small native vector motifs for the original secondary Overview cards.
struct FleetOverviewSecondarySymbol: SwiftCrossUI.Shape {
    let name: String
    typealias Path = SwiftCrossUI.Path

    func path(in bounds: Path.Rect) -> Path {
        func p(_ x: Double, _ y: Double) -> SIMD2<Double> {
            bounds.origin + .init(x / 12, y / 12) * bounds.size
        }
        switch name {
        case "trophy.fill":
            return Path().move(to: p(3, 1)).addLine(to: p(9, 1)).addLine(to: p(9, 4))
                .addQuadCurve(control: p(9, 7), to: p(6, 7))
                .addQuadCurve(control: p(3, 7), to: p(3, 4)).addLine(to: p(3, 1))
                .move(to: p(3, 2)).addLine(to: p(1, 2)).addQuadCurve(control: p(1, 6), to: p(4, 6))
                .move(to: p(9, 2)).addLine(to: p(11, 2)).addQuadCurve(control: p(11, 6), to: p(8, 6))
                .move(to: p(6, 7)).addLine(to: p(6, 10)).move(to: p(4, 11)).addLine(to: p(8, 11))
        case "sparkles":
            return Path().move(to: p(6, 0.5)).addLine(to: p(7, 4.5)).addLine(to: p(11, 5.5))
                .addLine(to: p(7, 6.5)).addLine(to: p(6, 11.5)).addLine(to: p(5, 6.5))
                .addLine(to: p(1, 5.5)).addLine(to: p(5, 4.5)).addLine(to: p(6, 0.5))
        case "moon.fill":
            return Path().move(to: p(6, 0.9)).addQuadCurve(control: p(1, 1.8), to: p(1, 6.4))
                .addQuadCurve(control: p(1.3, 11), to: p(6, 11))
                .addQuadCurve(control: p(9.5, 11), to: p(11, 7))
                .addQuadCurve(control: p(6.4, 8.3), to: p(5.1, 5.2))
                .addQuadCurve(control: p(4.3, 3.1), to: p(6, 0.9))
        case "sun.max":
            let origin = p(3.5, 3.5)
            return Circle().path(in: .init(x: origin.x, y: origin.y,
                                           width: bounds.width * 5 / 12, height: bounds.height * 5 / 12))
                .move(to: p(6, 0.6)).addLine(to: p(6, 2)).move(to: p(6, 10)).addLine(to: p(6, 11.4))
                .move(to: p(0.6, 6)).addLine(to: p(2, 6)).move(to: p(10, 6)).addLine(to: p(11.4, 6))
                .move(to: p(2.1, 2.1)).addLine(to: p(3.1, 3.1)).move(to: p(8.9, 8.9)).addLine(to: p(9.9, 9.9))
                .move(to: p(9.9, 2.1)).addLine(to: p(8.9, 3.1)).move(to: p(3.1, 8.9)).addLine(to: p(2.1, 9.9))
        case "paintpalette":
            return Path().move(to: p(10, 8.2)).addQuadCurve(control: p(12, 5), to: p(9.8, 2.8))
                .addQuadCurve(control: p(6.4, -0.3), to: p(2.7, 2.7))
                .addQuadCurve(control: p(-0.6, 6.2), to: p(2.2, 9.3))
                .addQuadCurve(control: p(5.1, 12.1), to: p(6.8, 10.3))
                .addQuadCurve(control: p(7.8, 9), to: p(6.8, 8.1))
                .addQuadCurve(control: p(6.4, 7), to: p(7.5, 6.9))
                .addQuadCurve(control: p(8.9, 6.8), to: p(9.1, 8))
                .addQuadCurve(control: p(9.4, 8.8), to: p(10, 8.2))
                .move(to: p(3.1, 6.1)).addLine(to: p(3.3, 6.1))
                .move(to: p(4.6, 3.9)).addLine(to: p(4.8, 3.9))
                .move(to: p(7.1, 3.5)).addLine(to: p(7.3, 3.5))
        case "cube.fill":
            return Path().move(to: p(6, 1)).addLine(to: p(11, 3.5)).addLine(to: p(11, 8.5))
                .addLine(to: p(6, 11)).addLine(to: p(1, 8.5)).addLine(to: p(1, 3.5))
                .addLine(to: p(6, 1)).move(to: p(1, 3.5)).addLine(to: p(6, 6))
                .addLine(to: p(11, 3.5)).move(to: p(6, 6)).addLine(to: p(6, 11))
        default:
            return Path()
        }
    }
}
