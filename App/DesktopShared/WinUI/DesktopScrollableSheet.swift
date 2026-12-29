@_spi(Backends) import SwiftCrossUI
#if os(Windows)
import WinUI
#endif

/// Keep dismissal visible when the native dialog body overflows at larger text sizes.
struct DesktopScrollableSheet<Content: View>: View {
    let id: String
    let height: Double
    var doneAlignment: Alignment = .trailing
    var scrollLabel: String? = nil
    var expandsToFitText = false
    var fixedHeader: AnyView? = nil
    @ViewBuilder let content: () -> Content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.fleetGuidedDemo) private var isGuided
    #if os(Windows)
    @Environment(\.window) private var window
    @Environment(\.desktopTextScale) private var textScale
    #endif

    var body: some View {
        Group {
            if isGuided {
                panel.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let size = dimensions
                panel.frame(width: size.width, height: size.height)
            }
        }
        .fleetOverviewInk(FleetTheme.ink)
        .background(FleetTheme.canvas)
        .fleetOverviewID("\(id).sheet")
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let fixedHeader {
                fixedHeader
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .layoutPriority(1)
            }
            scrollBody
            // The original lesson root owns dismissal, not the embedded picker.
            if !isGuided {
                Button("Done") { dismiss() }
                    .desktopSidebarControl("Done", id: "\(id).done", compactFocus: scrollLabel != nil)
                    .frame(maxWidth: .infinity, alignment: doneAlignment)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .layoutPriority(1)
            }
        }
    }

    private var dimensions: (width: Double, height: Double) {
        #if os(Windows)
        if expandsToFitText, let window = window as? WinUI.Window,
           let root = window.content?.xamlRoot, root.size.width > 0, root.size.height > 0 {
            return Self.fittingDimensions(height: height, textScale: textScale,
                                          availableWidth: Double(root.size.width),
                                          availableHeight: Double(root.size.height))
        }
        #endif
        return (640, height)
    }

    static func fittingDimensions(height: Double, textScale: Double,
                                  availableWidth: Double, availableHeight: Double) -> (width: Double, height: Double) {
        // Leave room for native ContentDialog chrome and separation from the window edges.
        let chromeAllowance = 80.0
        let expansion = min(1, max(0, textScale - 1))
        // The WinUI body at default text size needs a little more room than AppKit.
        let preferredHeight = height + 16 + 176 * expansion
        return (min(640 + 160 * expansion, max(1, availableWidth - chromeAllowance)),
                min(preferredHeight, max(1, availableHeight - chromeAllowance)))
    }

    private var scrollBody: some View {
        ScrollView { content().padding(16) }
            #if os(Windows)
            .inspect([.onCreate, .afterUpdate]) { (scroll: WinUI.ScrollViewer) in
                guard let scrollLabel else { return }
                let scrollID = "\(id).scroll"
                if AutomationProperties.getAutomationId(scroll) != scrollID {
                    installDesktopCompactFocus(on: scroll)
                }
                // A text-only viewport needs a tab stop only when it can scroll.
                // Interactive contents keep their own tab order.
                scroll.isTabStop = scroll.verticalScrollMode == .enabled
                AutomationProperties.setName(scroll, scrollLabel)
                AutomationProperties.setAutomationId(scroll, scrollID)
            }
            #endif
    }
}
