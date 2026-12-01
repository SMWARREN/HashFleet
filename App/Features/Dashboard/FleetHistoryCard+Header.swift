import SwiftUI

extension FleetHistoryCard {
    @ViewBuilder
    func periodHeader(for window: HistoryWindow, histories: [MinerHistorySeries]) -> some View {
        if let summary = periodSummary(for: histories) {
            let sampleCount = histories.reduce(0) { $0 + $1.points.count }
            summaryHeader(window: window, summary: summary, sampleCount: sampleCount)
                .frame(minHeight: 38, alignment: .leading)
        }
    }

    func selectedReading(_ selection: FleetChartSelection, window: HistoryWindow) -> some View {
        let isSubtotal = selection.seriesValues.contains(where: \.isMissing)
        return HStack(spacing: 10) {
            if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: "scope")
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(chartAccent)
                    .frame(width: 34, height: 34)
                    .background(chartAccent.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityHidden(true)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    selectedTimestamp(selection, window: window).fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    selectedRate(selection, isSubtotal: isSubtotal).fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: 5) {
                    selectedTimestamp(selection, window: window)
                    selectedRate(selection, isSubtotal: isSubtotal)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            clearSelectionButton
        }
        .padding(.leading, 10)
        .padding(.trailing, 4)
        .padding(.vertical, 7)
        .background {
            RoundedRectangle(cornerRadius: 12).fill(FleetTheme.raised)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 12).strokeBorder(chartAccent.opacity(0.35))
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard.historySelection")
    }

    private func selectedTimestamp(_ selection: FleetChartSelection, window: HistoryWindow) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Selected reading")
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(chartAccent)
            Text(selection.formattedTimestamp(for: window.selectedTimestampFormat))
                .fleetFont(.caption)
                .monospacedDigit()
                .foregroundStyle(chartSecondary)
                .accessibilityIdentifier("dashboard.historySelection.timestamp")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func selectedRate(_ selection: FleetChartSelection, isSubtotal: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(selection.formattedTotalRate)
                .fleetFont(.title3, weight: .semibold, design: .monospaced)
                .foregroundStyle(chartInk)
                .accessibilityIdentifier("dashboard.historySelection.rate")
            if isSubtotal {
                Text("Subtotal · missing readings")
                    .fleetFont(.caption)
                    .foregroundStyle(chartSecondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func summaryHeader(window: HistoryWindow, summary: String, sampleCount: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(window == .daily ? recentRange.summaryLabel : window.summaryLabel) per-miner reading")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    headerRateText(summary)
                    Text("\(sampleCount) samples")
                        .fleetFont(.caption2)
                        .foregroundStyle(FleetTheme.secondary)
                }
                VStack(alignment: .leading, spacing: 4) {
                    headerRateText(summary)
                    Text("\(sampleCount) samples")
                        .fleetFont(.caption2)
                        .foregroundStyle(FleetTheme.secondary)
                }
            }
        }
    }

    private func headerRateText(_ summary: String) -> some View {
        Text(summary)
            .fleetFont(.title3, weight: .semibold, design: .monospaced)
            .foregroundStyle(FleetTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var clearSelectionButton: some View {
        Button {
            if reduceMotion {
                rawSelectedDate = nil
            } else {
                withAnimation(.easeInOut(duration: 0.15)) {
                    rawSelectedDate = nil
                }
            }
        } label: {
            Image(systemName: "xmark")
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(chartInk)
                .padding(8)
                .background(FleetTheme.surface, in: Circle())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Clear selection")
        .accessibilityLabel("Clear selection")
        .accessibilityIdentifier("dashboard.historySelection.clear")
    }
}
