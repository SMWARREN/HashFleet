import Foundation
@_spi(Backends) import SwiftCrossUI
#if os(Windows)
import WinUI
import WindowsFoundation
#else
import AppKit
import AppKitBackend
#endif

#if os(Windows)
private typealias GuidedNativeView = WinUI.FrameworkElement
#else
private typealias GuidedNativeView = NSView
#endif

/// Only the requested anchor registers, and only within the active lesson's graph.
/// Duplicate requests in one layout fail closed rather than choosing an arbitrary control.
@MainActor
private final class DesktopGuidedAnchor {
    private weak var widget: GuidedNativeView?
    private var ambiguous = false

    var uniqueWidget: GuidedNativeView? { ambiguous ? nil : widget }

    func reset() {
        widget = nil
        ambiguous = false
    }

    func register(_ candidate: GuidedNativeView) {
        if let widget, widget !== candidate { ambiguous = true }
        widget = candidate
    }
}

private struct DesktopGuidedAnchorKey: EnvironmentKey {
    static let defaultValue: DesktopGuidedAnchor? = nil
}

private extension EnvironmentValues {
    var desktopGuidedAnchor: DesktopGuidedAnchor? {
        get { self[DesktopGuidedAnchorKey.self] }
        set { self[DesktopGuidedAnchorKey.self] = newValue }
    }
}

struct DesktopGuidedTarget<Content: View>: View {
    let id: String
    let content: Content
    @Environment(\.fleetGuidedDemo) private var isGuided
    @Environment(\.fleetGuidedTargetID) private var requestedID
    @Environment(\.desktopGuidedAnchor) private var anchor

    var body: some View {
        if isGuided, requestedID == id, let anchor {
            content.inspect(.afterUpdate) { (view: GuidedNativeView) in anchor.register(view) }
        } else {
            content
        }
    }
}

/// Native container for the real SwiftCrossUI page. The page is not an input surface.
/// The only actionable control lives in the native overlay, at the measured target.
struct DesktopGuidedViewport<Content: View>: View {
    let targetID: String
    let actionTitle: String
    let isInteractive: Bool
    let action: @MainActor () -> Void
    let content: Content
    let body = EmptyView()

    init(targetID: String, actionTitle: String, isInteractive: Bool, action: @escaping @MainActor () -> Void,
         @ViewBuilder content: () -> Content) {
        self.targetID = targetID
        self.actionTitle = actionTitle
        self.isInteractive = isInteractive
        self.action = action
        self.content = content()
    }

    func children<Backend: BaseAppBackend>(
        backend: Backend,
        snapshots: [ViewGraphSnapshotter.NodeSnapshot]?, environment: EnvironmentValues
    ) -> any ViewGraphNodeChildren {
        let anchor = DesktopGuidedAnchor()
        return DesktopGuidedChildren(anchor: anchor,
            node: AnyViewGraphNode(for: content, backend: backend, environment: restricted(environment, anchor: anchor)))
    }

    func asWidget<Backend: BaseAppBackend>(_ children: any ViewGraphNodeChildren, backend: Backend) -> Backend.Widget {
        let child = children.requiring(DesktopGuidedChildren<Content>.self)
        let nativePage: GuidedNativeView = child.node.widget.into()
        let host = DesktopGuidedNativeHost(page: nativePage)
        return AnyWidget(host).concreteWidget(for: Backend.self)
    }

    func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren,
        proposedSize: ProposedViewSize, environment: EnvironmentValues, backend: Backend
    ) -> ViewLayoutResult {
        let child = children.requiring(DesktopGuidedChildren<Content>.self)
        let viewport = ViewSize(Self.length(proposedSize.width), Self.length(proposedSize.height))
        let result = child.node.computeLayout(with: content, proposedSize: ProposedViewSize(viewport),
                                             environment: restricted(environment, anchor: child.anchor))
        return ViewLayoutResult(size: viewport, childResults: [result])
    }

    private static func length(_ value: Double?) -> Double {
        guard let value, value.isFinite else { return 0 }
        return max(0, value)
    }

    func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren,
        layout: ViewLayoutResult, environment: EnvironmentValues, backend: Backend
    ) {
        let child = children.requiring(DesktopGuidedChildren<Content>.self)
        child.anchor.reset()
        _ = child.node.commit()
        backend.setSize(of: widget, to: layout.size.vector)
        let host: DesktopGuidedNativeHost = AnyWidget(widget).into()
        host.configure(target: child.anchor.uniqueWidget, size: layout.size,
            presentation: .init(targetID: targetID, title: actionTitle, interactive: isInteractive,
                scrim: FleetTheme.canvas.opacity(environment.colorScheme == .dark ? 0.64 : 0.72).resolve(in: environment),
                accent: FleetTheme.accent.resolve(in: environment),
                buttonInk: FleetTheme.buttonInk.resolve(in: environment), action: action))
        #if os(macOS)
        host.restrictInteractions(backend: backend, environment: environment)
        #endif
    }

    private func restricted(_ environment: EnvironmentValues, anchor: DesktopGuidedAnchor) -> EnvironmentValues {
        environment.with(\.isEnabled, false)
            .with(\.fleetGuidedDemo, true)
            .with(\.fleetGuidedTargetID, targetID)
            .with(\.desktopGuidedAnchor, anchor)
    }
}

