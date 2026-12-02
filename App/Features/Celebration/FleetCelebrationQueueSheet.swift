import SwiftUI

/// Reviews the queue's visible page without changing the current presentation.
struct FleetCelebrationQueueSheet: View {
    let celebrations: [FleetCelebration]
    let totalCount: Int
    let onClearAll: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    private var overflowCount: Int { max(0, totalCount - celebrations.count) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    introduction
                    if let current = celebrations.first {
                        VStack(alignment: .leading, spacing: 8) {
                            FleetSectionLabel(title: "Now showing")
                            CelebrationQueueRow(item: current, isCurrent: true)
                        }
                    }
                    if celebrations.count > 1 {
                        VStack(alignment: .leading, spacing: 8) {
                            FleetSectionLabel(title: "Up next")
                            FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 2,
                                                 minimumColumnWidth: 254, spacing: 9) {
                                ForEach(celebrations.dropFirst()) { item in
                                    CelebrationQueueRow(item: item, isCurrent: false)
                                }
                            }
                        }
                    }
                    if overflowCount > 0 {
                        MonitoringNoteRow(symbol: "tray.2", message: "+\(overflowCount) more queued")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fleetCard(padding: 14, cornerRadius: 16)
                    }
                }
                .fleetPageContainer(compactMaxWidth: FleetLayout.listContentWidth)
            }
            .accessibilityIdentifier("celebration.queueSheet")
            .background(FleetTheme.canvas)
            .foregroundStyle(FleetTheme.ink)
            .tint(FleetTheme.accent)
            .navigationTitle("Celebrations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .fleetToolbarButton()
                        .accessibilityIdentifier("celebration.queueSheet.done")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Clear all", role: .destructive) {
                        dismiss()
                        onClearAll()
                    }
                    .tint(.red)
                    .disabled(totalCount == 0)
                    .accessibilityHint("Marks all queued celebrations as reviewed.")
                    .accessibilityIdentifier("celebration.queueSheet.clearAll")
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 588, idealWidth: 660, minHeight: 350, idealHeight: 455)
        #endif
    }

    private var introduction: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            VStack(alignment: .leading, spacing: 6) {
                Text(totalCount == 0 ? "All caught up" : "Milestones to review")
                    .fleetFont(.title2, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                if totalCount > 0 {
                    Text(totalCount == 1 ? "1 celebration in the queue" : "\(totalCount) celebrations in the queue")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityIdentifier("celebration.queueSheet.count")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "trophy.fill")
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 60, height: 57)
                .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
                .accessibilityHidden(true)
        }
        .padding(16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.32)).allowsHitTesting(false) }
    }
}

private struct CelebrationQueueRow: View {
    let item: FleetCelebration
    let isCurrent: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    private var appearance: (title: String, symbol: String, tint: Color) {
        switch item.kind {
        case .blockFound: ("Block found", "cube.fill", FleetTheme.positive)
        case .bestShareAllTime: ("All-time best", "star.fill", FleetTheme.accent)
        case .bestShareSession: ("Session best", "bolt.fill", FleetTheme.chartThird)
        }
    }

    var body: some View {
        let style = appearance
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 9))
            : AnyLayout(HStackLayout(spacing: 10))
        layout {
            HStack(spacing: 9) {
                Image(systemName: style.symbol)
                    .fleetFont(.headline)
                    .foregroundStyle(style.tint)
                    .frame(width: 38, height: 38)
                    .background(style.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.minerName)
                        .fleetFont(.subheadline, weight: .semibold)
                    Text(style.title)
                        .fleetFont(.caption, weight: .medium)
                        .foregroundStyle(style.tint)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 3) {
                Text(item.value)
                    .fleetFont(.headline, weight: .bold, design: .rounded)
                    .monospacedDigit()
                if !item.valueCaption.isEmpty {
                    Text(item.isBlock ? "Block height" : "Difficulty")
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .fleetCard(padding: 12, border: isCurrent ? FleetTheme.accent.opacity(0.38) : FleetTheme.ink.opacity(0.06),
                   cornerRadius: 16)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("celebration.queueSheet.record.\(item.kind.rawValue).\(item.id.uuidString)")
    }
}

struct FleetCelebrationTopMenu: View {
    let totalCount: Int
    let pendingCount: Int
    let appeared: Bool
    let animation: Animation?
    let onViewAll: () -> Void
    let onDismissAll: () -> Void

    var body: some View {
        Menu {
            Button(action: onViewAll) {
                Label(
                    totalCount > 1 ? "View all (\(totalCount))" : "View details",
                    systemImage: "tablecells"
                )
            }
            .accessibilityIdentifier("celebration.viewAll")
            Button(role: .destructive, action: onDismissAll) {
                Label(
                    pendingCount > 0 ? "Clear all (\(pendingCount + 1))" : "Clear all",
                    systemImage: "trash"
                )
            }
            .accessibilityIdentifier("celebration.dismissAll")
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(FleetTheme.ink)
                .frame(width: 44, height: 44)
                .background(FleetTheme.surface, in: Circle())
                .overlay { Circle().strokeBorder(FleetTheme.accent.opacity(0.20)).allowsHitTesting(false) }
                .contentShape(Circle())
        }
        #if os(macOS)
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        #else
        .buttonStyle(.plain)
        #endif
        .accessibilityLabel("More options")
        .accessibilityIdentifier("celebration.moreMenu")
        .padding(.top, 12)
        .padding(.trailing, 16)
        .opacity(appeared ? 1 : 0)
        .animation(animation, value: appeared)
    }
}
