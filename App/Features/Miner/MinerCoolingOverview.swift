#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

/// The actual readings stay separate from the fan settings the user is editing.
struct MinerCoolingOverview: View {
    let info: MinerInfo?
    let minerName: String?
    let isDemo: Bool
    let isCurrent: Bool
    var animatesArtwork = false
    #if !HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    #endif

    private enum Reading: String, Identifiable {
        case temperature, fan
        var id: Self { self }
    }

    var body: some View {
        #if !HASHFLEET_DESKTOP_ADAPTER
        let shape = RoundedRectangle(cornerRadius: 22)
        #endif
        return VStack(alignment: .leading, spacing: 12) {
            heading
            Text(isDemo ? "Sample readings" : (isCurrent ? "Current readings" : "Last reported readings"))
                .fleetFont(.caption, weight: .semibold)
                .fleetOverviewInk(FleetTheme.secondary)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .accessibilityAddTraits(.isHeader)
                #endif
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopAdaptiveGrid([Reading.temperature, .fan], minimumWidth: 144,
                                columnSpacing: 10, rowSpacing: 10, maximumColumns: 2) { metric in
                sensorReading(metric)
            }
            #else
            FleetMinerDetailGrid(
                maximumColumns: dynamicTypeSize.isAccessibilitySize ? 1 : 2,
                minimumColumnWidth: 112,
                spacing: 10
            ) {
                sensorReading(.temperature)
                sensorReading(.fan)
            }
            #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(FleetLayout.isMac ? 20 : 16)
        #if HASHFLEET_DESKTOP_ADAPTER
        .background { FleetWelcomeLighting(placement: .wideHero) }
        #else
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
        #endif
    }

    private func sensorReading(_ metric: Reading) -> some View {
        switch metric {
        case .temperature:
            let temperature = info.flatMap { FleetFormat.sensor($0, keys: "temp", allowNegative: true) }
            return reading("Chip temperature", value: FleetFormat.measurement(temperature, unit: "°C"),
                           symbol: "thermometer.medium", tint: FleetTheme.warning, id: "temperatureReading")
        case .fan:
            let speed = info.flatMap { FleetFormat.sensor($0, keys: "fanspeed") }.flatMap { $0 <= 100 ? $0 : nil }
            let rpm = info.flatMap { FleetFormat.sensor($0, keys: "fanrpm", "fanRPM") }
            return reading("Fan speed", value: FleetFormat.measurement(speed, unit: "%"),
                           detail: rpm.map { FleetFormat.measurement($0, unit: "RPM") },
                           symbol: "fan", tint: FleetTheme.chartThird, id: "fanSpeedReading")
        }
    }

    private var heading: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                if isDemo {
                    #if HASHFLEET_DESKTOP_ADAPTER
                    Text("DEMO · NO MINER CONNECTED")
                        .fleetFont(.caption2, weight: .semibold, design: .monospaced)
                        .fleetOverviewInk(FleetTheme.accent)
                    #else
                    Label("DEMO · NO MINER CONNECTED", systemImage: "sparkles")
                        .fleetFont(.caption2, weight: .semibold, design: .monospaced)
                        .foregroundStyle(FleetTheme.accent)
                    #endif
                }
                Text("Cooling")
                    #if HASHFLEET_DESKTOP_ADAPTER
                    .desktopTextAccessibility(id: "settings.cooling.title", isHeading: true)
                    #endif
                    .fleetFont(.largeTitle, weight: .bold)
                    #if !HASHFLEET_DESKTOP_ADAPTER
                    .tracking(-0.8)
                    #endif
                    .fleetOverviewInk(FleetTheme.ink)
                    #if !HASHFLEET_DESKTOP_ADAPTER
                    .fleetOverviewID("settings.cooling.title", heading: true)
                    #endif
                if let minerName {
                    Text(minerName)
                        .fleetFont(.subheadline, weight: .medium)
                        .fleetOverviewInk(FleetTheme.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopBundledArtwork(resource: "MinerCoolingArt", width: 104, height: 74)
            #else
            if !dynamicTypeSize.isAccessibilitySize {
                artwork
                    .scaleEffect(1.10)
                    .accessibilityHidden(true)
            }
            #endif
        }
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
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
    #endif

    private func reading(
        _ title: String, value: String, detail: String? = nil, symbol: String, tint: Color, id: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            #if HASHFLEET_DESKTOP_ADAPTER
            Text(title).fleetFont(.caption, weight: .semibold).fleetOverviewInk(tint)
            #else
            Label(title, systemImage: symbol)
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(tint)
            #endif
            Text(value)
                #if HASHFLEET_DESKTOP_ADAPTER
                .desktopTextAccessibility(id: "settings.cooling.\(id)", spokenText: "\(title), \(value)")
                .fleetFont(.title2, weight: .bold, design: .monospaced)
                #else
                .fleetFont(.title2, weight: .bold, design: .rounded)
                .monospacedDigit()
                #endif
                .fleetOverviewInk(FleetTheme.ink)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .fleetOverviewID("settings.cooling.\(id)")
                #endif
            if let detail {
                Text(detail).fleetFont(.caption2).fleetOverviewInk(FleetTheme.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        #if HASHFLEET_DESKTOP_ADAPTER
        .fleetCard(padding: 12, fill: tint.opacity(0.09), border: FleetTheme.separator, cornerRadius: 13)
        #else
        .padding(12)
        .background(tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 13))
        #endif
    }
}
