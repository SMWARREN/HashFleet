@_spi(Backends) import SwiftCrossUI

#if os(Windows)
import UWP
import WinUI
import WinUIBackend
import WinSDK
#elseif os(macOS)
import AppKit
import AppKitBackend
#endif

/// Owns native focus handles, not route or selection state. Rebuilding or filtering a
/// row must not keep a detached widget alive. A newly shown search box takes focus on load.
@MainActor final class DesktopSidebarFocus {
    struct StateValue {
        let focus: DesktopSidebarFocus
        @MainActor init() { focus = DesktopSidebarFocus() }
    }

    enum Target: Hashable, Sendable {
        case find, search, destination(FleetSidebarDestination)
    }

    #if os(Windows)
    typealias Control = WinUI.Control
    #elseif os(macOS)
    typealias Control = NSView
    #endif

    private final class WeakControl {
        weak var value: Control?
        var onMove: (@MainActor @Sendable (Bool) -> Void)?

        init(_ value: Control, onMove: (@MainActor @Sendable (Bool) -> Void)?) {
            self.value = value
            self.onMove = onMove
        }
    }

    private var controls: [Target: WeakControl] = [:]
    private var pending: Target?

    func register(_ control: Control, for target: Target, onMove: (@MainActor @Sendable (Bool) -> Void)? = nil) {
        if let existing = controls[target], existing.value === control {
            existing.onMove = onMove
            completeRequest(for: target, at: control)
            return
        }
        controls = controls.filter { $0.value.value != nil }
        controls[target] = WeakControl(control, onMove: onMove)
        #if os(Windows)
        control.loaded.addHandler { [weak self, weak control] _, _ in
            guard let control else { return }
            MainActor.assumeIsolated { self?.completeRequest(for: target, at: control) }
        }
        if target == .find {
            let accelerator = WinUI.KeyboardAccelerator()
            accelerator.key = .f
            accelerator.modifiers = .control
            control.keyboardAccelerators.append(accelerator)
            AutomationProperties.setAcceleratorKey(control, "Ctrl+F")
        }
        if case .destination = target {
            control.keyDown.addHandler { [weak self, weak control] _, event in
                guard let event, let control, event.key == .up || event.key == .down else { return }
                MainActor.assumeIsolated {
                    guard let registration = self?.controls[target], registration.value === control,
                          let move = registration.onMove else { return }
                    event.handled = true
                    move(event.key == .down)
                }
            }
        }
        #endif
        completeRequest(for: target, at: control)
    }

    func request(_ target: Target) {
        pending = target
        if let control = controls[target]?.value {
            completeRequest(for: target, at: control)
        }
    }

    private func completeRequest(for target: Target, at control: Control) {
        guard pending == target, controls[target]?.value === control else { return }
        #if os(Windows)
        guard control.isLoaded, (try? control.focus(.keyboard)) == true else { return }
        try? control.startBringIntoView()
        #elseif os(macOS)
        guard control.window?.makeFirstResponder(control) == true else { return }
        #endif
        pending = nil
    }
}

@MainActor extension SwiftCrossUI.Button {
    func desktopSidebarControl(
        _ title: String, id: String, help: String? = nil, status: String = "",
        focus: DesktopSidebarFocus? = nil, target: DesktopSidebarFocus.Target? = nil,
        onMove: (@MainActor @Sendable (Bool) -> Void)? = nil, minerCommands: FleetMinerRowCommands? = nil,
        compactFocus: Bool = false
    ) -> some View {
        #if os(Windows)
        inspect([.onCreate, .afterUpdate]) { (button: WinUI.Button) in
            configureDesktopButton(button, title: title, id: id, help: help,
                                   status: status, compactFocus: compactFocus)
            if let focus, let target { focus.register(button, for: target, onMove: onMove) }
            if let minerCommands { installDesktopMinerContextMenu(minerCommands, on: button) }
        }
        #elseif os(macOS)
        inspect([.onCreate, .afterUpdate]) { (button: NSView) in
            button.setAccessibilityIdentifier(id)
            button.setAccessibilityLabel(title)
            // The pinned AppKit custom button derives its label only from a direct text child.
            // Provide a native AX title for composed controls as well.
            button.setAccessibilityTitle(title)
            button.setAccessibilityValue(status.isEmpty ? nil : status)
            button.toolTip = help
            if let focus, let target { focus.register(button, for: target, onMove: onMove) }
            if let minerCommands { installDesktopMinerContextMenu(minerCommands, on: button) }
        }
        #endif
    }
}

