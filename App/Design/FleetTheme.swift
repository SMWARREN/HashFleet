import SwiftUI
import HashFleetCore
import Foundation

/// The approved single-miner mark. Keep the image opaque and unmodified so it reads
/// consistently in the toolbar, About screen, and onboarding card.
struct FleetBrandMark: View {
    var size: CGFloat = 72

    var body: some View {
        Image("HashFleetBrand")
            .renderingMode(.original)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            .accessibilityHidden(true)
    }
}

extension View {
    /// Apply before a capsule background so every edge has real content clearance.
    func fleetPillPadding() -> some View {
        padding(FleetSurfaceSpacing.pill)
    }

    /// A menu whose label already draws its own hit area and visual treatment.
    /// Keep native form buttons at their normal style rather than flattening the whole app.
    @ViewBuilder
    func fleetDesignedMenu() -> some View {
        #if os(macOS)
        self.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        #else
        self
        #endif
    }

    /// Numeric content changes in place instead of replacing the whole label. The value is kept as
    /// a string so formatted units such as `TH/s`, `W` and share counts retain their existing layout.
    /// SwiftUI's numeric transition handles the digits while the surrounding label stays anchored.
    /// Native Mac publishes live telemetry every second to dozens of labels at once. Each rolling
    /// numeric transition is a blurred, CPU-rasterized animation, which measured about 57% versus
    /// 20% idle CPU on a live miner page (2026-11-06). Mac labels therefore update in place.
    func fleetNumericUpdate<Value: Equatable>(_ value: Value, reduceMotion requested: Bool) -> some View {
        fleetNumericUpdate(value, reduceMotion: requested, isHeadline: false)
    }

    /// Headline numbers (fleet and miner hashrate) keep rolling digits on every platform.
    func fleetHeadlineNumericUpdate<Value: Equatable>(_ value: Value, reduceMotion requested: Bool) -> some View {
        fleetNumericUpdate(value, reduceMotion: requested, isHeadline: true)
    }

    private func fleetNumericUpdate<Value: Equatable>(
        _ value: Value, reduceMotion requested: Bool, isHeadline: Bool
    ) -> some View {
        let reduceMotion = requested || FleetNumericMotionPolicy.updatesInPlace(isHeadline: isHeadline)
        return contentTransition(reduceMotion ? .identity : .numericText())
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: value)
            .transaction { transaction in
                if reduceMotion { transaction.animation = nil }
            }
    }

    /// Numeric content changes in place using the ambient `accessibilityReduceMotion` environment setting.
    func fleetNumericUpdate<Value: Equatable>(_ value: Value) -> some View {
        modifier(FleetNumericUpdateModifier(value: value, isHeadline: false))
    }

    /// Headline variant using the ambient Reduce Motion setting.
    func fleetHeadlineNumericUpdate<Value: Equatable>(_ value: Value) -> some View {
        modifier(FleetNumericUpdateModifier(value: value, isHeadline: true))
    }
}

/// Where live numeric labels skip the rolling digit animation. Rolling digits are a blurred,
/// CPU-rasterized transition. iOS rolls every label. Native Mac shows many more live labels at
/// once, so it rolls only the headline hashrate numbers and updates secondary labels in place.
/// The system Reduce Motion setting turns all of them off.
enum FleetNumericMotionPolicy {
    static func updatesInPlace(isNativeMac: Bool, isHeadline: Bool = false) -> Bool {
        isNativeMac && !isHeadline
    }

    static func updatesInPlace(isHeadline: Bool) -> Bool {
        #if os(macOS)
        updatesInPlace(isNativeMac: true, isHeadline: isHeadline)
        #else
        updatesInPlace(isNativeMac: false, isHeadline: isHeadline)
        #endif
    }

    static var updatesInPlace: Bool { updatesInPlace(isHeadline: false) }
}

private struct FleetNumericUpdateModifier<Value: Equatable>: ViewModifier {
    let value: Value
    let isHeadline: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let reduceMotion = reduceMotion || FleetNumericMotionPolicy.updatesInPlace(isHeadline: isHeadline)
        return content
            .contentTransition(reduceMotion ? .identity : .numericText())
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: value)
            .transaction { transaction in
                if reduceMotion { transaction.animation = nil }
            }
    }
}

struct FleetSectionLabel: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .fleetFont(.title3, weight: .semibold)
                .foregroundStyle(FleetTheme.ink)
            if let subtitle {
                Text(subtitle)
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct FleetStatusBadge: View {
    let title: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
                .accessibilityHidden(true)
            Text(title)
                .fleetFont(.caption, weight: .semibold)
        }
        .foregroundStyle(color)
        .fleetPillPadding()
        .background(color.opacity(0.09), in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

struct MinerUptimeLabel: View {
    let reportedSeconds: Int?
    let observedAt: Date?
    let identifier: String
    var color: Color = FleetTheme.secondary

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(Self.humanReadable(seconds: currentSeconds(at: context.date)))
                .fleetFont(.caption2, design: .monospaced)
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityIdentifier(identifier)
        }
    }

    private func currentSeconds(at date: Date) -> Int? {
        guard let reportedSeconds, reportedSeconds >= 0 else { return nil }
        let elapsed = observedAt.map { max(0, date.timeIntervalSince($0)) } ?? 0
        return reportedSeconds + Int(elapsed)
    }

    private static func humanReadable(seconds: Int?) -> String {
        guard let seconds, seconds >= 0 else { return "Uptime not reported" }
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3_600
        let minutes = (seconds % 3_600) / 60
        let remainder = seconds % 60

        if days > 0 { return "Uptime \(days)d \(hours)h \(minutes)m \(remainder)s" }
        if hours > 0 { return "Uptime \(hours)h \(minutes)m \(remainder)s" }
        if minutes > 0 { return "Uptime \(minutes)m \(remainder)s" }
        return "Uptime \(remainder)s"
    }
}

