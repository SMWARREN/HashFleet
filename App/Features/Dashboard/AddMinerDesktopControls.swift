#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#if os(Windows)
import WinUI
#elseif os(macOS)
import AppKit
#endif

@MainActor extension SwiftCrossUI.TextField {
    func addMinerInput(id: String, label: String) -> some View {
        #if os(Windows)
        inspect([.onCreate, .afterUpdate]) { (element: WinUI.FrameworkElement) in
            guard let field = element as? WinUI.TextBox else { return }
            AutomationProperties.setAutomationId(field, id)
            AutomationProperties.setName(field, label)
            field.isSpellCheckEnabled = false
        }
        #elseif os(macOS)
        inspect(.onCreate) { (field: NSView) in
            field.setAccessibilityIdentifier(id)
            field.setAccessibilityLabel(label)
        }
        #endif
    }
}

@MainActor extension SwiftCrossUI.SecureField {
    func addMinerSecureInput(id: String, label: String) -> some View {
        #if os(Windows)
        inspect([.onCreate, .afterUpdate]) { (element: WinUI.FrameworkElement) in
            guard let field = element as? WinUI.PasswordBox else { return }
            AutomationProperties.setAutomationId(field, id)
            AutomationProperties.setName(field, label)
        }
        #elseif os(macOS)
        inspect(.onCreate) { (field: NSView) in
            field.setAccessibilityIdentifier(id)
            field.setAccessibilityLabel(label)
        }
        #endif
    }
}
#endif
