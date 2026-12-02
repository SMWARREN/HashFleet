import SwiftUI
import HashFleetCore

struct FleetHistoryOptionsSheet: View {
    let showsComparison: Bool
    @Binding var window: HistoryWindow
    @Binding var displayMode: FleetHistoryDisplay
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                if showsComparison { chartView }
                savedRanges
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .foregroundStyle(FleetTheme.ink)
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 520, height: showsComparison ? 452 : 362, startsCompactOnPhone: true)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityIdentifier("historyOptions.sheet")
    }

    private var header: some View {
        let shape = RoundedRectangle(cornerRadius: 18)
        return HStack(spacing: 10) {
            Text("History options")
                .fleetFont(.title2, weight: .bold)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("historyOptions.title")
            Spacer(minLength: 0)
            Button("Close history options", systemImage: "xmark", action: { dismiss() })
                .labelStyle(.iconOnly)
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(FleetTheme.secondary)
                .frame(width: 44, height: 44)
                .background(FleetTheme.raised.opacity(0.85), in: Circle())
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("historyOptions.close")
        }
        .padding(14)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private var chartView: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        return VStack(alignment: .leading, spacing: 8) {
            Text("Chart view")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            layout {
                ForEach(FleetHistoryDisplay.allCases, id: \.self) { mode in
                    let selected = mode == displayMode
                    Button {
                        displayMode = mode
                        dismiss()
                    } label: {
                        Text(mode.title)
                            .fleetFont(.subheadline, weight: .semibold)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .foregroundStyle(selected ? FleetTheme.buttonInk : FleetTheme.ink)
                            .padding(.horizontal, 8)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(selected ? FleetTheme.accent : FleetTheme.raised,
                                        in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("historyOptions.chartView.\(mode.rawValue)")
                }
            }
        }
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 14)
    }

    private var savedRanges: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Saved history")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 4)
            ForEach(HistoryWindow.savedRanges) { range in
                let selected = range == window
                Button {
                    window = range
                    dismiss()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "calendar")
                            .foregroundStyle(FleetTheme.accent)
                            .accessibilityHidden(true)
                        Text(range.rangeTitle)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(FleetTheme.accent)
                                .accessibilityHidden(true)
                        }
                    }
                    .fleetFont(.subheadline, weight: selected ? .semibold : .medium)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 44)
                    .background(selected ? FleetTheme.accent.opacity(0.12) : FleetTheme.canvas,
                                in: RoundedRectangle(cornerRadius: 9))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("dashboard.historyRange.\(range.identifier)")
            }
        }
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 14)
    }
}