/// The five known SHA-256 mining coins are bundled into the app's asset catalog.
/// CoinGecko still supplies live ticker and market data, but icon rendering never
/// needs a network request or device-side cache.
enum FleetCoinIconAsset {
    static func name(for coin: MiningPoolCoin) -> String {
        switch coin {
        case .btc: "CoinBitcoin"
        case .bch: "CoinBitcoinCash"
        case .bc2: "CoinBitcoinII"
        case .bch2: "CoinBitcoinCashII"
        case .xec: "CoinECash"
        case .dgb: "CoinDigiByte"
        }
    }
}

/// Uses a checked-in asset for supported coins and keeps the native ticker mark
/// for unknown or unavailable coin identities.
struct CoinGeckoIcon: View {
    let coin: MiningPoolCoin?
    let fallbackTicker: String
    var size: CGFloat = 24

    var body: some View {
        Group {
            if let coin {
                Image(FleetCoinIconAsset.name(for: coin))
                    .resizable()
                    .scaledToFit()
                    .padding(size * 0.08)
            } else {
                fallback
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    private var fallback: some View {
        ZStack {
            Circle().fill(fallbackColor)
            Text(fallbackTicker == "BTC" ? "₿" : fallbackTicker)
                .font(.system(size: fallbackTicker == "BTC" ? size * 0.54 : size * 0.30,
                              weight: .bold, design: .rounded))
                .minimumScaleFactor(0.55)
                .foregroundStyle(fallbackTicker == "BTC" || fallbackTicker == "BCH"
                    ? Color.black : FleetTheme.buttonInk)
        }
    }

    private var fallbackColor: Color {
        switch fallbackTicker {
        case "BTC": return Color(red: 0.95, green: 0.48, blue: 0.10)
        case "BCH": return Color(red: 0.18, green: 0.62, blue: 0.36)
        default: return FleetTheme.accent
        }
    }
}

/// Converts a reported web or stratum endpoint into a safe browser destination.
///
/// Stratum is not a web protocol, so stratum endpoints open at the host's HTTPS origin instead of
/// forwarding a mining port or path. Userinfo, query strings and fragments are always discarded.
/// This keeps a tap useful without ever handing a wallet, worker name or password to Safari.
enum FleetBrowserURL {
    private static let acceptedSchemes = Set(["http", "https", "stratum", "stratum+tcp", "stratum+ssl", "tcp", "ssl"])

    static func destination(for raw: String, defaultScheme: String = "https") -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "Not reported" else { return nil }

        let hasExplicitScheme = trimmed.range(of: "^[A-Za-z][A-Za-z0-9+.-]*://", options: .regularExpression) != nil
        let fallbackScheme = defaultScheme.lowercased()
        guard ["http", "https"].contains(fallbackScheme) else { return nil }
        let candidate = hasExplicitScheme ? trimmed : "\(fallbackScheme)://\(trimmed)"
        guard var components = URLComponents(string: candidate),
              let sourceScheme = components.scheme?.lowercased(),
              acceptedSchemes.contains(sourceScheme),
              let host = components.host, !host.isEmpty else {
            return nil
        }

        let isWebEndpoint = sourceScheme == "http" || sourceScheme == "https"
        components.scheme = isWebEndpoint ? sourceScheme : "https"
        components.user = nil
        components.password = nil
        components.query = nil
        components.fragment = nil

        // A stratum port is a mining service port, not normally a browser service. Opening the
        // origin avoids a misleading blank page while retaining an explicit HTTP(S) port for real
        // web endpoints such as a local miner dashboard.
        if !isWebEndpoint {
            components.port = nil
            components.path = ""
        }

        guard let destination = components.url, destination.host != nil else { return nil }
        return destination
    }
}

/// A small shared link presentation for reported endpoints. Invalid or intentionally omitted
/// values remain plain text rather than becoming a dead or unsafe control.
struct BrowserLink: View {
    let label: String
    let rawValue: String
    let identifier: String?
    let font: Font
    let defaultScheme: String
    let alignment: Alignment

    init(
        label: String,
        rawValue: String,
        identifier: String? = nil,
        font: Font = .caption,
        defaultScheme: String = "https",
        alignment: Alignment = .leading
    ) {
        self.label = label
        self.rawValue = rawValue
        self.identifier = identifier
        self.font = font
        self.defaultScheme = defaultScheme
        self.alignment = alignment
    }

    var body: some View {
        if let destination = FleetBrowserURL.destination(for: rawValue, defaultScheme: defaultScheme) {
            Link(destination: destination) {
                labelView
            }
            .accessibilityHint("Opens this site in your browser")
            .accessibilityIdentifier(identifier ?? "")
        } else {
            labelView
                .textSelection(.enabled)
                .accessibilityIdentifier(identifier ?? "")
        }
    }

    private var labelView: some View {
        HStack(spacing: 5) {
            Text(label)
                .lineLimit(1)
                .truncationMode(.middle)
            if FleetBrowserURL.destination(for: rawValue, defaultScheme: defaultScheme) != nil {
                Image(systemName: "arrow.up.right")
                    .fleetFont(.caption2, weight: .semibold)
                    .accessibilityHidden(true)
            }
        }
        .font(font)
        .foregroundStyle(FleetTheme.accent)
        .frame(maxWidth: .infinity, alignment: alignment)
        .multilineTextAlignment(alignment == .trailing ? .trailing : .leading)
        .contentShape(Rectangle())
        .accessibilityLabel(label)
    }
}
