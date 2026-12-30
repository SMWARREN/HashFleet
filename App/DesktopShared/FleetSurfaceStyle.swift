#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif
#endif
import Foundation

/// Content clearance belongs inside a rounded fill, not outside its hit region.
enum FleetSurfaceSpacing {
    private static let horizontal = 12
    private static let pillVertical = 6
    private static let selectionVertical = 8
    #if HASHFLEET_DESKTOP_ADAPTER
    static var pill: EdgeInsets { insets(vertical: pillVertical) }
    static var selection: EdgeInsets { insets(vertical: selectionVertical) }

    private static func insets(vertical: Int) -> EdgeInsets {
        EdgeInsets(top: vertical, bottom: vertical, leading: horizontal, trailing: horizontal)
    }
    #else
    static let pill = insets(vertical: pillVertical)
    static let selection = insets(vertical: selectionVertical)
    private static func insets(vertical: Int) -> EdgeInsets {
        EdgeInsets(top: CGFloat(vertical), leading: CGFloat(horizontal),
                   bottom: CGFloat(vertical), trailing: CGFloat(horizontal))
    }
    #endif
    static let highlightOutset: CGFloat = 12
    static let cardInset: CGFloat = 16
}

/// Shared visual language for the native HashFleet screens.
enum FleetTheme {
    // White and black bases are the user's explicit preference. Gold and graphite
    // retain the single-miner logo samples, with neutral secondary text and surfaces.
    // Recipes and contrast checks: docs/research/neutral-palette-2026.
    // Artwork is unchanged. Sage is a functional status companion, not a logo sample.
    static let canvas = adaptive(light: 0xFFFFFF, dark: 0x02090C)
    static let surface = adaptive(light: 0xF5F5F5, dark: 0x10191D)
    // A distinct third layer separates individual miners from fleet-level panels.
    static let raised = adaptive(light: 0xE5E5E5, dark: 0x182126)
    static let ink = adaptive(light: 0x21201E, dark: 0xF4F6F7)
    static let secondary = adaptive(light: 0x595959, dark: 0xBFC6CC)
    static let accent = adaptive(light: 0x8A5000, dark: 0xF5AC26)
    static let charcoal = adaptive(light: 0x111111, dark: 0x111111)
    // Slightly lighter sampled blade graphite, still inside the established logo palette.
    static let soloSurface = adaptive(light: 0x21201E, dark: 0x21201E)
    static let panelInk = adaptive(light: 0xFFFFFF, dark: 0xF4F6F7)
    static let panelSecondary = adaptive(light: 0xBDBDBD, dark: 0xBFC6CC)
    static let panelPositive = adaptive(light: 0x2AAE68, dark: 0x25A354)
    static let panelAccent = adaptive(light: 0xE9931E, dark: 0xF5AC26)
    // The chart follows the approved opposite-surface theme: charcoal in light mode and
    // a light neutral in dark mode. Its text and accent swap with the surface so the chart
    // remains readable without introducing a yellow card background.
    static let hashrateSurface = adaptive(light: 0x111111, dark: 0xF5F5F5)
    static let hashrateInk = adaptive(light: 0xFFFFFF, dark: 0x111111)
    static let hashrateSecondary = adaptive(light: 0xBDBDBD, dark: 0x595959)
    static let hashrateAccent = adaptive(light: 0xE9931E, dark: 0x8A5000)
    static let hashrateSkeleton = adaptive(light: 0x262626, dark: 0xE0E0E0)
    static let marqueeSurface = canvas
    static let marqueeInk = ink
    static let marqueeSecondary = secondary
    static let comparisonBorder = adaptive(light: 0xE9931E, dark: 0xFFB72E)
    static let positive = adaptive(light: 0x356447, dark: 0x25A354)
    static let warning = adaptive(light: 0x864705, dark: 0xF5AC26)
    static let destructive = adaptive(light: 0xA3292F, dark: 0xFF979A)
    static let separator = adaptive(light: 0xCCCCCC, dark: 0x27343A)
    /// Shared sidebar layers sampled from the existing iPad workspace.
    static let sidebarSurface = adaptive(light: 0xF5F5F5, dark: 0x162228)
    static let sidebarSelection = adaptive(light: 0xE5E5E5, dark: 0x2A363C)
    static let controlBorder = adaptive(light: 0x897869, dark: 0x566F7C)
    static let chartThird = adaptive(light: 0x245E97, dark: 0x7AB6EC)
    static let chartFourth = adaptive(light: 0x897869, dark: 0xC6CED6)
    static let buttonInk = adaptive(light: 0xFFFFFF, dark: 0x10120F)

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        #if HASHFLEET_DESKTOP_ADAPTER
        func color(_ value: UInt32) -> Color {
            Color(red: Double((value >> 16) & 255) / 255,
                  green: Double((value >> 8) & 255) / 255,
                  blue: Double(value & 255) / 255)
        }
        return .adaptive(light: color(light), dark: color(dark))
        #elseif canImport(UIKit)
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((value >> 16) & 255) / 255,
                           green: CGFloat((value >> 8) & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
        #else
        let name = NSColor.Name(
            "app.hashfleet.FleetTheme.\(String(light, radix: 16)).\(String(dark, radix: 16))")
        return Color(nsColor: NSColor(name: name) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let value = isDark ? dark : light
            return NSColor(srgbRed: CGFloat((value >> 16) & 255) / 255,
                           green: CGFloat((value >> 8) & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
        #endif
    }
}

extension View {
    func fleetCard(padding: CGFloat = 20, fill: Color = FleetTheme.surface,
                   border: Color = FleetTheme.ink.opacity(0.045), borderWidth: CGFloat = 1,
                   cornerRadius: CGFloat = 24) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        // The pinned backend draws these shapes as native paths. Keep both behind
        // the content so the decorative border cannot cover any card controls.
        self.padding(Int(padding.rounded()))
            .background {
                RoundedRectangle(cornerRadius: Double(cornerRadius)).fill(fill)
                if borderWidth > 0 {
                    RoundedRectangle(cornerRadius: Double(cornerRadius))
                        .inset(by: Double(borderWidth / 2))
                        .stroke(border, style: StrokeStyle(width: Double(borderWidth)))
                }
            }
        #else
        modifier(FleetCardModifier(
            padding: padding,
            fill: fill,
            border: border,
            borderWidth: borderWidth,
            cornerRadius: cornerRadius
        ))
        #endif
    }
}

#if !HASHFLEET_DESKTOP_ADAPTER
private struct FleetCardModifier: ViewModifier {
    let padding: CGFloat
    let fill: Color
    let border: Color
    let borderWidth: CGFloat
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(fill, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(border, lineWidth: borderWidth)
            }
    }
}
#endif