@MainActor
private struct DesktopGuidedChildren<Content: View>: ViewGraphNodeChildren {
    let anchor: DesktopGuidedAnchor
    let node: AnyViewGraphNode<Content>
    var widgets: [AnyWidget] { [node.widget] }
    var erasedNodes: [ErasedViewGraphNode] { [.init(wrapping: node)] }
}

struct DesktopGuidedAppearance {
    let targetID: String
    let title: String
    let interactive: Bool
    let scrim: SwiftCrossUI.Color.Resolved
    let accent: SwiftCrossUI.Color.Resolved
    let buttonInk: SwiftCrossUI.Color.Resolved
    let action: @MainActor () -> Void

    static let waitingTitle = "Preparing this view…"
    static let radius: CGFloat = 16
}

/// An input handler may be invoked twice before the reactive lesson graph commits.
/// Clear the ticket only when a different lesson presentation is mounted.
struct DesktopGuidedActivationGate {
    private var targetID: String?
    private var interactive = false
    private var consumed = false

    mutating func configure(_ presentation: DesktopGuidedAppearance) {
        if targetID != presentation.targetID || interactive != presentation.interactive {
            consumed = false
        }
        targetID = presentation.targetID
        interactive = presentation.interactive
    }

    mutating func take() -> Bool {
        guard interactive, !consumed else { return false }
        consumed = true
        return true
    }
}

#if os(macOS)
/// AppKit is the offscreen compatibility test backend, not the shipping SwiftUI Mac host.
final class DesktopGuidedNativeHost: NSView {
    private let restrictedPage = RestrictedPage()
    private let glass = SpotlightGlass()
    private let activation = NSButton()
    private let highlight = NSView()
    private let waiting = NSTextField(labelWithString: DesktopGuidedAppearance.waitingTitle)
    private weak var target: NSView?
    private var lessonAppearance: DesktopGuidedAppearance?
    private var revealTask: Task<Void, Never>?
    private var expectedSize = ViewSize.zero
    private var activationGate = DesktopGuidedActivationGate()

    override var isFlipped: Bool { true }

    init(page: NSView) {
        super.init(frame: .zero)
        clipsToBounds = true
        super.addSubview(restrictedPage)
        page.translatesAutoresizingMaskIntoConstraints = false
        restrictedPage.addSubview(page)
        NSLayoutConstraint.activate([page.leftAnchor.constraint(equalTo: restrictedPage.leftAnchor),
                                     page.topAnchor.constraint(equalTo: restrictedPage.topAnchor)])
        glass.autoresizingMask = [.width, .height]
        addSubview(glass)
        activation.isTransparent = true
        activation.focusRingType = .exterior
        activation.setAccessibilityIdentifier("tour.tapTarget")
        activation.target = self
        activation.action = #selector(activate)
        addSubview(activation)
        highlight.setAccessibilityElement(true)
        highlight.setAccessibilityRole(.group)
        highlight.setAccessibilityIdentifier("tour.highlight")
        addSubview(highlight)
        waiting.setAccessibilityIdentifier("tour.preparing")
        waiting.alignment = .center
        addSubview(waiting)
        activation.isHidden = true
        highlight.isHidden = true
        setAccessibilityIdentifier("tour.spotlight")
    }

    required init?(coder: NSCoder) { nil }

    func configure(target: NSView?, size: ViewSize, presentation: DesktopGuidedAppearance) {
        let changed = self.target !== target || expectedSize != size || lessonAppearance?.interactive != presentation.interactive
        self.target = target
        lessonAppearance = presentation
        activationGate.configure(presentation)
        expectedSize = size
        glass.scrim = Self.native(presentation.scrim)
        glass.accent = Self.native(presentation.accent)
        activation.setAccessibilityLabel(presentation.title)
        highlight.setAccessibilityLabel("Highlighted area: \(presentation.title)")
        if changed {
            revealTask?.cancel()
            revealTask = nil
            present(nil)
        }
        needsLayout = true
        if changed { scheduleReveal() }
    }

    override func layout() {
        super.layout()
        restrictedPage.frame = bounds
        glass.frame = bounds
        // AppKit lays out a scroll document and its controls after laying out the host.
        // Do not expose an overlay at their old coordinates while a reveal is pending.
        if revealTask == nil {
            restrictedPage.layoutSubtreeIfNeeded()
            updateSpotlight()
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            revealTask?.cancel()
            revealTask = nil
            present(nil)
        } else {
            scheduleReveal()
        }
    }

