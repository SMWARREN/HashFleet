#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

#if !HASHFLEET_DESKTOP_ADAPTER
struct MinerFirmwareChangeReview: View {
    let device: MinerDevice
    let change: MinerFirmwareExtrasPage.Pending
    let reported: Int?
    let onApply: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize

    private var pairedLayout: AnyLayout {
        textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            pageContent.fixedSize(horizontal: false, vertical: true)
            ScrollView { pageContent }
                .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(FleetTheme.ink)
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 530, height: 385, startsCompactOnPhone: true, compactPhoneHeight: 460)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("extras.review")
    }

    private var pageContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            MinerToolMasthead(title: change.title, deviceName: device.name,
                              symbol: change.risky ? "exclamationmark.shield" : "cpu",
                              identifier: "extras.review.title")
            details
            actions
        }
        .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(device.address, systemImage: "cpu")
                .fleetFont(.caption, design: .monospaced)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityIdentifier("extras.review.address")
            if let control = change.control {
                pairedLayout {
                    valueTile("Reported", value: valueLabel(reported, kind: control.kind), proposed: false)
                    valueTile("Proposed", value: valueLabel(change.value, kind: control.kind), proposed: true)
                }
            } else if let action = change.action {
                Text("\(action.method) \(action.path)")
                    .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("extras.review.request")
            }
            Text(change.detail)
                .fleetFont(.subheadline)
                .foregroundStyle(change.risky ? FleetTheme.warning : FleetTheme.secondary)
                .accessibilityIdentifier("extras.review.detail")
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 14)
    }

    private func valueTile(_ title: String, value: String, proposed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).fleetFont(.caption, weight: .medium).foregroundStyle(FleetTheme.secondary)
            Text(value)
                .fleetFont(.headline)
                .foregroundStyle(proposed ? FleetTheme.accent : FleetTheme.ink)
                .accessibilityIdentifier(proposed ? "extras.review.proposed" : "extras.review.reported")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(proposed ? FleetTheme.accent.opacity(0.09) : FleetTheme.raised, in: RoundedRectangle(cornerRadius: 10))
    }

    private func valueLabel(_ value: Int?, kind: MinerFirmwareExtra.Kind) -> String {
        guard let value else { return "Not reported" }
        switch kind {
        case .toggle: return value == 1 ? "On" : "Off"
        case .number(_, let unit): return "\(value) \(unit)"
        case .choice(let options): return options.first { $0.value == value }?.label ?? String(value)
        case .textChoice(let options): return options.indices.contains(value) ? options[value].label : "Not reported"
        }
    }

    private var actions: some View {
        pairedLayout {
            Button("Cancel", role: .cancel) { dismiss() }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("extras.review.cancel")
            Button("Apply change", role: change.risky ? .destructive : nil) {
                onApply()
                dismiss()
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .accessibilityIdentifier("extras.review.apply")
        }
    }
}
#endif
