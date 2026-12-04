import SwiftUI

struct FleetMacColumnPicker: View {
    enum Scope {
        case dashboard, detail

        var title: String { self == .dashboard ? "Miner card columns" : "Miner detail columns" }
        var buttonID: String { self == .dashboard ? "dashboard.macColumns" : "detail.macColumns" }
        var sheetID: String { self == .dashboard ? "minerColumns" : "detailColumns" }
        var help: String {
            self == .dashboard ? "Choose how many columns the dashboard can use"
                : "Choose how many columns secondary miner cards can use"
        }
    }

    let scope: Scope
    let fittingColumns: Int
    let columns: Int
    @Binding var preferred: Int
    @State private var showingOptions = false

    private var columnCountLabel: String { columns == 1 ? "1 column" : "\(columns) columns" }

    var body: some View {
        Button {
            showingOptions = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "rectangle.grid.2x2")
                if scope == .detail { Text(columnCountLabel) }
            }
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(FleetTheme.ink)
                .fleetPillPadding()
                .background(FleetTheme.raised, in: Capsule())
                .frame(minWidth: 48, minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showingOptions) {
            FleetMacColumnPickerSheet(scope: scope, fittingColumns: fittingColumns, columns: columns,
                                      preferred: $preferred)
        }
        .fleetDismissPresentationsOnNavigation { showingOptions = false }
        .accessibilityLabel(scope.title)
        .accessibilityValue(columnCountLabel)
        .accessibilityIdentifier(scope.buttonID)
        .help(scope.help)
    }
}

private struct FleetMacColumnPickerSheet: View {
    let scope: FleetMacColumnPicker.Scope
    let fittingColumns: Int
    let columns: Int
    @Binding var preferred: Int
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize

    private enum Choice: Int, CaseIterable, Identifiable {
        case automatic, one, two, three
        var id: Int { rawValue }

        var title: String {
            switch self {
            case .automatic: "Automatic"
            case .one: "One column"
            case .two: "Two columns"
            case .three: "Three columns"
            }
        }

        var detail: String {
            switch self {
            case .automatic: "Fit the window width."
            case .one: "Full-width cards."
            case .two: "Use up to two."
            case .three: "Use up to three."
            }
        }
    }

    private var layoutLabel: String {
        let count = textSize.isAccessibilitySize ? 1 : columns
        let unit = count == 1 ? "column" : "columns"
        return scope == .dashboard ? "Current layout · \(count) \(unit)" : "Secondary cards · Up to \(count) \(unit)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: scope.title, deviceName: layoutLabel,
                                  symbol: "rectangle.grid.2x2", identifier: "\(scope.sheetID).title")

                FleetMinerDetailGrid(maximumColumns: textSize.isAccessibilitySize ? 1 : 2,
                                     minimumColumnWidth: 220, spacing: 10, balancesFourItems: false) {
                    ForEach(Choice.allCases, content: choiceButton)
                }

                if scope == .detail || textSize.isAccessibilitySize || fittingColumns < 3 {
                    VStack(alignment: .leading, spacing: 4) {
                        if scope == .detail {
                            Text("Hashrate and its trend stay full-width.")
                                .accessibilityIdentifier("\(scope.sheetID).primaryReadings")
                        }
                        if textSize.isAccessibilitySize || fittingColumns < 3 {
                            Text(textSize.isAccessibilitySize ? "Larger text uses one column." : "Widen the window for more columns.")
                                .accessibilityIdentifier("\(scope.sheetID).availability")
                        }
                    }
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                }

                Button("Done") { dismiss() }
                    .buttonStyle(FleetPrimaryButtonStyle(size: .compact))
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("\(scope.sheetID).done")
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 560, height: 382)
        .accessibilityIdentifier("\(scope.sheetID).sheet")
    }

    private func choiceButton(_ choice: Choice) -> some View {
        let selected = choice.rawValue == preferred
        let available = choice.rawValue <= fittingColumns
        let color = selected && available ? FleetTheme.accent : FleetTheme.secondary
        return Button {
            preferred = choice.rawValue
        } label: {
            HStack(spacing: 10) {
                columnPreview(choice, tint: color)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(choice.title)
                        .fleetFont(.subheadline, weight: .semibold)
                        .foregroundStyle(available ? FleetTheme.ink : FleetTheme.secondary)
                    Text(choice.detail)
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .fleetFont(.subheadline, weight: .medium)
                    .foregroundStyle(color)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .fleetCard(padding: 12, fill: selected ? FleetTheme.accent.opacity(0.09) : FleetTheme.surface,
                       border: selected ? FleetTheme.accent.opacity(available ? 0.75 : 0.32) : FleetTheme.separator,
                       cornerRadius: 14)
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .disabled(!available)
        .accessibilityLabel(choice.title)
        .accessibilityHint(choice.detail)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("\(scope.sheetID).choice.\(choice.rawValue)")
    }

    private func columnPreview(_ choice: Choice, tint: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9).fill(tint.opacity(0.10))
            if choice == .automatic {
                Image(systemName: "arrow.left.and.right")
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(tint)
            } else {
                HStack(spacing: 3) {
                    ForEach(0..<choice.rawValue, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 2)
                            .strokeBorder(tint, lineWidth: 1)
                    }
                }
                .padding(7)
            }
        }
        .frame(width: 42, height: 34)
    }
}
