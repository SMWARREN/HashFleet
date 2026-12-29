#if os(Windows)
import UWP
import WinAppSDK
import WinUI
import WindowsFoundation

/// A native resize target over the visible one-point divider. App content and routes stay outside it.
final class DesktopSplitResizeHandle: WinUI.Button {
    private weak var reference: WinUI.Canvas?
    private var paneWidth = 0.0
    private var resize: (@MainActor (Double) -> Void)?
    private var drag: (id: UInt32, originX: Double, width: Double)?

    init(relativeTo reference: WinUI.Canvas) {
        self.reference = reference
        super.init()
        let brush = WinUI.SolidColorBrush()
        brush.color = UWP.Color(a: 0, r: 0, g: 0, b: 0)
        background = brush
        borderThickness = .init()
        padding = .init()
        minWidth = 0
        minHeight = 0
        isTabStop = true
        useSystemFocusVisuals = true
        protectedCursor = InputSystemCursor.create(.sizeWestEast)
        AutomationProperties.setAutomationId(self, "workspace.sidebarResize")
        AutomationProperties.setName(self, "Resize sidebar")
        AutomationProperties.setHelpText(self, "Left or Right to resize. Home or End to set a limit. Enter to reset the width.")
        click.addHandler { [weak self] _, _ in self?.requestResize(Double(FleetSidebarWidth.ideal)) }
    }

    func update(width paneWidth: Double, height: Double, visible: Bool, resize: @escaping @MainActor (Double) -> Void) {
        self.paneWidth = paneWidth
        self.resize = resize
        width = 8
        self.height = height
        Canvas.setLeft(self, paneWidth - 3)
        Canvas.setTop(self, 0)
        visibility = visible ? .visible : .collapsed
        if !visible { drag = nil }
    }

    override func onPointerPressed(_ event: WinUI.PointerRoutedEventArgs!) throws {
        guard drag == nil, let event, let pointer = event.pointer, let reference,
              let point = try event.getCurrentPoint(reference),
              point.pointerDeviceType != .mouse || point.properties?.isLeftButtonPressed == true,
              try capturePointer(pointer) else { return }
        drag = (pointer.pointerId, Double(point.position.x), paneWidth)
        _ = try? focus(.pointer)
        event.handled = true
    }

    override func onPointerMoved(_ event: WinUI.PointerRoutedEventArgs!) throws {
        guard let event, let drag, event.pointer?.pointerId == drag.id,
              let reference, let point = try event.getCurrentPoint(reference) else { return }
        requestResize(drag.width + Double(point.position.x) - drag.originX)
        event.handled = true
    }

    override func onPointerReleased(_ event: WinUI.PointerRoutedEventArgs!) throws {
        guard let event, let pointer = event.pointer, pointer.pointerId == drag?.id else { return }
        drag = nil
        try releasePointerCapture(pointer)
        event.handled = true
    }

    override func onPointerCaptureLost(_ event: WinUI.PointerRoutedEventArgs!) throws {
        if event?.pointer?.pointerId == drag?.id { drag = nil }
        try super.onPointerCaptureLost(event)
    }

    override func onPointerCanceled(_ event: WinUI.PointerRoutedEventArgs!) throws {
        if event?.pointer?.pointerId == drag?.id { drag = nil }
        try super.onPointerCanceled(event)
    }

    override func onKeyDown(_ event: WinUI.KeyRoutedEventArgs!) throws {
        guard let event else { return }
        switch event.key {
        case .left: requestResize(paneWidth - 10)
        case .right: requestResize(paneWidth + 10)
        case .home: requestResize(Double(FleetSidebarWidth.minimum))
        case .end: requestResize(Double(FleetSidebarWidth.maximum))
        default: return try super.onKeyDown(event)
        }
        event.handled = true
    }

    private func requestResize(_ width: Double) {
        // WinUI sends control events on the window's main dispatcher thread.
        guard let resize else { return }
        MainActor.assumeIsolated { resize(width) }
    }
}

extension WinUI.FrameworkElement {
    func clipToSplitBounds(width: Int, height: Int) {
        let previous = clip
        let geometry = previous ?? WinUI.RectangleGeometry()
        geometry.rect = .init(x: 0, y: 0, width: Float(width), height: Float(height))
        if previous == nil { clip = geometry }
    }
}
#endif
