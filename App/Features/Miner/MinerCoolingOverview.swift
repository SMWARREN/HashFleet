import SwiftUI
import HashFleetCore

/// The actual readings stay separate from the fan settings the user is editing.
struct MinerCoolingOverview: View {
    let info: MinerInfo?
    let minerName: String?
    let isDemo: Bool
    let isCurrent: Bool
    var animatesArtwork = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        let temperature = info.flatMap { FleetFormat.sensor($0, keys: "temp", allowNegative: true) }
        let speed = info.flatMap { FleetFormat.sensor($0, keys: "fanspeed") }.flatMap { $0 <= 100 ? $0 : nil }
        let rpm = info.flatMap { FleetFormat.sensor($0, keys: "fanrpm", "fanRPM") }
        return VStack(alignment: .leading, spacing: 12) {
            heading
            Text(isDemo ? "Sample readings" : (isCurrent ? "Current readings" : "Last reported readings"))
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityAddTraits(.isHeader)
            FleetMinerDetailGrid(
                maximumColumns: dynamicTypeSize.isAccessibilitySize ? 1 : 2,
                minimumColumnWidth: 112,
                spacing: 10
            ) {
                reading("Chip temperature", value: FleetFormat.measurement(temperature, unit: "°C"),
                        symbol: "thermometer.medium", tint: FleetTheme.warning, id: "temperatureReading")
                reading("Fan speed", value: FleetFormat.measurement(speed, unit: "%"),
                        detail: rpm.map { FleetFormat.measurement($0, unit: "RPM") },
                        symbol: "fan", tint: FleetTheme.chartThird, id: "fanSpeedReading")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(FleetLayout.isMac ? 20 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private var heading: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                if isDemo {
                    Label("DEMO · NO MINER CONNECTED", systemImage: "sparkles")
                        .fleetFont(.caption2, weight: .semibold, design: .monospaced)
                        .foregroundStyle(FleetTheme.accent)
                }
                Text("Cooling")
                    .fleetFont(.largeTitle, weight: .bold)
                    .tracking(-0.8)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("settings.cooling.title")
                if let minerName {
                    Text(minerName)
                        .fleetFont(.subheadline, weight: .medium)
                        .foregroundStyle(FleetTheme.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !dynamicTypeSize.isAccessibilitySize {
                artwork
                    .scaleEffect(1.10)
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder private var artwork: some View {
        let size = CGSize(width: FleetLayout.isMac ? 130 : 88, height: FleetLayout.isMac ? 92 : 65)
        if animatesArtwork {
            FleetAnimatedArt(.minerCooling, size: size, accessibilityIdentifier: "settings.cooling.artwork")
        } else {
            Image(FleetArtLoop.minerCooling.staticImageName)
                .renderingMode(.original)
                .resizable()
                .scaledToFit()
                .frame(width: size.width, height: size.height)
        }
    }

    private func reading(
        _ title: String, value: String, detail: String? = nil, symbol: String, tint: Color, id: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: symbol)
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(tint)
            Text(value)
                .fleetFont(.title2, weight: .bold, design: .rounded)
                .monospacedDigit()
                .foregroundStyle(FleetTheme.ink)
                .accessibilityIdentifier("settings.cooling.\(id)")
            if let detail {
                Text(detail).fleetFont(.caption2).foregroundStyle(FleetTheme.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(12)
        .background(tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 13))
    }
}
