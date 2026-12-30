import Foundation
@_spi(Backends) import SwiftCrossUI
#if os(Windows)
import WinUI
import UWP
import WinAppSDK
#elseif os(macOS)
import AppKit
#endif

/// Focusable hit region. Native events are translated to dates, then the original chart decides
/// whether they are close enough to any reading. Keeps ownership with the card's binding.
struct DesktopHistoryPlotInput: View {
    let label: String
    let value: String
    let date: Date?
    let dates: [Date]
    let domain: DesktopHistoryGeometry.Domain
    let select: @MainActor (Date) -> Void
    let clear: @MainActor () -> Void
    let body = EmptyView()

    nonisolated static let automationID = "dashboard.historyChart"
    nonisolated static let help = "Left or Right to move by one reading. Home or End for the first or last reading. Escape to clear."

    func asWidget<Backend: BaseAppBackend>(
        _ children: any ViewGraphNodeChildren, backend: Backend
    ) -> Backend.Widget {
        AnyWidget(DesktopHistoryPlotControl()).concreteWidget(for: Backend.self)
    }

    func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, proposedSize: ProposedViewSize,
        environment: EnvironmentValues, backend: Backend
    ) -> ViewLayoutResult {
        .leafView(size: ViewSize(proposedSize.width ?? 0, proposedSize.height ?? 0))
    }

    func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, layout: ViewLayoutResult,
        environment: EnvironmentValues, backend: Backend
    ) {
        backend.setSize(of: widget, to: layout.size.vector)
        let control: DesktopHistoryPlotControl = AnyWidget(widget).into()
        control.update(input: self, width: layout.size.width, enabled: environment.isEnabled)
    }

    func pick(x: Double, width: Double) {
        if let candidate = DesktopHistoryGeometry.HorizontalScale(width: width).date(at: x, domain: domain) {
            select(candidate)
        }
    }

    func step(_ direction: DesktopHistoryGeometry.ReadingStep) {
        if let candidate = DesktopHistoryGeometry.step(direction, from: date, across: dates) {
            select(candidate)
        }
    }
}

#if os(Windows)
private final class DesktopHistoryPlotControl: WinUI.Button {
    private var selectPoint: (@MainActor (Double, Double) -> Void)?
    private var selectReading: (@MainActor (DesktopHistoryGeometry.ReadingStep) -> Void)?
    private var clearSelection: (@MainActor () -> Void)?
    private var plotWidth = 0.0
    private var pointerID: UInt32?

    override init() {
        super.init()
        let transparent = WinUI.SolidColorBrush(UWP.Color(a: 0, r: 0, g: 0, b: 0))
        background = transparent
        borderBrush = transparent
        borderThickness = .init()
        padding = .init()
        minWidth = 0
        minHeight = 0
        isTabStop = true
        useSystemFocusVisuals = true
        protectedCursor = InputSystemCursor.create(.cross)
        if let resources {
            for state in ["PointerOver", "Pressed", "Disabled"] {
                _ = resources.insert("ButtonBackground\(state)", transparent)
                _ = resources.insert("ButtonBorderBrush\(state)", transparent)
            }
        }
        AutomationProperties.setAutomationId(self, DesktopHistoryPlotInput.automationID)
        AutomationProperties.setHelpText(self, DesktopHistoryPlotInput.help)
        click.addHandler { [weak self] _, _ in self?.step(.last) }
    }

    @MainActor
    func update(input: DesktopHistoryPlotInput, width: Double, enabled: Bool) {
        isEnabled = enabled
        isTabStop = enabled
        // Keep the actor-isolated closure construction separate from optional clearing.
        if enabled {
            selectPoint = { x, width in input.pick(x: x, width: width) }
            selectReading = { input.step($0) }
            clearSelection = input.clear
        } else {
            selectPoint = nil
            selectReading = nil
            clearSelection = nil
        }
        plotWidth = width
        AutomationProperties.setName(self, input.label)
        AutomationProperties.setItemStatus(self, input.value)
    }

