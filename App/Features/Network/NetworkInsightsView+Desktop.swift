#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#if os(Windows)
import WinUI
import WinUIBackend
import UWP
import WindowsFoundation
#elseif os(macOS)
import AppKit
import AppKitBackend
#endif

/// Native leaves used by the original Network Insights composition when the pinned
/// desktop backend does not provide a SwiftUI control. The Apple source branch remains
/// in the original views.
struct NetworkDesktopSectionLabel: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .fleetFont(.title3, weight: .semibold)
                .foregroundColor(FleetTheme.ink)
                .accessibilityIdentifier("network.section.\(title)")
                .accessibilityLabel(title)
            if let subtitle {
                Text(subtitle)
                    .fleetFont(.subheadline)
                    .foregroundColor(FleetTheme.secondary)
            }
        }
    }
}

struct NetworkDesktopSymbol: View {
    let name: String
    var size: Double = 18

    private var glyph: String {
        switch name {
        case "network": "◉"
        case "clock": "◷"
        case "arrow.clockwise": "↻"
        case "flask": "◇"
        case "lock.shield": "▣"
        case "wifi.slash": "⌁"
        case "slider.horizontal.3": "☷"
        case "circle.hexagongrid.fill": "⊞"
        case "point.3.connected.trianglepath.dotted": "⋈"
        case "square.stack.3d.up": "▤"
        case "magnifyingglass.circle": "⌕"
        case "magnifyingglass": "⌕"
        case "checkmark.circle": "✓"
        case "person.crop.circle": "◉"
        case "chart.bar": "▥"
        case "tray": "▱"
        case "bitcoinsign": "₿"
        case "gauge.with.dots.needle.67percent": "◴"
        case "exclamationmark.circle": "!"
        default: "•"
        }
    }

    var body: some View {
        Text(glyph).font(.system(size: size, weight: .semibold))
            .accessibilityHidden(true)
    }
}

struct NetworkDesktopLabel: View {
    let title: String
    let symbol: String

    var body: some View {
        HStack(spacing: 7) {
            NetworkDesktopSymbol(name: symbol, size: 14)
            Text(title)
        }
        .accessibilityIdentifier("network.label.\(title)")
        .accessibilityLabel(title)
    }
}

struct NetworkDesktopCoinIcon: View {
    let ticker: String
    var size: Double = 40

    var body: some View {
        Text(ticker == "BTC" ? "₿" : ticker)
            .font(.system(size: ticker == "BTC" ? size * 0.54 : size * 0.28, weight: .bold))
            .foregroundColor(FleetTheme.buttonInk)
            .frame(width: size, height: size)
            .background(FleetTheme.accent)
            .desktopDecorativeArtwork()
    }
}

struct NetworkDesktopSourceLink: View {
    let label: String
    let source: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).fleetFont(.caption, weight: .semibold)
            Text(source).fleetFont(.caption2).foregroundColor(FleetTheme.secondary)
                .lineLimit(1)
        }
        .accessibilityIdentifier("network.source.\(label)")
        .accessibilityLabel("\(label), \(source)")
    }
}