#if os(Windows)
@MainActor private func configureDesktopButton(_ button: WinUI.Button, title: String, id: String,
                                               help: String?, status: String, compactFocus: Bool) {
    // Inspect the button itself. A second chained inspector may see the outer layout widget.
    if compactFocus, AutomationProperties.getAutomationId(button) != id {
        installDesktopCompactFocus(on: button)
    }
    AutomationProperties.setAutomationId(button, id)
    AutomationProperties.setName(button, title)
    AutomationProperties.setItemStatus(button, status)
    button.useSystemFocusVisuals = true
    if let help {
        ToolTipService.setToolTip(button, help)
        AutomationProperties.setHelpText(button, help)
    }
}

/// Keep the system focus visual and brushes. Use a lighter inset only in normal
/// themes, and restore the system geometry for contrast themes or an unknown setting.
@MainActor func installDesktopCompactFocus(on control: WinUI.FrameworkElement) {
    control.useSystemFocusVisuals = true
    control.gettingFocus.addHandler { [weak control] _, _ in
        guard let control else { return }
        MainActor.assumeIsolated {
            var contrast = HIGHCONTRASTW()
            contrast.cbSize = UINT(MemoryLayout<HIGHCONTRASTW>.size)
            let readContrast = SystemParametersInfoW(UINT(SPI_GETHIGHCONTRAST), contrast.cbSize, &contrast, 0)
            if readContrast, contrast.dwFlags & DWORD(HCF_HIGHCONTRASTON) == 0 {
                control.focusVisualMargin = .init(left: 2, top: 2, right: 2, bottom: 2)
                control.focusVisualPrimaryThickness = .init(left: 1, top: 1, right: 1, bottom: 1)
            } else {
                try? control.clearValue(WinUI.FrameworkElement.focusVisualMarginProperty)
                try? control.clearValue(WinUI.FrameworkElement.focusVisualPrimaryThicknessProperty)
            }
        }
    }
}
#endif

// The pinned Menu uses the backend's simple Button as its popover trigger.
@MainActor extension SwiftCrossUI.Menu {
    func desktopSidebarControl(_ title: String, id: String, status: String = "") -> some View {
        #if os(Windows)
        inspect([.onCreate, .afterUpdate]) { (widget: WinUI.FrameworkElement) in
            guard let button = widget as? WinUI.Button else { return }
            AutomationProperties.setAutomationId(button, id)
            AutomationProperties.setName(button, title)
            AutomationProperties.setItemStatus(button, status)
            button.useSystemFocusVisuals = true
        }
        #elseif os(macOS)
        inspect([.onCreate, .afterUpdate]) { (button: NSView) in
            button.setAccessibilityIdentifier(id)
            button.setAccessibilityLabel(title)
            button.setAccessibilityValue(status.isEmpty ? nil : status)
        }
        #endif
    }
}

#if os(Windows)
/// An icon-only trigger with the same native flyout and choices as the text menu.
struct DesktopMinerColumnPicker: View {
    let fittingColumns: Int
    let columns: Int
    @SwiftCrossUI.Binding var preferred: Int

    private var countLabel: String { columns == 1 ? "1 column" : "\(columns) columns" }

