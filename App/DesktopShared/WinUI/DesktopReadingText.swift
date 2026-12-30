@_spi(Backends) import SwiftCrossUI
#if os(Windows)
import UWP
import WinUI
#elseif os(macOS)
import AppKit
import AppKitBackend
#endif

/// A text leaf for the row's labels and numeric readings. The pinned WinUI backend measures
/// a different TextBlock from the visible one and ignores font design, so an inspect-only
/// change would lay out with the wrong metrics. Measure the styled TextBlock directly.
struct DesktopReadingText: View {
    let text: String
    var oneLine = false
    var minimumScale = 1.0
    var identifier: String?
    var spokenText: String?
    /// The AppKit validation backend creates non-selectable text with no explicit AX element.
    var exposeAsElement = false
    /// The original unformatted value determines the direction across display unit changes.
    var rollingValue: Double?

    #if os(Windows)
    var body: some View { EmptyView() }

    func asWidget<Backend: BaseAppBackend>(
        _ children: any ViewGraphNodeChildren, backend: Backend
    ) -> Backend.Widget {
        if rollingValue != nil {
            let reading = DesktopRollingReading()
            reading.configure()
            return AnyWidget(reading).concreteWidget(for: Backend.self)
        }
        return AnyWidget(Self.makeBlock()).concreteWidget(for: Backend.self)
    }

    func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, proposedSize: ProposedViewSize,
        environment: EnvironmentValues, backend: Backend
    ) -> ViewLayoutResult {
        let element: WinUI.FrameworkElement = AnyWidget(widget).into()
        let roll = element as? DesktopRollingReading
        guard let block = roll?.measurement ?? (element as? WinUI.TextBlock) else {
            fatalError("Expected a rolling reading or a text block")
        }
        // Controls are positioned in integer DIPs by the pinned backend.
        let available = proposedSize.width.flatMap { $0.isFinite ? max(0, $0.rounded(.down)) : nil }
        configure(block, text: text, width: available, environment: environment, backend: backend)
        let size = measure(block, width: available)
        return .leafView(size: ViewSize(min(size.width, available ?? size.width), size.height))
    }

    func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, layout: ViewLayoutResult,
        environment: EnvironmentValues, backend: Backend
    ) {
        let element: WinUI.FrameworkElement = AnyWidget(widget).into()
        let roll = element as? DesktopRollingReading
        guard let block = roll?.current ?? (element as? WinUI.TextBlock) else {
            fatalError("Expected a rolling reading or a text block")
        }
        let size = layout.size
        // Only commit changes the accessible reading. Layout probes use a detached TextBlock.
        if let roll, let rollingValue {
            if roll.willRoll(to: text, value: rollingValue, size: size), let old = roll.lastText {
                configure(roll.outgoing, text: old, width: size.width, environment: environment, backend: backend)
                roll.prepareOutgoing(size: size)
            }
            roll.update(to: text, value: rollingValue, size: size)
        }
        configure(block, text: text, width: size.width, environment: environment, backend: backend)
        block.width = size.width
        block.height = size.height
        backend.setSize(of: widget, to: layout.size.vector)
        if let identifier { AutomationProperties.setAutomationId(block, identifier) }
        AutomationProperties.setName(block, spokenText ?? text)
    }

    fileprivate static func makeBlock() -> WinUI.TextBlock {
        let block = WinUI.TextBlock()
        block.isTextScaleFactorEnabled = true
        block.lineStackingStrategy = .maxHeight
        block.textTrimming = .characterEllipsis
        return block
    }

    private func configure<Backend: BaseAppBackend>(
        _ block: WinUI.TextBlock, text: String, width: Double?,
        environment: EnvironmentValues, backend: Backend
    ) {
        let font = environment.resolvedFont
        backend.updateTextView(AnyWidget(block).concreteWidget(for: Backend.self), content: text, environment: environment)
        block.lineHeight = 0 // Use the native line height for this font and the user's text scale.
        block.textWrapping = oneLine ? .noWrap : .wrap
        block.maxLines = oneLine ? 1 : 0
        // Pinned WinUI bindings do not expose the OpenType numeral alignment setter.
        // Use equal-width figures for the rolling value without changing other text.
        let family = font.design == .monospaced || rollingValue != nil ? "Consolas" : "Segoe UI"
        if block.fontFamily?.source != family { block.fontFamily = WinUI.FontFamily(family) }
        if oneLine && minimumScale < 1, let width, width > 0 {
            let ideal = measure(block, width: nil).width
            block.fontSize = font.pointSize * Self.scale(available: width, ideal: ideal, minimum: minimumScale)
        }
    }

    private func measure(_ block: WinUI.TextBlock, width: Double?) -> ViewSize {
        // A previous commit has fixed dimensions. Clear them before a fresh measurement.
        block.width = .nan
        block.height = .nan
        try? block.measure(.init(width: Float(width.map { max(1, $0) } ?? .infinity), height: .infinity))
        let size = block.desiredSize
        return ViewSize(Double(size.width).rounded(.up), Double(size.height).rounded(.up))
    }
    #elseif os(macOS)
    var body: some View {
        Text(text)
            .inspect([.onCreate, .afterUpdate]) { (field: NSTextField) in
                if let identifier { field.setAccessibilityIdentifier(identifier) }
                field.setAccessibilityLabel(spokenText ?? text)
                if exposeAsElement { field.setAccessibilityElement(true) }
                field.maximumNumberOfLines = oneLine ? 1 : 0
                field.cell?.lineBreakMode = oneLine ? .byTruncatingTail : .byWordWrapping
            }
            .lineLimit(oneLine ? 1 : nil)
    }
    #endif

    nonisolated static func scale(available: Double, ideal: Double, minimum: Double) -> Double {
        guard ideal.isFinite, ideal > 0, available.isFinite else { return 1 }
        return max(minimum, min(1, available / ideal))
    }
}

