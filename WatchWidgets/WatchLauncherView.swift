import SwiftUI
import UIKit
import WidgetKit

struct WatchLauncherView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    private static let gold = Color(red: 0.96, green: 0.77, blue: 0.27)
    private static let panel = Color(red: 0.06, green: 0.08, blue: 0.09)

    private var isTemplate: Bool {
        renderingMode != .fullColor
    }

    /// WatchKit's WidgetKit archiver rejects images larger than the watch screen area.
    /// The shared brand assets are 1254x1254 px, so downsample to a crisp complication size.
    private func downsampledBrandImage(named name: String, pixelSize: Int = 96) -> UIImage? {
        guard let source = UIImage(named: name)?.cgImage,
              let context = CGContext(
                  data: nil,
                  width: pixelSize,
                  height: pixelSize,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }
        context.interpolationQuality = .high
        context.draw(source, in: CGRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
        guard let scaled = context.makeImage() else { return nil }
        return UIImage(cgImage: scaled)
    }

    @ViewBuilder
    private var brandImage: some View {
        let assetName = isTemplate ? "HashFleetWidgetTemplate" : "HashFleetWidgetBrand"
        Group {
            if let thumbnail = downsampledBrandImage(named: assetName) {
                Image(uiImage: thumbnail)
                    .renderingMode(isTemplate ? .template : .original)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(assetName)
                    .renderingMode(isTemplate ? .template : .original)
                    .resizable()
                    .scaledToFit()
            }
        }
        .widgetAccentable(isTemplate)
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    brandImage
                        .padding(4)
                }
            case .accessoryCorner:
                brandImage
                    .padding(2)
            case .accessoryInline:
                Label("Hash Fleet", systemImage: "bolt.fill")
            default:
                launcherCard
            }
        }
        .containerBackground(for: .widget) {
            if family == .accessoryRectangular && !isTemplate {
                RadialGradient(
                    colors: [Self.gold.opacity(0.24), .clear],
                    center: .leading,
                    startRadius: 3,
                    endRadius: 115
                )
                .background(Self.panel)
            } else {
                Color.black
            }
        }
        // WidgetKit's default interaction opens the containing Watch app. No URL,
        // App Intent, iPhone handoff or shared miner-data container is required.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Open Hash Fleet")
        .accessibilityHint("View your miners and refresh their readings.")
        .accessibilityIdentifier("watch.widget.launch")
    }

    private var launcherCard: some View {
        HStack(spacing: 8) {
            brandImage
                .frame(width: 30, height: 30)
                .frame(width: 39, height: 39)

            VStack(alignment: .leading, spacing: 2) {
                Text("Hash Fleet")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                Text("Open fleet")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(isTemplate ? Color.secondary : Self.gold)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .layoutPriority(1)

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isTemplate ? Color.secondary : Self.gold)
                .frame(width: 20, height: 20)
                .background {
                    if !isTemplate { Circle().fill(Self.gold.opacity(0.13)) }
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