    var body: some View {
        let selection = $preferred
        Button {} label: {
            FleetOverviewGlyph(kind: .columns)
                .frame(width: 40, height: 26)
                .fleetCard(padding: 0, fill: FleetTheme.raised, border: .clear, borderWidth: 0, cornerRadius: 13)
                .frame(minWidth: 44, minHeight: 44)
        }
        .inspect([.onCreate, .afterUpdate]) { (button: WinUI.Button) in
            configureDesktopButton(button, title: "Miner card columns", id: "dashboard.macColumns",
                                   help: "Choose how many columns the dashboard can use",
                                   status: countLabel, compactFocus: true)
            let flyout = (button.flyout as? WinUI.MenuFlyout) ?? WinUI.MenuFlyout()
            let limits = 0...max(1, fittingColumns)
            let selected = selection.wrappedValue
            if flyout.items.count == limits.count,
               limits.allSatisfy({ (flyout.items[$0] as? WinUI.ToggleMenuFlyoutItem)?.isChecked == ($0 == selected) }) {
                return
            }
            flyout.items.clear()
            for limit in limits {
                let item = WinUI.ToggleMenuFlyoutItem()
                item.text = limit == 0 ? "Automatic" : "\(limit) \(limit == 1 ? "column" : "columns")"
                item.isChecked = selected == limit
                AutomationProperties.setAutomationId(item, "dashboard.macColumns.\(limit)")
                item.click.addHandler { _, _ in MainActor.assumeIsolated { selection.wrappedValue = limit } }
                flyout.items.append(item)
            }
            if button.flyout == nil { button.flyout = flyout }
        }
        .buttonStyle(.plain)
    }
}
#endif

/// The toolkit probes stack children with infinity to discover flexibility, but its
/// native Button requires a finite label size. Ask for the label's ideal size on an
/// unbounded axis while preserving its full-width layout on actual finite offers.
struct DesktopMeasuredControlLabel<Content: View>: View {
    let content: Content
    let body = EmptyView()

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    func children<Backend: BaseAppBackend>(
        backend: Backend, snapshots: [ViewGraphSnapshotter.NodeSnapshot]?, environment: EnvironmentValues
    ) -> any ViewGraphNodeChildren {
        let node = AnyViewGraphNode(for: content, backend: backend, environment: environment)
        return MeasuredControlLabelChildren(node: node)
    }

    func asWidget<Backend: BaseAppBackend>(
        _ children: any ViewGraphNodeChildren, backend: Backend
    ) -> Backend.Widget {
        (children as! MeasuredControlLabelChildren<Content>).node.widget.into()
    }

    func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, proposedSize: ProposedViewSize,
        environment: EnvironmentValues, backend: Backend
    ) -> ViewLayoutResult {
        let node = (children as! MeasuredControlLabelChildren<Content>).node
        return node.computeLayout(
            with: content,
            proposedSize: ProposedViewSize(
                proposedSize.width.flatMap { $0.isFinite ? $0 : nil },
                proposedSize.height.flatMap { $0.isFinite ? $0 : nil }
            ),
            environment: environment
        )
    }

    func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, layout: ViewLayoutResult,
        environment: EnvironmentValues, backend: Backend
    ) {
        _ = (children as! MeasuredControlLabelChildren<Content>).node.commit()
    }
}

@MainActor
private struct MeasuredControlLabelChildren<Content: View>: ViewGraphNodeChildren {
    let node: AnyViewGraphNode<Content>
    var widgets: [AnyWidget] { [node.widget] }
    var erasedNodes: [ErasedViewGraphNode] { [.init(wrapping: node)] }
}

/// This is the same two commands from the original menu, with native menu items and focus.
struct DesktopSidebarMinerActions: View {
    let add: @MainActor @Sendable () -> Void
    let reviewDelete: @MainActor @Sendable () -> Void

    #if os(macOS)
    private struct MenuState {
        let popup: DesktopSidebarAppKitMenu
        @MainActor init() { popup = DesktopSidebarAppKitMenu() }
    }
    @State private var menu = MenuState()
    #endif

    private var button: SwiftCrossUI.Button<some View> {
        Button {
            #if os(macOS)
            menu.popup.open()
            #endif
        } label: {
            DesktopSidebarGlyph(kind: .more).icon(FleetTheme.accent)
                .frame(width: 44, height: 44)
        }
    }