#if os(Windows)
/// Two native layers implement the headline's 250 ms directional numeric transition.
/// Only the current value is in the control view of UI Automation.
@MainActor
private final class DesktopRollingReading: WinUI.Canvas {
    let current = DesktopReadingText.makeBlock()
    let outgoing = DesktopReadingText.makeBlock()
    let measurement = DesktopReadingText.makeBlock()
    private let currentOffset = WinUI.TranslateTransform()
    private let outgoingOffset = WinUI.TranslateTransform()
    private let viewport = WinUI.RectangleGeometry()
    private let settings = UWP.UISettings()
    private var storyboard: WinUI.Storyboard?
    private var dimensions = ViewSize.zero
    private var lastValue: Double?
    private(set) var lastText: String?

    func configure() {
        clip = viewport
        current.renderTransform = currentOffset
        outgoing.renderTransform = outgoingOffset
        outgoing.isHitTestVisible = false
        AutomationProperties.setAccessibilityView(outgoing, .raw)
        outgoing.opacity = 0
        children.append(current)
        children.append(outgoing)
        unloaded.addHandler { [weak self] _, _ in self?.stopRolling() }
    }

    func willRoll(to text: String, value: Double, size: ViewSize) -> Bool {
        isLoaded && settings.animationsEnabled && lastText != nil && lastText != text
            && value.isFinite && size.height > 0 && size.width > 0
    }

    func prepareOutgoing(size: ViewSize) {
        outgoing.width = size.width
        outgoing.height = size.height
    }

    func update(to text: String, value: Double, size: ViewSize) {
        let animate = willRoll(to: text, value: value, size: size)
        let direction = value >= (lastValue ?? value) ? 1.0 : -1.0
        if animate || lastText != text || dimensions != size || !settings.animationsEnabled { stopRolling() }
        dimensions = size
        viewport.rect = .init(x: 0, y: 0, width: Float(size.width), height: Float(size.height))
        lastText = text
        lastValue = value
        guard animate else { return }
        let offset = direction * size.height
        let animation = WinUI.Storyboard()
        addMotion(to: animation, target: currentOffset, property: "Y", from: offset, to: 0)
        addMotion(to: animation, target: outgoingOffset, property: "Y", from: 0, to: -offset)
        addMotion(to: animation, target: outgoing, property: "Opacity", from: 1, to: 0)
        do {
            try animation.begin()
            storyboard = animation
        } catch {
            stopRolling()
        }
    }

    private func stopRolling() {
        try? storyboard?.stop()
        storyboard = nil
        currentOffset.y = 0
        outgoingOffset.y = 0
        outgoing.opacity = 0
    }

    private func addMotion(
        to storyboard: WinUI.Storyboard, target: WinUI.DependencyObject, property: String,
        from: Double, to: Double
    ) {
        let ease = WinUI.CubicEase()
        ease.easingMode = .easeInOut
        let timeline = WinUI.DoubleAnimation()
        timeline.from = from
        timeline.to = to
        timeline.duration = .init(timeSpan: .init(duration: 2_500_000), type: .timeSpan)
        timeline.fillBehavior = .stop
        timeline.easingFunction = ease
        WinUI.Storyboard.setTarget(timeline, target)
        WinUI.Storyboard.setTargetProperty(timeline, property)
        storyboard.children.append(timeline)
    }
}
#endif