struct NetworkDesktopNoteRow: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            NetworkDesktopSymbol(name: symbol, size: 16)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).fleetFont(.headline)
                Text(message).fleetFont(.callout).foregroundColor(FleetTheme.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct NetworkDesktopGridItem: Identifiable {
    let id: String
    let content: AnyView
}

struct NetworkDesktopGrid: View {
    let items: [NetworkDesktopGridItem]
    let minimumWidth: Double
    let maximumColumns: Int
    let spacing: Double

    var body: some View {
        DesktopAdaptiveGrid(items, minimumWidth: minimumWidth, columnSpacing: spacing,
                            rowSpacing: spacing, maximumColumns: maximumColumns) { $0.content }
    }
}

struct NetworkDesktopMetricRow: View {
    let title: String
    let value: String
    var id: String?

    var body: some View {
        HStack(spacing: 10) {
            Text(title).fleetFont(.subheadline).foregroundColor(FleetTheme.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(value).fleetFont(.subheadline, weight: .semibold)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityIdentifier(id ?? "network.metric.\(title)")
        .accessibilityLabel("\(title), \(value)")
    }
}

struct NetworkDesktopActionButton: View {
    let title: String
    let identifier: String
    var isEnabled = true
    var status = ""
    let action: () -> Void

    var body: some View {
        Button { if isEnabled { action() } } label: { Text(title) }
            .desktopSidebarControl(title, id: identifier, help: title, status: status)
            .disabled(!isEnabled)
    }
}

/// The original pool pages own their content; only the two-column layout is substituted.
struct NetworkDesktopPair<First: View, Second: View>: View {
    let minimumWidth: Double
    let spacing: Double
    @ViewBuilder let first: () -> First
    @ViewBuilder let second: () -> Second

    var body: some View {
        NetworkDesktopGrid(items: [.init(id: "first", content: AnyView(first())),
                                  .init(id: "second", content: AnyView(second()))],
                           minimumWidth: minimumWidth, maximumColumns: 2, spacing: spacing)
    }
}

struct NetworkDesktopPoolBanner<Content: View>: View {
    let symbol: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            content().frame(maxWidth: .infinity, alignment: .leading)
            NetworkDesktopPoolGlyph(symbol: symbol, tint: FleetTheme.accent, size: 36)
        }
        .fleetCard(padding: 18, border: FleetTheme.accent.opacity(0.30), cornerRadius: 24)
    }
}

struct NetworkDesktopPoolGlyph: View {
    let symbol: String
    let tint: SwiftCrossUI.Color
    var size: Double = 18

    var body: some View {
        NetworkDesktopSymbol(name: symbol, size: size)
            .foregroundColor(tint)
            .frame(width: size + 24, height: size + 24)
            .fleetCard(padding: 0, fill: tint.opacity(0.11), cornerRadius: 12)
    }
}

struct NetworkDesktopProviderLink: View {
    let title: String
    let address: String
    let identifier: String
    @Environment(\.desktopExternalActionsEnabled) private var externalActionsEnabled

    var body: some View {
        NetworkDesktopActionButton(title: title, identifier: identifier, isEnabled: externalActionsEnabled) {
            guard let url = URL(string: address), url.scheme == "https", url.host != nil else { return }
            #if os(Windows)
            _ = UWP.Launcher.launchUriAsync(WindowsFoundation.Uri(url.absoluteString))
            #elseif os(macOS)
            NSWorkspace.shared.open(url)
            #endif
        }
    }
}

extension SwiftCrossUI.TextField {
    func networkDesktopLookupField(id: String) -> some View {
        let label = "CKPool Bitcoin payout address"
        #if os(Windows)
        return inspect([.onCreate, .afterUpdate]) { (field: WinUI.TextBox) in
            AutomationProperties.setAutomationId(field, id)
            AutomationProperties.setName(field, label)
            field.useSystemFocusVisuals = true
        }
        #elseif os(macOS)
        return inspect([.onCreate, .afterUpdate]) { (field: NSTextField) in
            field.setAccessibilityIdentifier(id)
            field.setAccessibilityLabel(label)
        }
        #endif
    }
}

extension SwiftCrossUI.View {
    /// SwiftUI's style color operation maps to the pinned backend's native foreground color.
    func foregroundStyle(_ color: SwiftCrossUI.Color) -> some View { foregroundColor(color) }

    /// Attach automation identity to the actual native widget, not a lookalike wrapper.
    func accessibilityIdentifier(_ identifier: String) -> some View {
        inspect([.onCreate, .afterUpdate]) { view in
            #if os(Windows)
            if let element = view as? WinUI.FrameworkElement {
                AutomationProperties.setAutomationId(element, identifier)
            }
            #elseif os(macOS)
            (view as? NSView)?.setAccessibilityIdentifier(identifier)
            #endif
        }
    }

    /// Hide only decorative leaves from the platform accessibility tree.
    func accessibilityHidden(_ hidden: Bool) -> some View {
        inspect([.onCreate, .afterUpdate]) { view in
            guard hidden else { return }
            #if os(Windows)
            if let element = view as? WinUI.UIElement {
                AutomationProperties.setAccessibilityView(element, .raw)
            }
            #elseif os(macOS)
            (view as? NSView)?.setAccessibilityElement(false)
            #endif
        }
    }

    /// Map SwiftUI's spoken label to the platform's native accessible name.
    func accessibilityLabel(_ label: String) -> some View {
        inspect([.onCreate, .afterUpdate]) { view in
            #if os(Windows)
            if let element = view as? WinUI.FrameworkElement {
                AutomationProperties.setName(element, label)
            }
            #elseif os(macOS)
            (view as? NSView)?.setAccessibilityLabel(label)
            #endif
        }
    }
}
#endif
