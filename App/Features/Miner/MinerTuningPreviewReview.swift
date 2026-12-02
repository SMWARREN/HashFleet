import SwiftUI
import HashFleetCore

struct MinerTuningPreviewReview: View {
    let request: MinerTuningPreviewDraft.Review
    let target: String
    let canConfirm: Bool
    let isLive: Bool
    var isApplying = false
    let attemptMessage: String?
    let confirm: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var acknowledged = false

    private var usesColumns: Bool { FleetLayout.isMac && !textSize.isAccessibilitySize }

    var body: some View {
        NavigationStack {
            reviewPage
                .navigationTitle("Review tuning changes")
                .navigationBarTitleDisplayMode(.inline)
                #if os(iOS)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { cancelButton }
                }
                #endif
        }
        .fleetMinerDialog(width: 700, height: request.changes.count == 1 ? 500 : 640)
        .interactiveDismissDisabled(isApplying)
    }

    private var reviewPage: some View {
        ViewThatFits(in: .vertical) {
            pageContent.fixedSize(horizontal: false, vertical: true)
            ScrollView { pageContent }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        .background(FleetTheme.canvas)
        .foregroundStyle(FleetTheme.ink)
        .tint(FleetTheme.accent)
        .fleetPerformanceScreen("Review tuning changes")
    }

    private var pageContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            targetCard
            if let attemptMessage {
                Label(attemptMessage, systemImage: "exclamationmark.triangle.fill")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("tuning.preview.result")
            }
            FleetMinerDetailGrid(maximumColumns: usesColumns ? 2 : 1, minimumColumnWidth: 250, spacing: 14) {
                MinerControlsCard(fillsHeight: usesColumns) {
                    ForEach(request.changes) { change in
                        if change.id != request.changes.first?.id { Divider() }
                        MinerTuningChangeRow(change: change)
                    }
                }
                if let json = try? request.payload.prettyPrinted() {
                    MinerControlsCard(fillsHeight: usesColumns) {
                        Label("JSON preview", systemImage: "curlybraces")
                            .fleetFont(.headline, weight: .semibold)
                            .accessibilityAddTraits(.isHeader)
                        Text(json)
                            .fleetFont(.subheadline, design: .monospaced)
                            .textSelection(.enabled)
                            .accessibilityIdentifier("tuning.preview.json")
                    }
                }
            }
            riskCard
        }
        .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
    }

    private var targetCard: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                #if os(macOS)
                Text("Review tuning changes")
                    .fleetFont(.title2, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                #endif
                Text("Target miner")
                    .fleetFont(.footnote, weight: .semibold)
                    .foregroundStyle(FleetTheme.secondary)
                Text(target)
                    .fleetFont(FleetLayout.isMac ? .headline : .title3, weight: .bold)
                    .accessibilityIdentifier("tuning.preview.target")
                Text(isLive ? "Applies board-wide. Settings are checked after sending."
                     : "Applies to this demo only.")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)

            if !textSize.isAccessibilitySize {
                Image(systemName: "gauge.with.dots.needle.67percent")
                    .fleetFont(.title2, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 50, height: 50)
                    .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
            }
        }
        .padding(14)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private var riskCard: some View {
        MinerControlsCard {
            Label("Changes can increase heat, draw more power, and damage hardware.",
                  systemImage: "exclamationmark.triangle")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.warning)
                .fixedSize(horizontal: false, vertical: true)
            Toggle("I understand the hardware risks", isOn: $acknowledged)
                .toggleStyle(.switch)
                .fleetFont(.subheadline, weight: .semibold)
                .disabled(isApplying)
                .accessibilityIdentifier("tuning.preview.acknowledge")
        }
    }

    private var actions: some View {
        HStack {
            #if os(macOS)
            cancelButton
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
                .keyboardShortcut(.cancelAction)
            Spacer(minLength: 12)
            #endif
            Button(action: confirm) {
                FleetPendingButtonLabel(title: isLive ? "Confirm & Apply" : "Confirm Demo Change",
                                        pendingTitle: "Applying…", isPending: isApplying)
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: FleetLayout.isMac ? .compact : .comfortable,
                                                fullWidth: !FleetLayout.isMac))
            .disabled(!acknowledged || !canConfirm || isApplying)
            .accessibilityIdentifier("tuning.preview.confirm")
        }
        .fleetReadableWidth()
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(FleetTheme.canvas)
        .overlay(alignment: .top) { Divider() }
    }

    private var cancelButton: some View {
        Button("Cancel", role: .cancel) { dismiss() }
            .disabled(isApplying)
            .accessibilityIdentifier("tuning.preview.cancel")
    }
}

struct MinerTuningChangeRow: View {
    let change: MinerTuningPreviewDraft.Change
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        VStack(alignment: .leading, spacing: 7) {
            Text(change.field.title)
                .fleetFont(.headline)
            layout {
                value(change.old, label: "Current", tint: FleetTheme.secondary)
                if !textSize.isAccessibilitySize {
                    Image(systemName: "arrow.forward")
                        .fleetFont(.footnote, weight: .semibold)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityHidden(true)
                }
                value(change.new, label: "Requested", tint: FleetTheme.accent)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("tuning.preview.change.\(change.field.rawValue)")
    }

    private func value(_ value: Double, label: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
            Text(change.field.formatted(value))
                .fleetFont(.headline, weight: .semibold)
                .monospacedDigit()
                .foregroundStyle(tint)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }
}