    override func onPointerPressed(_ event: WinUI.PointerRoutedEventArgs!) throws {
        guard isEnabled, pointerID == nil, let event, let pointer = event.pointer,
              let point = try event.getCurrentPoint(self),
              point.pointerDeviceType != .mouse || point.properties?.isLeftButtonPressed == true,
              try capturePointer(pointer) else { return try super.onPointerPressed(event) }
        pointerID = pointer.pointerId
        _ = try? focus(.pointer)
        pick(x: Double(point.position.x))
        event.handled = true
    }

    override func onPointerMoved(_ event: WinUI.PointerRoutedEventArgs!) throws {
        guard let event, let pointerID, event.pointer?.pointerId == pointerID,
              let point = try event.getCurrentPoint(self) else { return try super.onPointerMoved(event) }
        pick(x: Double(point.position.x))
        event.handled = true
    }

    override func onPointerReleased(_ event: WinUI.PointerRoutedEventArgs!) throws {
        guard let event, let pointer = event.pointer, pointer.pointerId == pointerID else {
            return try super.onPointerReleased(event)
        }
        pointerID = nil
        try releasePointerCapture(pointer)
        event.handled = true
    }

    override func onPointerCaptureLost(_ event: WinUI.PointerRoutedEventArgs!) throws {
        if event?.pointer?.pointerId == pointerID { pointerID = nil }
        try super.onPointerCaptureLost(event)
    }

    override func onPointerCanceled(_ event: WinUI.PointerRoutedEventArgs!) throws {
        if event?.pointer?.pointerId == pointerID { pointerID = nil }
        try super.onPointerCanceled(event)
    }

    override func onKeyDown(_ event: WinUI.KeyRoutedEventArgs!) throws {
        guard let event else { return }
        switch event.key {
        case .left: step(.previous)
        case .right: step(.next)
        case .home: step(.first)
        case .end: step(.last)
        case .escape:
            guard let clearSelection else { return }
            MainActor.assumeIsolated { clearSelection() }
        default: return try super.onKeyDown(event)
        }
        event.handled = true
    }

    private func pick(x: Double) {
        guard let selectPoint else { return }
        let width = plotWidth
        // Native input callbacks run on the window dispatcher. Never send a WinUI object across.
        MainActor.assumeIsolated { selectPoint(x, width) }
    }

    private func step(_ direction: DesktopHistoryGeometry.ReadingStep) {
        guard let selectReading else { return }
        MainActor.assumeIsolated { selectReading(direction) }
    }
}
#elseif os(macOS)
/// Offscreen AppKit verification exercises the same event mapping and binding, not WinUI.
final class DesktopHistoryPlotControl: NSView {
    private var input: DesktopHistoryPlotInput?

    convenience init() { self.init(frame: .zero) }

    override var acceptsFirstResponder: Bool { input != nil }

    func update(input: DesktopHistoryPlotInput, width: Double, enabled: Bool) {
        self.input = enabled ? input : nil
        setAccessibilityElement(enabled)
        setAccessibilityRole(.group)
        setAccessibilityIdentifier(DesktopHistoryPlotInput.automationID)
        setAccessibilityLabel(input.label)
        setAccessibilityValue(input.value)
        setAccessibilityHelp(DesktopHistoryPlotInput.help)
    }

    override func mouseDown(with event: NSEvent) {
        guard acceptsFirstResponder else { return }
        window?.makeFirstResponder(self)
        pick(event)
    }

    override func mouseDragged(with event: NSEvent) { pick(event) }

    override func keyDown(with event: NSEvent) {
        guard let input else { return }
        switch event.keyCode {
        case 123: input.step(.previous)
        case 124: input.step(.next)
        case 115: input.step(.first)
        case 119, 36, 49: input.step(.last)
        case 53: input.clear()
        default: super.keyDown(with: event)
        }
    }

    private func pick(_ event: NSEvent) {
        input?.pick(x: Double(convert(event.locationInWindow, from: nil).x), width: Double(bounds.width))
    }
}
#endif
