import SwiftUI
import HashFleetCore

struct MinerTuningReadingsCard: View {
    let readings: MinerTuningPreviewReadings
    let isDemo: Bool
    let isConnected: Bool
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18)
        VStack(alignment: .leading, spacing: 9) {
            let headingLayout = textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                : AnyLayout(HStackLayout(spacing: 8))
            headingLayout {
                Label {
                    Text("Current readings")
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("tuning.preview.readings")
                } icon: {
                    Image(systemName: "waveform.path")
                        .foregroundStyle(FleetTheme.accent)
                        .accessibilityHidden(true)
                }
                .fleetFont(.headline, weight: .semibold)
                .frame(maxWidth: .infinity, alignment: .leading)

                FleetStatusBadge(title: isDemo ? "Demo" : (isConnected ? "Live" : "Reported"),
                                 color: isDemo ? FleetTheme.accent : (isConnected ? FleetTheme.positive : FleetTheme.secondary))
            }

            let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 6, alignment: .topLeading),
                                count: textSize.isAccessibilitySize ? 2 : 4)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                metric("Hashrate", readings.hashrate.map { FleetFormat.hashrateWithUnit($0) } ?? "Not reported", id: "hashrate")
                metric("Chip temp", FleetFormat.measurement(readings.temperature, unit: "°C"), id: "temperature")
                metric("Clock", MinerTuningPreviewDraft.Field.frequency.formatted(readings.clock), id: "clock")
                metric("Core voltage", MinerTuningPreviewDraft.Field.coreVoltage.formatted(readings.voltage), id: "voltage")
            }
        }
        .padding(FleetLayout.isMac ? 15 : 11)
        .background {
            if FleetLayout.isMac {
                shape.fill(FleetTheme.surface)
            } else {
                FleetWelcomeLighting(placement: .wideHero).clipShape(shape)
            }
        }
        .overlay { shape.strokeBorder(FleetTheme.separator).allowsHitTesting(false) }
    }

    private func metric(_ title: String, _ reading: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .fleetFont(.caption2)
                .foregroundStyle(FleetTheme.secondary)
                .lineLimit(textSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(0.85)
            Text(reading)
                .fleetFont(FleetLayout.isMac ? .title3 : .subheadline, weight: .semibold)
                .monospacedDigit()
                .lineLimit(textSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(0.82)
                .accessibilityIdentifier("tuning.preview.readings.\(id)")
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, FleetLayout.isMac ? 10 : 6)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: FleetLayout.isMac ? 54 : 44, alignment: .topLeading)
        .background(FleetTheme.canvas.opacity(0.76), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct MinerTuningMasthead<Accessory: View>: View {
    let deviceName: String
    @ViewBuilder var accessory: Accessory
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 14))
        layout {
            VStack(alignment: .leading, spacing: 5) {
                Text("Frequency & voltage")
                    .fleetFont(.largeTitle, weight: .bold)
                    .tracking(-0.8)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("tuning.preview.title")
                Text(deviceName)
                    .fleetFont(.subheadline, weight: .medium)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            accessory
        }
        .padding(FleetLayout.isMac ? 18 : 14)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }
}
