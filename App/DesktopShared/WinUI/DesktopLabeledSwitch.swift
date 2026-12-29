@_spi(Backends) import SwiftCrossUI

#if os(Windows)
import WinUI
#elseif os(macOS)
import AppKit
#endif

/// The toolkit's public Toggle labels its stack, not its native switch. Bind and
/// name the switch itself so keyboard and accessibility activation use the same control.
struct DesktopLabeledSwitch: View {
    let title: String
    let id: String
    var help: String? = nil
    let isOn: SwiftCrossUI.Binding<Bool>
    let body = EmptyView()

    func asWidget<Backend: BaseAppBackend>(
        _ children: any ViewGraphNodeChildren, backend: Backend
    ) -> Backend.Widget {
        backend.createSwitch()
    }

    func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, proposedSize: ProposedViewSize,
        environment: EnvironmentValues, backend: Backend
    ) -> ViewLayoutResult {
        let size = backend.naturalSize(of: widget)
        return .leafView(size: ViewSize(Double(size.x), Double(size.y))).with(\.isNeverFocusable, false)
    }

    func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, layout: ViewLayoutResult,
        environment: EnvironmentValues, backend: Backend
    ) {
        #if os(Windows)
        let control: WinUI.ToggleSwitch = AnyWidget(widget).into()
        AutomationProperties.setAutomationId(control, id)
        AutomationProperties.setName(control, title)
        if let help { AutomationProperties.setHelpText(control, help) }
        control.useSystemFocusVisuals = true
        #elseif os(macOS)
        let control: NSSwitch = AnyWidget(widget).into()
        control.setAccessibilityIdentifier(id)
        control.setAccessibilityLabel(title)
        control.setAccessibilityHelp(help)
        #endif
        let enabled = environment.isEnabled
        backend.updateSwitch(widget, environment: environment) { value in
            if enabled, isOn.wrappedValue != value { isOn.wrappedValue = value }
        }
        backend.setState(ofSwitch: widget, to: isOn.wrappedValue)
        backend.setSize(of: widget, to: layout.size.vector)
    }
}
