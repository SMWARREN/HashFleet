import SwiftCrossUI

#if os(Windows)
import WinUI
import WinUIBackend
#elseif os(macOS)
import AppKit
import AppKitBackend
#endif

/// Local equivalent of the decorative SF Symbol. The actual button names the action.
struct DesktopRefreshGlyph: SwiftCrossUI.Shape {
    func path(in bounds: SwiftCrossUI.Path.Rect) -> SwiftCrossUI.Path {
        func p(_ x: Double, _ y: Double) -> SIMD2<Double> {
            SIMD2(bounds.x + x * bounds.width / 12, bounds.y + y * bounds.height / 12)
        }
        return SwiftCrossUI.Path()
            .move(to: p(10.5, 6.7))
            .addCubicCurve(control1: p(10.5, 9.1), control2: p(8.6, 10.7), to: p(6.1, 10.7))
            .addCubicCurve(control1: p(3.6, 10.7), control2: p(1.5, 8.7), to: p(1.5, 6.1))
            .addCubicCurve(control1: p(1.5, 3.6), control2: p(3.6, 1.5), to: p(6.1, 1.5))
            .addQuadCurve(control: p(8.4, 1.5), to: p(9.9, 3.8))
            .move(to: p(6.5, 3.8))
            .addLine(to: p(9.9, 3.8))
            .addLine(to: p(9.9, 0.7))
    }
}

@MainActor extension SwiftCrossUI.Button {
    func desktopRefreshAccessibility(title: String, id: String) -> some View {
        #if os(Windows)
        inspect(.onCreate) { (button: WinUI.Button) in
            AutomationProperties.setName(button, title)
            AutomationProperties.setAutomationId(button, id)
            ToolTipService.setToolTip(button, title)
            button.useSystemFocusVisuals = true
        }
        #elseif os(macOS)
        inspect(.onCreate) { (button: NSView) in
            button.setAccessibilityIdentifier(id)
            button.toolTip = title
        }
        #endif
    }
}
