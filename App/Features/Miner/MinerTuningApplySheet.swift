import Foundation
#if HASHFLEET_DESKTOP_ADAPTER
@_spi(Backends) import SwiftCrossUI
#if os(Windows)
import WinUI
#endif
#else
import SwiftUI
#endif
import HashFleetCore

struct MinerTuningApplyReview: Identifiable {
    let id = UUID()
    let payload: JSONValue
    let summary: String
    let json: String
    let isBeyondReference: Bool
}

struct MinerTuningApplySheet: View {
    let device: MinerDevice
    let review: MinerTuningApplyReview
    let onApply: () -> Void
    @Environment(\.dismiss) private var dismiss
    #if HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.desktopTextScale) private var textScale
    #if os(Windows)
    @Environment(\.window) private var window
    #endif
    #else
    @Environment(\.dynamicTypeSize) private var textSize
    #endif

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        let size = desktopSize
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) { reviewContent }
                    .padding(16)
            }
            actions.padding(.horizontal, 16).padding(.vertical, 12).layoutPriority(1)
        }
        .frame(width: size.width, height: size.height)
        .fleetOverviewInk(FleetTheme.ink)
        .background(FleetTheme.canvas)
        #else
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                reviewContent
                actions
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .foregroundStyle(FleetTheme.ink)
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 540, height: 420, startsCompactOnPhone: true, compactPhoneHeight: 520)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityIdentifier("tuningSession.confirmation")
        #endif
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    private var desktopSize: (width: Double, height: Double) {
        #if os(Windows)
        if let window = window as? WinUI.Window, let root = window.content?.xamlRoot,
           root.size.width > 0, root.size.height > 0 {
            return DesktopScrollableSheet<EmptyView>.fittingDimensions(
                height: 420, textScale: textScale, availableWidth: Double(root.size.width),
                availableHeight: Double(root.size.height)
            )
        }
        #endif
        return (540, 420)
    }
    #endif

    @ViewBuilder private var reviewContent: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        VStack(alignment: .leading, spacing: 4) {
            Text("Apply tuning change?").fleetFont(.title2, weight: .semibold)
                .fleetOverviewID("tuningSession.confirmation.title", heading: true)
            Text(device.name).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
        }
        #else
        MinerToolMasthead(title: "Apply tuning change?", deviceName: device.name,
                          symbol: "gauge.with.dots.needle.67percent",
                          identifier: "tuningSession.confirmation.title")
        #endif
        summaryCard
        requestCard
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            #if HASHFLEET_DESKTOP_ADAPTER
            Text("Board-wide settings").fleetFont(.headline)
                .fleetOverviewID("tuningSession.confirmation.scope", heading: true)
            #else
            Label("Board-wide settings", systemImage: "cpu").fleetFont(.headline).accessibilityAddTraits(.isHeader)
            #endif
            Text(device.address)
                .fleetOverviewID("tuningSession.confirmation.address")
                .fleetFont(.caption, design: .monospaced)
                .fleetOverviewInk(FleetTheme.secondary)
            Text(review.summary)
                .fleetOverviewID("tuningSession.confirmation.summary")
                .fleetFont(.subheadline, weight: .medium)
            if review.isBeyondReference {
                referenceWarning
                    .fleetFont(.caption, weight: .medium)
                    .fleetOverviewInk(FleetTheme.warning)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 14)
    }

    private var referenceWarning: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        Text("Above the firmware reference")
        #else
        Label("Above the firmware reference", systemImage: "exclamationmark.triangle")
        #endif
    }

    private var requestCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("PATCH /api/system")
                #if HASHFLEET_DESKTOP_ADAPTER
                .fleetOverviewID("tuningSession.confirmation.endpoint", heading: true)
                #else
                .accessibilityAddTraits(.isHeader)
                #endif
                .fleetFont(.caption, weight: .semibold, design: .monospaced)
                .fleetOverviewInk(FleetTheme.accent)
            Text(review.json)
                .fleetOverviewID("tuningSession.confirmation.json")
                .fleetFont(.caption, design: .monospaced)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .textSelection(.enabled)
                #endif
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 14)
    }

    private var actions: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopOverviewAxis(stacked: textScale >= FleetTypography.expandedTextScale) {
            Button("Cancel") { dismiss() }
                .desktopSidebarControl("Cancel", id: "tuningSession.confirmation.cancel")
            Button("Apply changes") {
                onApply()
                dismiss()
            }
            .desktopSidebarControl("Apply changes", id: "tuningSession.confirmation.apply")
        }
        #else
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button("Cancel", role: .cancel) { dismiss() }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("tuningSession.confirmation.cancel")
            Button("Apply changes", role: .destructive) {
                onApply()
                dismiss()
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .accessibilityIdentifier("tuningSession.confirmation.apply")
        }
        #endif
    }
}