    var body: some View {
        #if os(Windows)
        button.desktopSidebarFlyout(addTitle: "Add miner…", deleteTitle: "Delete all miners…",
                                     deleteID: "sidebar.deleteAllMiners", add: add, reviewDelete: reviewDelete)
            .buttonStyle(.plain)
        #elseif os(macOS)
        button.inspect([.onCreate, .afterUpdate]) { (view: NSView) in
                view.setAccessibilityIdentifier("sidebar.minerActions")
                view.setAccessibilityLabel("Miner actions")
                view.toolTip = "Miner actions"
                menu.popup.configure(anchor: view, add: add, reviewDelete: reviewDelete)
            }
            .buttonStyle(.plain)
        #endif
    }
}

#if os(Windows)
@MainActor private extension SwiftCrossUI.Button {
    func desktopSidebarFlyout(
        addTitle: String, deleteTitle: String, deleteID: String,
        add: @escaping @MainActor @Sendable () -> Void,
        reviewDelete: @escaping @MainActor @Sendable () -> Void
    ) -> some View {
        inspect(.onCreate) { (button: WinUI.Button) in
            let menu = WinUI.MenuFlyout()
            let addItem = WinUI.MenuFlyoutItem()
            addItem.text = addTitle
            addItem.click.addHandler { _, _ in MainActor.assumeIsolated { add() } }
            let deleteItem = WinUI.MenuFlyoutItem()
            deleteItem.text = deleteTitle
            AutomationProperties.setAutomationId(deleteItem, deleteID)
            deleteItem.click.addHandler { _, _ in MainActor.assumeIsolated { reviewDelete() } }
            menu.items.append(addItem)
            menu.items.append(WinUI.MenuFlyoutSeparator())
            menu.items.append(deleteItem)
            AutomationProperties.setName(button, "Miner actions")
            AutomationProperties.setAutomationId(button, "sidebar.minerActions")
            ToolTipService.setToolTip(button, "Miner actions")
            button.useSystemFocusVisuals = true
            button.flyout = menu
        }
    }
}
#elseif os(macOS)
@MainActor private final class DesktopSidebarAppKitMenu: NSObject {
    private weak var anchor: NSView?
    private var add: (@MainActor @Sendable () -> Void)?
    private var reviewDelete: (@MainActor @Sendable () -> Void)?

    func configure(anchor: NSView, add: @escaping @MainActor @Sendable () -> Void,
                   reviewDelete: @escaping @MainActor @Sendable () -> Void) {
        self.anchor = anchor
        self.add = add
        self.reviewDelete = reviewDelete
    }

    func open() {
        guard let anchor else { return }
        let menu = NSMenu()
        let addItem = NSMenuItem(title: "Add miner…", action: #selector(addMiner), keyEquivalent: "")
        addItem.target = self
        let delete = NSMenuItem(title: "Delete all miners…", action: #selector(confirmDeletion), keyEquivalent: "")
        delete.target = self
        menu.items = [addItem, .separator(), delete]
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: anchor.bounds.height), in: anchor)
    }

    @objc private func addMiner() { add?() }
    @objc private func confirmDeletion() { reviewDelete?() }
}
#endif

@MainActor extension SwiftCrossUI.TextField {
    func desktopSidebarSearchField(
        id: String, focus: DesktopSidebarFocus,
        close: @escaping @MainActor @Sendable () -> Void
    ) -> some View {
        #if os(Windows)
        inspect(.onCreate) { (field: WinUI.FrameworkElement) in
            guard let field = field as? WinUI.TextBox else { return }
            AutomationProperties.setName(field, "Find a miner")
            AutomationProperties.setAutomationId(field, id)
            field.isSpellCheckEnabled = false
            field.keyDown.addHandler { _, event in
                guard let event, event.key == .escape else { return }
                event.handled = true
                MainActor.assumeIsolated { close() }
            }
            focus.register(field, for: .search)
        }
        #elseif os(macOS)
        inspect(.onCreate) { (field: NSView) in
            field.setAccessibilityIdentifier(id)
            field.setAccessibilityLabel("Find a miner")
            focus.register(field, for: .search)
        }
        #endif
    }
}

