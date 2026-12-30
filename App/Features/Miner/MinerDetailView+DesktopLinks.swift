#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
import Foundation
import HashFleetCore

struct DesktopMinerActivity: View {
    let history: [HashratePoint]

    /// The most recent 24 clock hours, based only on retained readings. An empty
    /// hour isn't evidence that the miner was off or running at zero.
    static func buckets(_ points: [HashratePoint], now: Date, calendar: Calendar = .current) -> [Int] {
        var result = Array(repeating: -1, count: 24)
        guard let hour = calendar.dateInterval(of: .hour, for: now) else { return result }
        let start = hour.start.addingTimeInterval(-23 * 3600)
        for point in points where point.date >= start && point.date <= now && point.value.isFinite && point.value >= 0 {
            let index = Int(point.date.timeIntervalSince(start) / 3600)
            guard result.indices.contains(index) else { continue }
            result[index] = max(result[index], point.value > 0 ? 1 : 0)
        }
        return result
    }

    var body: some View {
        let hours = Self.buckets(history, now: Date())
        let hashing = hours.filter { $0 > 0 }.count
        let zero = hours.filter { $0 == 0 }.count
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mining activity").fleetFont(.headline, weight: .semibold)
                    Text("Last 24 hours").fleetFont(.caption).foregroundColor(FleetTheme.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(hashing) / 24").fleetFont(.headline, weight: .semibold, design: .monospaced)
                    Text("Hours hashing").fleetFont(.caption).foregroundColor(FleetTheme.secondary)
                }
            }
            HStack(spacing: 3) {
                ForEach(Array(hours.indices), id: \.self) { index in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(hours[index] > 0 ? FleetTheme.positive : hours[index] == 0 ? FleetTheme.accent : FleetTheme.ink.opacity(0.10))
                        .frame(maxWidth: .infinity, minHeight: 17, maxHeight: 17)
                }
            }
            Text("Hashing · \(hashing)    Zero hashrate · \(zero)    No readings · \(24 - zero - hashing)")
                .fleetFont(.caption).foregroundColor(FleetTheme.secondary)
        }
        .fleetCard(padding: 16, cornerRadius: 20)
        .fleetOverviewID("detail.uptimeHeatmap")
    }
}

/// A single native button and focus stop for the entire navigation surface.
struct DesktopMinerLink: View {
    let title: String
    let subtitle: String
    let id: String
    let icon: FleetOverviewGlyph.Kind
    var expanded: Bool?
    let action: @MainActor @Sendable () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                FleetOverviewGlyph(kind: icon, tint: FleetTheme.accent, size: 20)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).fleetFont(.headline, weight: .semibold).foregroundColor(FleetTheme.ink)
                    Text(subtitle).fleetFont(.caption).foregroundColor(FleetTheme.secondary)
                }
                Spacer(minLength: 8)
                if let expanded {
                    FleetOverviewGlyph(kind: expanded ? .up : .down, tint: FleetTheme.secondary)
                } else {
                    DetailChevron().stroke(FleetTheme.secondary, style: .init(width: 1.6, cap: .round, join: .round))
                        .frame(width: 12, height: 12).desktopDecorativeArtwork()
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .fleetCard(padding: 14, cornerRadius: 20)
        }
        .desktopSidebarControl(title, id: id, help: subtitle,
                               status: expanded.map { $0 ? "Expanded" : "Collapsed" } ?? "")
        .buttonStyle(.plain)
    }

    private struct DetailChevron: Shape {
        func path(in rect: Path.Rect) -> Path {
            Path().move(to: .init(rect.x + 3, rect.y + 1))
                .addLine(to: .init(rect.x + 8, rect.y + 6))
                .addLine(to: .init(rect.x + 3, rect.y + 11))
        }
    }
}

struct DesktopMinerPill: View {
    let title: String
    let id: String
    var primary = false
    var glyph: FleetOverviewGlyph.Kind?
    let action: @MainActor @Sendable () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let glyph { FleetOverviewGlyph(kind: glyph, size: 14) }
                Text(title).fleetFont(.caption, weight: .semibold)
                    .foregroundColor(primary ? FleetTheme.canvas : FleetTheme.ink)
            }
            .padding(.horizontal, 12).frame(minHeight: 30)
            .background { Capsule().fill(primary ? FleetTheme.accent : FleetTheme.ink.opacity(0.09)) }
            .frame(minWidth: 44, minHeight: 44)
        }
        .desktopSidebarControl(title, id: id).buttonStyle(.plain)
    }
}

#if DEBUG
struct VirtualSettingsPanel: View {
    let lab: VirtualMinerSettings
    let store: FleetStore
    let device: MinerDevice
    @State var draft: VirtualMinerSettings.Value?
    @State var prior = VirtualMinerSettings.Value()
    @State var message = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Virtual miner settings").fleetFont(.headline, weight: .semibold)
            Text("Simulator only. No hardware changes or pool connections.").fleetFont(.caption)
            Text("Saved: " + lab.current.summary).desktopSidebarText(id: "virtual.saved")
            if let value = draft {
                Text("Proposed: " + value.summary).desktopSidebarText(id: "virtual.proposed")
                HStack {
                    DesktopMinerPill(title: "−1 °C", id: "virtual.lower") { draft?.target = max(35, value.target - 1) }
                    DesktopMinerPill(title: "+1 °C", id: "virtual.raise") { draft?.target = min(66, value.target + 1) }
                    DesktopMinerPill(title: "Switch pool", id: "virtual.pool") { draft?.backup.toggle() }
                }
                HStack {
                    DesktopMinerPill(title: "Cancel", id: "virtual.cancel") { draft = nil }
                    DesktopMinerPill(title: "Apply to simulator", id: "virtual.apply", primary: true) {
                        if !store.isDemo, store.devices.contains(device), store.virtualSettings === lab,
                           lab.apply(value, replacing: prior, for: device) {
                            message = "Saved to the simulator."
                            Task { await store.refresh() }
                        } else { message = "Settings changed. Reopen the editor." }
                        draft = nil
                    }
                }
            } else {
                DesktopMinerPill(title: "Edit virtual settings", id: "virtual.edit", glyph: .controls) {
                    prior = lab.current
                    draft = lab.current
                    message = ""
                }
                if !message.isEmpty { Text(message).fleetFont(.caption) }
            }
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background { RoundedRectangle(cornerRadius: 16).fill(FleetTheme.surface) }
    }
}
#endif
#endif