    func restrictInteractions<Backend: BaseAppBackend>(backend: Backend, environment: EnvironmentValues) {
        guard let backend = backend as? AppKitBackend else { return }
        // AppKitBackend 0.11.0's NSCustomButton accessibilityPerformPress does not check
        // isEnabled. Close that path as well as excluding the entire sample from AX.
        var descendants = restrictedPage.subviews
        while let view = descendants.popLast() {
            descendants.append(contentsOf: view.subviews)
            view.setAccessibilityElement(false)
            if let button = view as? NSCustomButton {
                let style: ButtonStyle = button.subviews.contains(where: { $0 is NSButton }) ? .bordered : .plain
                backend.updateButton(button,
                    environment: environment.with(\.isEnabled, false).with(\.buttonStyle, style), action: {})
            } else if let control = view as? NSControl {
                control.isEnabled = false
            }
        }
        if let first = window?.firstResponder as? NSView, first.isDescendant(of: restrictedPage) {
            window?.makeFirstResponder(nil)
        }
    }

    private func scheduleReveal() {
        guard window != nil, target != nil, revealTask == nil else { return }
        revealTask = Task { @MainActor [weak self] in
            for delay in [0, 40, 120] {
                do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
                guard let self, !Task.isCancelled else { return }
                self.layoutSubtreeIfNeeded()
                self.restrictedPage.layoutSubtreeIfNeeded()
                // The page may still be hidden during its first layout. Keep the
                // overlay inactive and use the remaining bounded reveal attempts.
                guard let target = self.validTarget() else {
                    self.present(nil)
                    continue
                }
                if let scroll = target.enclosingScrollView, scroll.isDescendant(of: self.restrictedPage),
                   let document = scroll.documentView {
                    var region = target.convert(target.bounds, to: document)
                    let maxHeight = max(1, scroll.contentView.bounds.height - 24)
                    if region.height > maxHeight {
                        if !document.isFlipped { region.origin.y = region.maxY - maxHeight }
                        region.size.height = maxHeight
                    }
                    document.scrollToVisible(region.insetBy(dx: 0, dy: -12))
                    scroll.layoutSubtreeIfNeeded()
                }
                self.updateSpotlight()
            }
            self?.revealTask = nil
        }
    }

    private func validTarget() -> NSView? {
        guard let target, window != nil, target.window === window,
              target.isDescendant(of: restrictedPage), !target.isHiddenOrHasHiddenAncestor else { return nil }
        return target
    }

    private func measuredTarget() -> CGRect? {
        guard let target = validTarget() else { return nil }
        var visible = target.convert(target.bounds, to: self)
        var ancestor = target.superview
        while let view = ancestor, view !== restrictedPage {
            if let clip = view as? NSClipView {
                visible = visible.intersection(clip.convert(clip.bounds, to: self))
            }
            ancestor = view.superview
        }
        return FleetTourGeometry.clippedTarget(visible, outset: 0, in: bounds)
    }

    private func updateSpotlight() { present(measuredTarget()) }

    private func present(_ visible: CGRect?) {
        glass.hole = visible.flatMap { FleetTourGeometry.clippedTarget($0, outset: FleetTourGeometry.highlightOutset, in: bounds) }
        glass.needsDisplay = true
        activation.isHidden = visible == nil || lessonAppearance?.interactive != true
        activation.isEnabled = !activation.isHidden
        highlight.isHidden = visible == nil || lessonAppearance?.interactive == true
        if let visible {
            activation.frame = visible
            highlight.frame = visible
        }
        waiting.isHidden = visible != nil
        let length = min(240, bounds.width)
        waiting.frame = NSRect(x: (bounds.width - length) / 2, y: (bounds.height - 24) / 2, width: length, height: 24)
    }

    @objc private func activate() {
        guard !activation.isHidden, activation.isEnabled, let lessonAppearance,
              activation.frame == measuredTarget(), activationGate.take() else { return }
        lessonAppearance.action()
    }
}

private final class RestrictedPage: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .group }
    override func accessibilityChildren() -> [Any]? { [] }
}

private final class SpotlightGlass: NSView {
    var scrim = NSColor.clear
    var accent = NSColor.clear
    var hole: CGRect?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let outer = NSBezierPath(rect: bounds)
        let inner = hole.map { NSBezierPath(roundedRect: $0, xRadius: DesktopGuidedAppearance.radius,
                                           yRadius: DesktopGuidedAppearance.radius) }
        if let inner { outer.append(inner) }
        outer.windingRule = .evenOdd
        scrim.setFill()
        outer.fill()
        accent.setStroke()
        inner?.lineWidth = 2
        inner?.stroke()
    }
}

extension DesktopGuidedNativeHost {
    fileprivate static func native(_ color: SwiftCrossUI.Color.Resolved) -> NSColor {
        NSColor(srgbRed: CGFloat(color.red), green: CGFloat(color.green), blue: CGFloat(color.blue), alpha: CGFloat(color.opacity))
    }
}
#endif
