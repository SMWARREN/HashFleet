#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#else
import SwiftUI
#endif

/// Colored rounded-square icon tile for sidebar destinations, adapted from ShipSwift's
/// `SWLabelWithIcon` (colored shape behind a white SF Symbol, like System Settings).
/// Static drawing only: no animation, so it adds no idle CPU cost.
enum FleetSidebarTileTint: String, CaseIterable, Sendable {
    case amber, blue, yellow, orange, green, teal, gray, indigo, pink

    var rgb: (Double, Double, Double) {
        switch self {
        case .amber: (0xF5 / 255, 0xAC / 255, 0x26 / 255)
        case .blue: (0x2F / 255, 0x7F / 255, 0xE0 / 255)
        case .yellow: (0xE8 / 255, 0xB4 / 255, 0x00 / 255)
        case .orange: (0xF0 / 255, 0x6E / 255, 0x1E / 255)
        case .green: (0x2A / 255, 0xAE / 255, 0x68 / 255)
        case .teal: (0x1F / 255, 0xA2 / 255, 0xB0 / 255)
        case .gray: (0x7C / 255, 0x86 / 255, 0x8E / 255)
        case .indigo: (0x5E / 255, 0x5C / 255, 0xE6 / 255)
        case .pink: (0xE0 / 255, 0x4F / 255, 0x86 / 255)
        }
    }

    var color: Color { Color(red: rgb.0, green: rgb.1, blue: rgb.2) }

    #if HASHFLEET_DESKTOP_ADAPTER
    /// Highlight sampled from the original Mac tile appearance, not OS accent colors.
    var highlight: Color {
        let (red, green, blue): (Double, Double, Double) = switch self {
        case .amber: (255, 198, 84)
        case .blue: (86, 159, 248)
        case .yellow: (247, 205, 50)
        case .orange: (255, 149, 82)
        case .green: (89, 201, 143)
        case .teal: (81, 193, 203)
        case .gray: (161, 170, 174)
        case .indigo: (133, 129, 255)
        case .pink: (248, 116, 166)
        }
        return Color(red: red / 255, green: green / 255, blue: blue / 255)
    }
    #endif
}

struct FleetSidebarIconStyle: Equatable, Sendable {
    let symbol: String
    let tint: FleetSidebarTileTint
}

extension FleetSidebarDestination {
    /// Icon tile for fixed destinations. Miner rows keep their live status dot instead.
    var iconStyle: FleetSidebarIconStyle? {
        switch self {
        case .overview: FleetSidebarIconStyle(symbol: "gauge.with.needle", tint: .amber)
        case .miner: nil
        case .network: FleetSidebarIconStyle(symbol: "point.3.connected.trianglepath.dotted", tint: .blue)
        case .energy: FleetSidebarIconStyle(symbol: "bolt.fill", tint: .yellow)
        case .achievements: FleetSidebarIconStyle(symbol: "trophy.fill", tint: .orange)
        case .reports: FleetSidebarIconStyle(symbol: "doc.text.fill", tint: .green)
        case .backup: FleetSidebarIconStyle(symbol: "arrow.triangle.2.circlepath", tint: .teal)
        case .monitoring, .preferences: FleetSidebarIconStyle(symbol: "gearshape.fill", tint: .gray)
        case .about: FleetSidebarIconStyle(symbol: "info.circle.fill", tint: .indigo)
        case .support: FleetSidebarIconStyle(symbol: "heart.fill", tint: .pink)
        }
    }
}

struct FleetSidebarIconTile: View {
    /// Same as the shared sidebar icon column, so titles stay aligned on Mac and iPad.
    static let tileSize: CGFloat = FleetSidebarMetrics.iconWidth
    static let symbolSize: CGFloat = 11

    let style: FleetSidebarIconStyle

    #if HASHFLEET_DESKTOP_ADAPTER
    var size: CGFloat = Self.tileSize

    var body: some View {
        let glyphSize = Self.symbolSize * size / Self.tileSize
        return LinearGradient(
            stops: [.init(color: style.tint.highlight, location: 0),
                    .init(color: style.tint.color, location: 0.75),
                    .init(color: style.tint.color, location: 1)],
            startPoint: .top, endPoint: .bottom
        )
            .desktopDecorativeArtwork()
            .frame(width: size, height: size)
            .cornerRadius(size == Self.tileSize ? 5 : 11)
            .overlay {
                let glyph = DesktopSidebarTileGlyph(symbol: style.symbol)
                if glyph.isFilled {
                    glyph.fill(.white)
                        .desktopDecorativeArtwork()
                        .frame(width: glyphSize, height: glyphSize)
                } else {
                    glyph.stroke(.white, style: .init(width: 1.1, cap: .round, join: .round))
                        .desktopDecorativeArtwork()
                        .frame(width: glyphSize, height: glyphSize)
                }
            }
    }
    #else
    var body: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(style.tint.color.gradient)
            .frame(width: Self.tileSize, height: Self.tileSize)
            .overlay {
                Image(systemName: style.symbol)
                    .font(.system(size: Self.symbolSize, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
    }
    #endif
}

/// Sidebar label with the original native Label spacing. The adapter paths are decorative,
/// while the title remains the only accessibility text.
struct FleetSidebarTileLabel: View {
    let title: String
    let destination: FleetSidebarDestination

    #if HASHFLEET_DESKTOP_ADAPTER
    var body: some View {
        if let style = destination.iconStyle {
            HStack(spacing: 8) {
                FleetSidebarIconTile(style: style)
                titleReading
            }
        } else {
            titleReading
        }
    }

    private var titleReading: some View {
        DesktopReadingText(text: title, identifier: "sidebar.title.\(destination.id)", exposeAsElement: true)
            .fleetFont(.footnote)
    }
    #else
    var body: some View {
        if let style = destination.iconStyle {
            Label {
                Text(title)
            } icon: {
                FleetSidebarIconTile(style: style)
            }
        } else {
            Text(title)
        }
    }
    #endif
}
