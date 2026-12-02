import SwiftUI
import HashFleetCore

struct MinerCoolingReviewPage<Action: View, Status: View>: View {
    let request: MinerCoolingPreview.Review
    let target: String
    let isDemo: Bool
    @ViewBuilder let action: Action
    @ViewBuilder let status: Status
    @Environment(\.dynamicTypeSize) private var typeSize

    private var usesColumns: Bool { FleetLayout.isMac && !typeSize.isAccessibilitySize }

    var body: some View {
        ViewThatFits(in: .vertical) {
            pageContent.fixedSize(horizontal: false, vertical: true)
            ScrollView { pageContent }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            action
                .fleetReadableWidth()
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(FleetTheme.canvas)
                .overlay(alignment: .top) { Divider() }
        }
        .foregroundStyle(FleetTheme.ink)
        .fleetPerformanceScreen("Review cooling changes")
    }

    private var pageContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            status
            #if os(macOS)
            FleetMinerDetailGrid(maximumColumns: usesColumns ? 2 : 1, minimumColumnWidth: 260, spacing: 16) {
                changeSummary
                coolingReviewJSON(request.json, fillsHeight: usesColumns)
            }
            #else
            changeSummary
            coolingReviewJSON(request.json)
            #endif
            Label(warning, systemImage: "exclamationmark.triangle")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.warning)
                .fixedSize(horizontal: false, vertical: true)
        }
        .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
    }

    private var header: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                #if os(macOS)
                Text("Review cooling changes")
                    .fleetFont(.title2, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                #endif
                Text("Target miner")
                    .fleetFont(.footnote, weight: .semibold)
                    .foregroundStyle(FleetTheme.secondary)
                Text(target)
                    .fleetFont(FleetLayout.isMac ? .headline : .title2, weight: .bold)
                    .accessibilityAddTraits(FleetLayout.isMac ? [] : .isHeader)
                    .accessibilityIdentifier("cooling.review.target")
                if isDemo {
                    Text("Applies to this demo only.")
                        .fleetFont(.footnote)
                        .foregroundStyle(FleetTheme.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)

            if !typeSize.isAccessibilitySize {
                Image(systemName: "fan.fill")
                    .fleetFont(.title2, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 54, height: 54)
                    .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
            }
        }
        .padding(16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private var changeSummary: some View {
        MinerControlsCard(fillsHeight: usesColumns) {
            ForEach(request.summary) { change in
                if change.id != request.summary.first?.id { Divider().padding(.vertical, 3) }
                VStack(alignment: .leading, spacing: 9) {
                    Text(change.title)
                        .fleetFont(.headline)
                    let layout = typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 9))
                        : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
                    layout {
                        value(change.current, label: "Current", tint: FleetTheme.secondary)
                        if !typeSize.isAccessibilitySize {
                            Image(systemName: "arrow.forward")
                                .fleetFont(.footnote, weight: .semibold)
                                .foregroundStyle(FleetTheme.secondary)
                                .accessibilityHidden(true)
                        }
                        value(change.requested, label: "Requested", tint: FleetTheme.accent)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("cooling.review.change.\(change.id)")
            }
        }
    }

    private func value(_ value: String, label: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .fleetFont(.footnote, weight: .medium)
                .foregroundStyle(FleetTheme.secondary)
            Text(value)
                .fleetFont(.title3, weight: .semibold)
                .monospacedDigit()
                .foregroundStyle(tint)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 11))
    }

    private var warning: String {
        if MinerCoolingPreviewDraft.automaticMode(request.changes["autofanspeed"]) == false {
            return "Manual mode holds the selected fan speed. Low fan speeds can overheat the miner."
        }
        return "High temperature targets or low fan speeds can overheat the miner."
    }
}
