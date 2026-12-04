import SwiftUI

enum FleetMacSheetLayout {
    static func preferredSize(in viewport: CGSize) -> CGSize {
        let width = viewport.width.isFinite && viewport.width > 0 ? viewport.width : 1024
        let height = viewport.height.isFinite && viewport.height > 0 ? viewport.height : 768
        // Keep a visible margin around desktop sheets without forcing a narrow Mac window to grow.
        return CGSize(width: max(1, width - min(64, width * 0.08)),
                      height: max(1, height - min(48, height * 0.08)))
    }
}

struct FleetMacPageSheetModifier: ViewModifier {
    @Environment(\.fleetWindowViewport) private var viewport
    @Environment(\.fleetFullWindowPresentation) private var fillsWindow

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(macOS)
        if fillsWindow {
            content
                .environment(\.fleetStandalonePage, false)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let size = FleetMacSheetLayout.preferredSize(in: viewport)
            if #available(macOS 15.0, *) {
                content
                    .environment(\.fleetStandalonePage, false)
                    .frame(width: size.width, height: size.height)
                    .presentationSizing(.fitted)
                    .presentationDetents([.large])
            } else {
                content
                    .environment(\.fleetStandalonePage, false)
                    .frame(idealWidth: size.width, idealHeight: size.height)
                    .presentationDetents([.large])
            }
        }
        #else
        if fillsWindow {
            content
                .environment(\.fleetStandalonePage, false)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if FleetLayout.isMac {
            let size = FleetMacSheetLayout.preferredSize(in: viewport)
            if #available(iOS 18.0, *) {
                content
                    .environment(\.fleetStandalonePage, false)
                    .frame(width: size.width, height: size.height)
                    .presentationSizing(.fitted)
                    .presentationDetents([.large])
            } else {
                content
                    .environment(\.fleetStandalonePage, false)
                    .frame(idealWidth: size.width, idealHeight: size.height)
                    .presentationDetents([.large])
            }
        } else if #available(iOS 18.0, *) {
            content.environment(\.fleetStandalonePage, false).presentationSizing(.page)
        } else {
            content.environment(\.fleetStandalonePage, false)
        }
        #endif
    }
}

struct FleetMinerDialogSizing: ViewModifier {
    let width: CGFloat
    let height: CGFloat
    let startsCompactOnPhone: Bool
    @Environment(\.fleetWindowViewport) private var viewport
    @State private var measuredHeight: CGFloat = 0
    #if os(iOS)
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private let compactPhoneHeight: CGFloat?
    private let compactDetent: PresentationDetent
    @State private var detent: PresentationDetent
    #endif

    init(width: CGFloat, height: CGFloat, startsCompactOnPhone: Bool, compactPhoneHeight: CGFloat?) {
        self.width = width
        self.height = height
        self.startsCompactOnPhone = startsCompactOnPhone
        #if os(iOS)
        self.compactPhoneHeight = compactPhoneHeight
        let compactDetent = compactPhoneHeight.map { PresentationDetent.height($0) } ?? .medium
        self.compactDetent = compactDetent
        _detent = State(initialValue: compactDetent)
        #endif
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        let dialog = content.scrollBounceBehavior(.basedOnSize)
        #if os(macOS)
        let available = FleetMacSheetLayout.preferredSize(in: viewport)
        let fittedWidth = min(width, available.width)
        let fittedHeight = min(max(height, measuredHeight), available.height)
        if #available(macOS 15.0, *) {
            dialog
                .onScrollGeometryChange(for: CGFloat.self) { geometry in
                    max(0, geometry.contentSize.height + geometry.contentInsets.top
                        + geometry.contentInsets.bottom - geometry.containerSize.height)
                } action: { _, overflow in
                    if overflow > 1 {
                        measuredHeight = max(measuredHeight, fittedHeight + overflow.rounded(.up))
                    }
                }
                .frame(width: fittedWidth, height: fittedHeight)
                .presentationSizing(.fitted)
        } else {
            dialog.frame(width: fittedWidth, height: fittedHeight)
        }
        #else
        if #available(iOS 18.0, *), startsCompactOnPhone, !textSize.isAccessibilitySize,
           compactPhoneHeight == nil || verticalSizeClass != .compact {
            dialog
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    let containerHeight = max(geometry.containerSize.height, compactPhoneHeight ?? 0)
                    return geometry.contentSize.height + geometry.contentInsets.top + geometry.contentInsets.bottom
                        > containerHeight + 1
                } action: { _, needsMoreSpace in
                    if needsMoreSpace { detent = .large }
                }
                .presentationDetents([compactDetent, .large], selection: $detent)
        } else {
            dialog.presentationDetents([.large])
        }
        #endif
    }
}

extension View {
    func fleetMinerDialog(
        width: CGFloat, height: CGFloat, startsCompactOnPhone: Bool = false, compactPhoneHeight: CGFloat? = nil
    ) -> some View {
        modifier(FleetMinerDialogSizing(width: width, height: height, startsCompactOnPhone: startsCompactOnPhone,
                                       compactPhoneHeight: compactPhoneHeight))
    }
}

struct FleetAcknowledgementSheet: View {
    let title: String
    let context: String
    let symbol: String
    let message: String
    let identifier: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ViewThatFits(in: .vertical) {
            receiptContent.fixedSize(horizontal: false, vertical: true)
            ScrollView { receiptContent }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 510, height: 310, startsCompactOnPhone: true, compactPhoneHeight: 350)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("\(identifier).sheet")
    }

    private var receiptContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            MinerToolMasthead(title: title, deviceName: context, symbol: symbol,
                              identifier: "\(identifier).title")
            Text(message)
                .fleetFont(.subheadline)
                .foregroundStyle(FleetTheme.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 14)
                .accessibilityIdentifier("\(identifier).message")
            Button("Done", role: .cancel) { dismiss() }
                .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("\(identifier).done")
        }
        .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
    }
}
