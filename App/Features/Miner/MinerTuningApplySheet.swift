import SwiftUI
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
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "Apply tuning change?", deviceName: device.name,
                                  symbol: "gauge.with.dots.needle.67percent",
                                  identifier: "tuningSession.confirmation.title")
                summaryCard
                requestCard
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
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Board-wide settings", systemImage: "cpu")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(device.address)
                .fleetFont(.caption, design: .monospaced)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityIdentifier("tuningSession.confirmation.address")
            Text(review.summary)
                .fleetFont(.subheadline, weight: .medium)
                .accessibilityIdentifier("tuningSession.confirmation.summary")
            if review.isBeyondReference {
                Label("Above the firmware reference", systemImage: "exclamationmark.triangle")
                    .fleetFont(.caption, weight: .medium)
                    .foregroundStyle(FleetTheme.warning)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 14)
    }

    private var requestCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("PATCH /api/system")
                .fleetFont(.caption, weight: .semibold, design: .monospaced)
                .foregroundStyle(FleetTheme.accent)
                .accessibilityAddTraits(.isHeader)
            Text(review.json)
                .fleetFont(.caption, design: .monospaced)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("tuningSession.confirmation.json")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 14)
    }

    private var actions: some View {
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
    }
}
