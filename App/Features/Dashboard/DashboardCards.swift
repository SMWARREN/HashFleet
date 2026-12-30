import SwiftUI
import HashFleetCore

struct FleetBestShareCelebrationBanner: View {
    let event: MinerBestShareEvent
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "trophy.fill")
                .fleetFont(.title3)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 40, height: 40)
                .background(FleetTheme.accent.opacity(0.14), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("NEW PERSONAL BEST")
                    .font(FleetTheme.mono(10))
                    .foregroundStyle(FleetTheme.accent)
                Text("\(event.minerName) · \(event.kind.title) share")
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                Text(event.displayValue + " difficulty")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button("Dismiss", systemImage: "xmark") {
                dismiss()
            }
            .labelStyle(.iconOnly)
            .fleetFont(.caption, weight: .bold)
            .foregroundStyle(FleetTheme.secondary)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityLabel("Dismiss best share celebration")
        }
        .padding(FleetSurfaceSpacing.cardInset)
        .background(FleetTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(FleetTheme.accent.opacity(0.35), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.14), radius: 18, y: 8)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("dashboard.bestShareCelebration")
        .accessibilityLabel(
            "New personal best from \(event.minerName), \(event.kind.title) share, \(event.displayValue) difficulty"
        )
        .accessibilityAction(named: "Dismiss", dismiss)
    }
}

struct FleetBlockFoundCelebrationBanner: View {
    let event: MinerBlockFoundEvent
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "cube.fill")
                .fleetFont(.title3)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 40, height: 40)
                .background(FleetTheme.accent.opacity(0.14), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("BLOCK FOUND")
                    .font(FleetTheme.mono(10))
                    .foregroundStyle(FleetTheme.accent)
                Text(event.minerName)
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                Text(
                    [event.coinLabel, event.height.map { "height \(FleetFormat.blockHeight($0))" }]
                        .compactMap { $0 }
                        .joined(separator: " · ")
                )
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button("Dismiss", systemImage: "xmark") { dismiss() }
                .labelStyle(.iconOnly)
                .fleetFont(.caption, weight: .bold)
                .foregroundStyle(FleetTheme.secondary)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
                .accessibilityLabel("Dismiss block found notification")
        }
        .padding(FleetSurfaceSpacing.cardInset)
        .background(FleetTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(FleetTheme.accent.opacity(0.45), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.14), radius: 18, y: 8)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("dashboard.blockFoundCelebration")
        .accessibilityLabel(
            "Block found by \(event.minerName)" +
            "\(event.coinLabel.map { ", \($0)" } ?? "")" +
            "\(event.height.map { ", height \(FleetFormat.blockHeight($0))" } ?? "")"
        )
        .accessibilityAction(named: "Dismiss", dismiss)
    }
}

struct DashboardMinerSettingsRoute: Hashable, Identifiable {
    let device: MinerDevice
    let category: MinerSettingsCategory
    var id: String { "\(device.id.uuidString).\(category.rawValue)" }
}
