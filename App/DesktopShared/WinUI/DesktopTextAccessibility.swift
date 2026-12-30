import SwiftCrossUI

#if os(Windows)
import WinUI
import WinUIBackend
#elseif os(macOS)
import AppKit
import AppKitBackend
#endif

extension SwiftCrossUI.Text {
    /// Apply before styling so automation metadata is set on the label, not a layout wrapper.
    func desktopTextAccessibility(id: String, spokenText: String? = nil, isHeading: Bool = false) -> some View {
        #if os(Windows)
        inspect([.onCreate, .afterUpdate]) { (label: WinUI.TextBlock) in
            AutomationProperties.setAutomationId(label, id)
            if let spokenText { AutomationProperties.setName(label, spokenText) }
            if isHeading { AutomationProperties.setHeadingLevel(label, .level1) }
        }
        #elseif os(macOS)
        inspect([.onCreate, .afterUpdate]) { (label: NSTextField) in
            label.setAccessibilityIdentifier(id)
            if let spokenText { label.setAccessibilityLabel(spokenText) }
        }
        #endif
    }

    func desktopDecorativeText() -> some View {
        #if os(Windows)
        inspect(.onCreate) { (label: WinUI.TextBlock) in
            AutomationProperties.setAccessibilityView(label, .raw)
        }
        #elseif os(macOS)
        inspect(.onCreate) { (label: NSTextField) in
            label.setAccessibilityElement(false)
        }
        #endif
    }
}

extension SwiftCrossUI.View {
    /// Apply to the artwork leaf, not the title, containing button, or their layout container.
    func desktopDecorativeArtwork() -> some View {
        #if os(Windows)
        inspect(.onCreate) { (artwork: WinUI.FrameworkElement) in
            AutomationProperties.setAccessibilityView(artwork, .raw)
        }
        #elseif os(macOS)
        inspect(.onCreate) { (artwork: NSView) in
            artwork.setAccessibilityElement(false)
        }
        #endif
    }
}