extension View {
    func desktopSidebarText(id: String? = nil, isHeading: Bool = false) -> some View {
        #if os(Windows)
        inspect(.onCreate) { (element: WinUI.FrameworkElement) in
            if let id { AutomationProperties.setAutomationId(element, id) }
            if isHeading { AutomationProperties.setHeadingLevel(element, .level1) }
        }
        #elseif os(macOS)
        inspect(.onCreate) { (element: NSView) in
            if let id { element.setAccessibilityIdentifier(id) }
        }
        #endif
    }
}

/// Size-independent fallbacks for sidebar controls only. Destination art has its own shared map.
struct DesktopSidebarGlyph: SwiftCrossUI.Shape {
    enum Kind: Sendable { case search, add, addCircle, more, up, down, clear, trash, stack, check }
    let kind: Kind

    func path(in bounds: SwiftCrossUI.Path.Rect) -> SwiftCrossUI.Path {
        func p(_ x: Double, _ y: Double) -> SIMD2<Double> {
            SIMD2(bounds.x + x * bounds.width / 16, bounds.y + y * bounds.height / 16)
        }
        func line(_ x: Double, _ y: Double, _ endX: Double, _ endY: Double) -> SwiftCrossUI.Path {
            .init().move(to: p(x, y)).addLine(to: p(endX, endY))
        }
        func circle(_ x: Double, _ y: Double, _ r: Double, in path: SwiftCrossUI.Path = .init()) -> SwiftCrossUI.Path {
            path.addCircle(center: p(x, y), radius: r * min(bounds.width, bounds.height) / 16)
        }
        switch kind {
        case .search: return circle(6.5, 6.5, 4.6).move(to: p(10, 10)).addLine(to: p(14, 14))
        case .add: return line(3, 8, 13, 8).move(to: p(8, 3)).addLine(to: p(8, 13))
        case .addCircle: return circle(8, 8, 6.5).move(to: p(5, 8)).addLine(to: p(11, 8))
                .move(to: p(8, 5)).addLine(to: p(8, 11))
        case .more: return [5.0, 8.0, 11.0].reduce(circle(8, 8, 6.5)) { circle($1, 8, 0.35, in: $0) }
        case .up: return line(4, 10, 8, 6).addLine(to: p(12, 10))
        case .down: return line(4, 6, 8, 10).addLine(to: p(12, 6))
        case .check: return line(3, 8, 7, 12).addLine(to: p(13, 4))
        case .clear: return circle(8, 8, 6.5).move(to: p(6, 6)).addLine(to: p(10, 10))
                .move(to: p(10, 6)).addLine(to: p(6, 10))
        case .trash: return line(3, 4.5, 13, 4.5).move(to: p(6, 4.5)).addLine(to: p(6, 2.5))
                .addLine(to: p(10, 2.5)).addLine(to: p(10, 4.5)).move(to: p(4.5, 4.5))
                .addLine(to: p(5.5, 14)).addLine(to: p(10.5, 14)).addLine(to: p(11.5, 4.5))
        case .stack: return line(2, 6, 8, 3).addLine(to: p(14, 6)).addLine(to: p(8, 9)).addLine(to: p(2, 6))
                .move(to: p(2, 9)).addLine(to: p(8, 12)).addLine(to: p(14, 9))
                .move(to: p(2, 12)).addLine(to: p(8, 15)).addLine(to: p(14, 12))
        }
    }
}

@MainActor extension DesktopSidebarGlyph {
    func icon(_ tint: SwiftCrossUI.Color, size: Double = 16) -> some View {
        stroke(tint, style: .init(width: 1.5, cap: .round, join: .round))
            .frame(width: size, height: size)
            .desktopDecorativeArtwork()
    }
}
