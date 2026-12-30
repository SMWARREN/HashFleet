//
//  FleetHashrateShareCard.swift
//  HashFleet
//
//  Share calculation adapted from ShipSwift (MIT) - SWDonutChart.swift.
//  Shown as a segmented bar with a per-miner legend in Full View.
//

import Foundation
#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

/// Pure model and calculation for miner hashrate distribution across the fleet.
enum FleetHashrateShare {
    struct Slice: Identifiable, Equatable, Sendable {
        let id: UUID
        let name: String
        let hashrate: Double
        let fraction: Double
        let colorIndex: Int

        var deviceId: UUID { id }

        init(
            id: UUID,
            name: String,
            hashrate: Double,
            fraction: Double,
            colorIndex: Int
        ) {
            self.id = id
            self.name = name
            self.hashrate = hashrate
            self.fraction = fraction
            self.colorIndex = colorIndex
        }

        var percentage: Double {
            fraction * 100
        }

        var percentageString: String {
            let value = fraction * 100
            return "\(value.formatted(.number.precision(.fractionLength(0...1))))%"
        }

        var formattedHashrate: String {
            FleetFormat.hashrateWithUnit(hashrate)
        }
    }

    /// Computes sorted slices representing each online SHA-256 miner's share of the fleet.
    /// Excludes XMRig/CPU miners, offline devices, and zero/negative hashrate readings.
    /// Returns slices sorted descending by hashrate, guaranteed to sum to 1.0.
    static func slices(
        devices: [MinerDevice],
        snapshots: [UUID: MinerSnapshot]
    ) -> [Slice] {
        // Exclude XMRig/CPU miners (only .espMiner is SHA-256)
        let sha256Devices = devices.filter { $0.kind == .espMiner }

        struct Candidate {
            let device: MinerDevice
            let rate: Double
        }

        var candidates: [Candidate] = []
        for device in sha256Devices {
            guard let snapshot = snapshots[device.id],
                  snapshot.error == nil,
                  !snapshot.isReconnecting,
                  let info = snapshot.info
            else { continue }

            let rate = FleetMetricTotal.reading(info, keys: FleetTotals.hashrateKeys) ?? info.hashRate
            guard rate.isFinite, rate > 0 else { continue }
            candidates.append(Candidate(device: device, rate: rate))
        }

        guard !candidates.isEmpty else { return [] }

        // Sort descending by hashrate; tie-break stably by miner name then id
        let sorted = candidates.sorted {
            if $0.rate != $1.rate {
                return $0.rate > $1.rate
            }
            if $0.device.name != $1.device.name {
                return $0.device.name < $1.device.name
            }
            return $0.device.id.uuidString < $1.device.id.uuidString
        }

        let total = sorted.reduce(0.0) { $0 + $1.rate }
        guard total.isFinite, total > 0 else { return [] }

        // Fractions sum to exactly 1.0
        var remaining = 1.0
        return sorted.enumerated().map { index, item in
            let fraction: Double
            if index == sorted.count - 1 {
                fraction = max(0, remaining)
            } else {
                let calc = item.rate / total
                fraction = calc
                remaining -= calc
            }
            return Slice(
                id: item.device.id,
                name: item.device.name,
                hashrate: item.rate,
                fraction: fraction,
                colorIndex: index
            )
        }
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    /// Preserve proportional, spaced segments without dropping tiny miners off the end.
    static func barLayout(fractions: [Double], width: Double) -> (spacing: Int, widths: [Double]) {
        guard !fractions.isEmpty, width.isFinite, width > 0 else {
            return (0, fractions.map { _ in 0 })
        }
        let count = Double(fractions.count)
        let spacing = width >= 4 * count - 2 ? 2 : 0
        let usable = width - Double(spacing) * (count - 1)
        let minimum = min(2, usable / count)
        let extras = fractions.map { max(0, usable * $0 - minimum) }
        let extraTotal = extras.reduce(0, +)
        guard extraTotal > 0 else { return (spacing, fractions.map { _ in usable / count }) }
        let scale = max(0, usable - minimum * count) / extraTotal
        return (spacing, extras.map { minimum + $0 * scale })
    }
    #endif
}

/// Each miner's share of the fleet hashrate, on a dedicated comparison card:
/// one thin segmented bar plus a wrapping legend. Static (no animation), so live updates
/// only re-lay out a few shapes once per second.
struct FleetHashrateShareStrip: View {
    let slices: [FleetHashrateShare.Slice]
    var adaptiveSurface = false
    #if !HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    #endif

    static let accessibilityTitle = "Hashrate share by miner"
    static let accessibilityID = "dashboard.hashrateShare"

    /// This card is charcoal in both light and dark mode, so use bright fixed colors
    /// rather than the adaptive chart palette (whose light-mode colors are dark).
    static let panelColors: [Color] = [
        Color(red: 0xF5 / 255, green: 0xAC / 255, blue: 0x26 / 255),
        Color(red: 0x2A / 255, green: 0xAE / 255, blue: 0x68 / 255),
        Color(red: 0x7A / 255, green: 0xB6 / 255, blue: 0xEC / 255),
        Color(red: 0xC6 / 255, green: 0xCE / 255, blue: 0xD6 / 255),
        Color(red: 0xE0 / 255, green: 0x7A / 255, blue: 0xB8 / 255)
    ]

    static func panelColor(_ index: Int) -> Color { panelColors[index % panelColors.count] }

    private static let adaptiveColors = [FleetTheme.accent, FleetTheme.positive, FleetTheme.chartThird,
                                         FleetTheme.chartFourth, FleetTheme.warning]

