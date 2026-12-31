import Foundation
import HashFleetCore

// Numeric shim used by the pinned FleetSidebarTileTint declaration. The Windows
// renderer chooses a system glyph instead of embedding an Apple symbol asset.
struct Color {
    let red: Double
    let green: Double
    let blue: Double

    var rgb: UInt32 {
        UInt32((red * 255).rounded()) << 16 | UInt32((green * 255).rounded()) << 8 | UInt32((blue * 255).rounded())
    }
}

public struct SidebarTile {
    public let rgb: UInt32
    public let glyph: String
    public static let width = Double(FleetLayout.sidebarIconWidth)

    private init(_ destination: FleetSidebarDestination) {
        guard let style = destination.iconStyle else { preconditionFailure("Miner rows have a status dot") }
        rgb = style.tint.color.rgb
        switch style.symbol {
        case "gauge.with.needle": glyph = "\u{EC4A}"
        case "point.3.connected.trianglepath.dotted": glyph = "\u{E968}"
        case "bolt.fill": glyph = "\u{E945}"
        case "trophy.fill": glyph = "\u{E735}"
        case "doc.text.fill": glyph = "\u{E8A5}"
        case "arrow.triangle.2.circlepath": glyph = "\u{E895}"
        case "gearshape.fill": glyph = "\u{E713}"
        case "info.circle.fill": glyph = "\u{E946}"
        case "heart.fill": glyph = "\u{EB52}"
        default: glyph = "\u{E8FD}"
        }
    }

    public static let overview = Self(.overview)
    public static let network = Self(.network)
    public static let energy = Self(.energy)
    public static let achievements = Self(.achievements)
    public static let reports = Self(.reports)
    public static let backup = Self(.backup)
    public static let settings = Self(.preferences)
    public static let about = Self(.about)
    public static let support = Self(.support)
}

/// Display-only summary. Unknown and out-of-date readings never turn into zeros.
public struct SidebarReading {
    public let rate: String
    public let temperature: String
    public let status: String
    public let dot: UInt32

    public init(demo: PreviewFleet.Miner) {
        self.init(info: demo.info, status: "Demo", dot: SidebarTile.overview.rgb)
    }

    public init(saved: LocalReading?) {
        let current = saved?.canReview == true
        self.init(info: current ? saved?.info : nil, status: current ? "Verified at capture" : saved == nil ? "Not read" : "Stale",
                  dot: current ? 0x398152 : 0x888B90)
    }

    public init(simulator: LabSnapshot) {
        self.init(info: simulator.info, status: "Simulator", dot: SidebarTile.overview.rgb)
    }

    private init(info: MinerInfo?, status: String, dot: UInt32) {
        self.status = status
        self.dot = dot
        rate = info.flatMap { TrendMetric.hashrate.reading($0) }.map { FleetFormat.hashrateWithUnit($0) } ?? "–"
        // As on Mac, show the sensor reading, not the chart's positive-only sample filter.
        temperature = info.flatMap { FleetFormat.sensor($0, keys: "temp") }.map { FleetFormat.number($0) + "°C" } ?? "–"
    }
}
