// Windows-only SwiftPM module for the specific primitives used by FleetReportMinerPreview.
@_exported import Foundation
import UWP
import WinUI

public protocol View {
    associatedtype Body: View
    var body: Body { get }
    var native: FrameworkElement { get }
}

public extension View {
    var native: FrameworkElement { body.native }
}

public struct Element: View {
    public let native: FrameworkElement
    public var body: Element { self }
    init(_ view: FrameworkElement) { native = view }
}

public struct DynamicTypeSize {
    public init() {}
    public var isAccessibilitySize: Bool { UISettings().textScaleFactor >= 1.5 }
}

public struct EnvironmentValues {
    public var dynamicTypeSize: DynamicTypeSize { DynamicTypeSize() }
}

@propertyWrapper public struct Environment<Value> {
    private let path: KeyPath<EnvironmentValues, Value>
    public init(_ path: KeyPath<EnvironmentValues, Value>) { self.path = path }
    public var wrappedValue: Value { EnvironmentValues()[keyPath: path] }
}

@resultBuilder public enum Children {
    public static func buildExpression<V: View>(_ value: V) -> [FrameworkElement] { [value.native] }
    public static func buildBlock(_ items: [FrameworkElement]...) -> [FrameworkElement] { items.flatMap { $0 } }
    public static func buildOptional(_ item: [FrameworkElement]?) -> [FrameworkElement] { item ?? [] }
}

public enum Alignment { case leading, topLeading }
public enum Edge { case top }
public enum Heading { case isHeader }
public enum Grouping { case contain, combine }
public enum FontSize: Double { case headline = 20, subheadline = 15, caption = 13, caption2 = 12 }
public enum Weight: UInt16 { case regular = 400, medium = 500, semibold = 600 }
public struct RoundedRectangle {
    let radius: Double
    public init(cornerRadius: Double) { radius = cornerRadius }
}

public enum FleetTheme {
    case surface, secondary, warning, ink

    // Single-window UI. The host sets the resolved system or user selection before building each page.
    public static var dark = false

    public var brush: SolidColorBrush {
        let rgb: UInt32
        switch self {
        case .ink: rgb = Self.dark ? 0xF6F7F8 : 0x141A20
        case .surface: rgb = Self.dark ? 0x192226 : 0xF6F6F7
        case .secondary: rgb = Self.dark ? 0xC2C9CC : 0x475569
        case .warning: rgb = Self.dark ? 0xFFB42C : 0x924000
        }
        return SolidColorBrush(UWP.Color(a: 255, r: UInt8(rgb >> 16), g: UInt8((rgb >> 8) & 255), b: UInt8(rgb & 255)))
    }
}

public struct Text: View {
    public let body: Element

    public init(_ string: String) {
        let block = TextBlock()
        block.text = string
        block.textWrapping = .wrap
        block.foreground = FleetTheme.ink.brush
        body = Element(block)
    }
}

public struct Label: View {
    public let body: Element

    public init(_ title: String, systemImage: String) {
        let symbol = ["checkmark.circle": "✓", "wifi.slash": "⊘", "questionmark.circle": "?"][systemImage] ?? systemImage
        let label = Text(symbol + "  " + title)
        AutomationProperties.setName(label.native, title)
        body = label.body
    }
}

public struct Divider: View {
    public let body: Element

    public init() {
        let line = Border()
        line.height = 1
        line.background = FleetTheme.secondary.brush
        line.opacity = 0.3
        body = Element(line)
    }
}

public struct VStack: View {
    public let body: Element

    public init(alignment: Alignment = .leading, spacing: Double, @Children content: () -> [FrameworkElement]) {
        let stack = StackPanel()
        stack.spacing = spacing
        for view in content() {
            view.horizontalAlignment = .stretch
            if let text = view as? TextBlock { text.textAlignment = .left }
            stack.children.append(view)
        }
        body = Element(stack)
    }
}

public extension View where Body == Element {
    func fleetFont(_ size: FontSize, weight: Weight = .regular) -> Element {
        guard let text = native as? TextBlock else { preconditionFailure("Expected a text primitive") }
        text.fontSize = size.rawValue
        text.fontWeight.weight = weight.rawValue
        return body
    }

    func foregroundStyle(_ style: FleetTheme) -> Element {
        guard let text = native as? TextBlock else { preconditionFailure("Expected a text primitive") }
        text.foreground = style.brush
        return body
    }

    func monospacedDigit() -> Element {
        guard let text = native as? TextBlock else { preconditionFailure("Expected a text primitive") }
        text.fontFamily = FontFamily("Consolas")
        return body
    }

    func accessibilityAddTraits(_ trait: Heading) -> Element {
        AutomationProperties.setHeadingLevel(native, .level1)
        return body
    }

    func accessibilityIdentifier(_ id: String) -> Element {
        AutomationProperties.setAutomationId(native, id)
        return body
    }

    func accessibilityElement(children: Grouping) -> Element {
        AutomationProperties.setAccessibilityView(native, .content)
        if children == .combine, let stack = native as? StackPanel {
            var labels: [String] = []
            for index in 0..<stack.children.size {
                if let text = stack.children.getAt(index) as? TextBlock {
                    labels.append(text.text)
                    AutomationProperties.setAccessibilityView(text, .raw)
                }
            }
            AutomationProperties.setName(stack, labels.joined(separator: ", "))
        }
        return body
    }

    func fixedSize(horizontal: Bool, vertical: Bool) -> Element {
        native.horizontalAlignment = horizontal ? .left : .stretch
        native.verticalAlignment = vertical ? .top : .stretch
        return body
    }

    func frame(maxWidth: Double, maxHeight: Double? = nil, alignment: Alignment) -> Element {
        native.maxWidth = maxWidth
        native.horizontalAlignment = .stretch
        if let maxHeight { native.maxHeight = maxHeight }
        if alignment == .topLeading { native.verticalAlignment = .top }
        return body
    }

    func padding(_ edge: Edge, _ amount: Double) -> Element {
        native.margin.top = amount
        return body
    }

    func padding(_ amount: Double) -> Element {
        let panel = Border()
        panel.padding = .init(left: amount, top: amount, right: amount, bottom: amount)
        panel.child = native
        return Element(panel)
    }

    func background(_ color: FleetTheme, in shape: RoundedRectangle) -> Element {
        let panel = Border()
        panel.background = color.brush
        panel.cornerRadius = .init(topLeft: shape.radius, topRight: shape.radius,
                                   bottomRight: shape.radius, bottomLeft: shape.radius)
        panel.child = native
        return Element(panel)
    }
}