    private func sliceColor(_ index: Int) -> Color {
        adaptiveSurface ? Self.adaptiveColors[index % Self.adaptiveColors.count] : Self.panelColor(index)
    }

    @ViewBuilder var body: some View {
        if slices.count >= 2 {
            strip.fleetCard(padding: FleetSurfaceSpacing.cardInset,
                            fill: adaptiveSurface ? FleetTheme.surface : FleetTheme.charcoal,
                            border: adaptiveSurface ? FleetTheme.separator : FleetTheme.ink.opacity(0.045),
                            cornerRadius: adaptiveSurface ? 20 : 24)
        }
    }

    @ViewBuilder private var strip: some View {
        let content = VStack(alignment: .leading, spacing: 8) {
            heading
            bar
            legend
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        content
        #else
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.accessibilityTitle)
            .accessibilityValue(slices.map(legendLabel).joined(separator: ", "))
            .accessibilityIdentifier(Self.accessibilityID)
        #endif
    }

    @ViewBuilder private var heading: some View {
        let text = Text("Share by miner")
        let color = adaptiveSurface ? FleetTheme.ink : FleetTheme.panelInk
        #if HASHFLEET_DESKTOP_ADAPTER
        text.desktopTextAccessibility(id: Self.accessibilityID, spokenText: Self.accessibilityTitle)
            .fleetFont(.headline).foregroundColor(color)
        #else
        text.fleetFont(.headline).foregroundStyle(color)
        #endif
    }

    @ViewBuilder private var bar: some View {
        let track = GeometryReader { proxy in
            #if HASHFLEET_DESKTOP_ADAPTER
            // The backend rounds both child sizes and positions up. Snap cumulative
            // segment edges first so rounding cannot shrink gaps or extend the track.
            let width = proxy.size.width.rounded(.down)
            let layout = FleetHashrateShare.barLayout(fractions: slices.map(\.fraction), width: width)
            var edge = 0.0
            let widths = layout.widths.map { width in
                let start = edge.rounded()
                edge += width
                return edge.rounded() - start
            }
            let spacing = layout.spacing
            #else
            let spacing: CGFloat = 2
            let usable = max(0, proxy.size.width - spacing * CGFloat(max(0, slices.count - 1)))
            let widths = slices.map { Double(max(2, usable * $0.fraction)) }
            #endif
            HStack(spacing: spacing) {
                ForEach(Array(slices.enumerated()), id: \.element.id) { index, slice in
                    segment(slice, index: index, width: widths[index])
                }
            }
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        track.frame(height: 8)
        #else
        track.frame(height: 8).clipShape(Capsule()).transaction { $0.animation = nil }
        #endif
    }

    private func segment(_ slice: FleetHashrateShare.Slice, index: Int, width: Double) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        let shape = DesktopCapsuleSegment(roundLeading: index == 0, roundTrailing: index == slices.count - 1)
        let nativeWidth = width
        #else
        let shape = Rectangle()
        let nativeWidth = CGFloat(width)
        #endif
        return shape.fill(sliceColor(slice.colorIndex))
            .frame(width: nativeWidth)
            .help("\(slice.name): \(slice.percentageString) · \(slice.formattedHashrate)")
    }

    @ViewBuilder private var legend: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopAdaptiveGrid(slices, minimumWidth: 150, columnSpacing: 12, rowSpacing: 6) { slice in
            legendItem(slice)
        }
        #else
        let columns = [GridItem(dynamicTypeSize >= .xxLarge ? .flexible() : .adaptive(minimum: 150),
                                spacing: 12, alignment: .topLeading)]
        LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
            ForEach(slices) { slice in legendItem(slice) }
        }
        #endif
    }

    private func legendLabel(_ slice: FleetHashrateShare.Slice) -> String {
        "\(slice.name) \(slice.percentageString)"
    }

    private func legendItem(_ slice: FleetHashrateShare.Slice) -> some View {
        let ink = adaptiveSurface ? FleetTheme.secondary : FleetTheme.panelSecondary
        let marker = Text("●")
        let label = Text(legendLabel(slice))
        #if HASHFLEET_DESKTOP_ADAPTER
        let alignment: VerticalAlignment = .top
        #else
        let alignment: VerticalAlignment = .firstTextBaseline
        #endif
        return HStack(alignment: alignment, spacing: 6) {
            #if HASHFLEET_DESKTOP_ADAPTER
            marker.desktopDecorativeText().foregroundColor(sliceColor(slice.colorIndex))
            label.desktopTextAccessibility(id: "\(Self.accessibilityID).miner.\(slice.id.uuidString)")
                .foregroundColor(ink).fixedSize(horizontal: false, vertical: true)
            #else
            marker.foregroundStyle(sliceColor(slice.colorIndex)).accessibilityHidden(true)
            label.foregroundStyle(ink).fixedSize(horizontal: false, vertical: true)
            #endif
        }
        .fleetFont(.footnote)
        .help(slice.formattedHashrate)
    }
}

#if !HASHFLEET_DESKTOP_ADAPTER
/// Minimal wrapping row layout for short legend items.
struct FleetFlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, maxX: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                y += lineHeight + lineSpacing
                x = 0
                lineHeight = 0
            }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            lineHeight = max(lineHeight, size.height)
        }
        return CGSize(width: width.isFinite ? width : maxX, height: y + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, lineHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                y += lineHeight + lineSpacing
                x = bounds.minX
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}
#endif
