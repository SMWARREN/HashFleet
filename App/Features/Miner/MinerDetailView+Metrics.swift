#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

struct MinerReportedTemperature: Identifiable, Equatable {
    let title: String
    let key: String
    var id: String { key }
}

struct MinerCoolingMetric: Identifiable, Equatable {
    let title: String
    let value: Double?
    let unit: String
    let symbol: String
    var id: String { title }
}

enum MinerThermalPresentation {
    static let title = "Cooling"
    static let subtitle = "Temperatures & fan readings"
    static let disclosureID = "detail.coolingDisclosure"
    static let sensorNote = "Temperature labels follow the reported sensors, not ASIC count."
    static let comparisonNote = "Temperature color shows direction only. It is not a firmware health verdict."

    static func reportedTemperatures(_ info: MinerInfo) -> [MinerReportedTemperature] {
        var readings = [MinerReportedTemperature(title: "Temperature", key: "temp")]
        if FleetFormat.sensor(info, keys: "temp2") != nil {
            readings.append(.init(title: "Temperature 2", key: "temp2"))
        }
        return readings
    }

    static func metrics(_ info: MinerInfo) -> [MinerCoolingMetric] {
        reportedTemperatures(info).map { reading in
            MinerCoolingMetric(title: reading.title, value: FleetFormat.sensor(info, keys: reading.key),
                               unit: "°C", symbol: "thermometer.medium")
        } + [
            .init(title: "VR temp", value: FleetFormat.sensor(info, keys: "vrTemp"), unit: "°C", symbol: "cpu"),
            .init(title: "Fan speed", value: FleetFormat.sensor(info, keys: "fanspeed", "fanSpeed"), unit: "%", symbol: "fan"),
            .init(title: "Fan rotation", value: FleetFormat.sensor(info, keys: "fanrpm", "fanRpm"),
                  unit: "RPM", symbol: "arrow.triangle.2.circlepath")
        ]
    }
}

extension MinerDetailView {
    func coolingCard(_ info: MinerInfo) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        VStack(alignment: .leading, spacing: 12) {
            DesktopMinerLink(title: MinerThermalPresentation.title, subtitle: MinerThermalPresentation.subtitle,
                             id: MinerThermalPresentation.disclosureID, icon: .refreshing, expanded: showsCooling) {
                showsCooling.toggle()
            }
            if showsCooling { coolingReadings(info).fleetCard(padding: 16) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        #else
        collapsibleCard(
            spec: MinerDetailCardSpec(
                title: MinerThermalPresentation.title,
                subtitle: MinerThermalPresentation.subtitle,
                symbol: "fan",
                id: MinerThermalPresentation.disclosureID,
                settings: .cooling,
                settingsID: "detail.cooling.settings"
            ),
            expanded: $showsCooling
        ) { coolingReadings(info) }
        #endif
    }

    private func coolingReadings(_ info: MinerInfo) -> some View {
        let readings = MinerThermalPresentation.metrics(info)
        return VStack(alignment: .leading, spacing: 12) {
            coolingComparison(info)
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopAdaptiveGrid(readings, minimumWidth: 140, columnSpacing: 10, rowSpacing: 10, maximumColumns: 2) { reading in
                MinerDetailMetric(title: reading.title, value: reading.value, unit: reading.unit, symbol: reading.symbol)
            }
            #else
            metricGrid {
                ForEach(readings) { reading in
                    MinerDetailMetric(title: reading.title, value: reading.value, unit: reading.unit, symbol: reading.symbol)
                }
            }
            #endif
            Text(MinerThermalPresentation.sensorNote)
                .fleetFont(.caption2)
                .fleetOverviewInk(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    func comparisonLabel(_ comparison: MinerCoolingComparison) -> String {
        let current = coolingValue(comparison.current, unit: comparison.unit)
        let delta = coolingValue(abs(comparison.delta), unit: comparison.unit)
        let previous = coolingValue(comparison.previous, unit: comparison.unit)
        return "Now \(current), \(comparison.direction.voiceLabel) \(delta), was \(previous)"
    }

    func comparisonColor(_ comparison: MinerCoolingComparison) -> Color {
        guard comparison.title.localizedCaseInsensitiveContains("temp") else { return FleetTheme.secondary }
        switch comparison.direction {
        case .decreased: return FleetTheme.positive
        case .unchanged: return FleetTheme.secondary
        case .increased: return FleetTheme.warning
        }
    }

    func coolingValue(_ value: Double, unit: String) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0...1))))\(unit)"
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    @ViewBuilder private func coolingComparison(_ info: MinerInfo) -> some View {
        let comparisons = MinerCoolingComparison.readings(current: info, previous: store.snapshot(for: device.id)?.previousInfo)
        if !comparisons.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Since previous sample").fleetFont(.caption, weight: .semibold)
                    .fleetOverviewInk(FleetTheme.secondary)
                    .fleetOverviewID("detail.coolingComparison", heading: true)
                ForEach(comparisons) { comparison in
                    Text("\(comparison.title): \(comparisonLabel(comparison))")
                        .fleetFont(.caption, design: .monospaced)
                        .fleetOverviewInk(comparisonColor(comparison))
                        .fleetOverviewID("detail.coolingComparison.\(comparison.id)")
                }
                Text(MinerThermalPresentation.comparisonNote).fleetFont(.caption2)
                    .fleetOverviewInk(FleetTheme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fleetCard(padding: FleetSurfaceSpacing.cardInset, fill: FleetTheme.canvas.opacity(0.7), cornerRadius: 12)
        }
    }
    #endif
}

#if !HASHFLEET_DESKTOP_ADAPTER
/// Metric grid, cooling comparison and hero cards for MinerDetailView. Moved out of
/// MinerDetailView.swift for file/type length; identifiers and behavior are unchanged.
extension MinerDetailView {
    var metricGrid: FleetMinerDetailGrid {
        FleetMinerDetailGrid(maximumColumns: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
    }

    func metrics(_ info: MinerInfo, diagnostics: MinerDiagnosticsModel) -> some View {
        VStack(spacing: 14) {
            // These primary readings never collapse, and no extra header pushes them below the
            // initial viewport. Supply voltage uses the same audited mV source as diagnostics.
            primaryMetrics(info, diagnostics: diagnostics)
            coolingCard(info).fleetTourTarget("guide.cooling")
            tuningCard(info)
            secondaryMetrics(info, diagnostics: diagnostics)
        }
    }

    func primaryMetrics(_ info: MinerInfo, diagnostics: MinerDiagnosticsModel) -> some View {
        metricGrid {
            metric("Power", value: FleetFormat.sensor(info, keys: "power"), unit: "W", symbol: "bolt")
            metric(
                "Input voltage",
                value: diagnostics.electrical.inputVoltageMV.map { $0 / 1_000 },
                unit: "V",
                symbol: "powerplug"
            )
        }
    }

    func tuningCard(_ info: MinerInfo) -> some View {
        collapsibleCard(
            spec: MinerDetailCardSpec(
                title: "Tuning",
                subtitle: "Frequency & core voltage",
                symbol: "gauge.with.dots.needle.67percent",
                id: "detail.tuningDisclosure",
                settings: .tuning,
                settingsID: "detail.tuning.settings"
            ),
            expanded: $showsTuning
        ) {
            metricGrid {
                metric(
                    "Frequency",
                    value: FleetFormat.sensor(info, keys: "frequency"),
                    unit: "MHz",
                    symbol: "waveform"
                )
                metric(
                    "Core voltage",
                    value: FleetFormat.sensor(info, keys: "coreVoltage"),
                    unit: "mV",
                    symbol: "powerplug"
                )
            }
        }
    }

    func secondaryMetrics(_ info: MinerInfo, diagnostics: MinerDiagnosticsModel) -> some View {
        metricGrid {
            metric(
                "Wi-Fi signal",
                value: FleetFormat.sensor(info, keys: "wifiRSSI", "wifiRssi", allowNegative: true),
                unit: "dBm",
                symbol: "wifi"
            )
            // Same audited derivation the diagnostics section uses, so the two can never disagree.
            metric(
                "Efficiency",
                value: diagnostics.electrical.efficiencyJoulesPerTerahash,
                unit: "J/TH",
                symbol: "leaf"
            )
        }
    }

    func metric(_ title: String, value: Double?, unit: String, symbol: String) -> some View {
        MinerDetailMetric(title: title, value: value, unit: unit, symbol: symbol)
    }

    @ViewBuilder
    func coolingComparison(_ info: MinerInfo) -> some View {
        let comparisons = MinerCoolingComparison.readings(current: info, previous: snapshot?.previousInfo)
        if !comparisons.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label("Since previous sample", systemImage: "clock.arrow.circlepath")
                    .fleetFont(.caption, weight: .semibold)
                    .foregroundStyle(FleetTheme.secondary)
                ForEach(comparisons) { comparison in
                    // One recorded line per reading: header stays on the leading side, the
                    // Now/delta/was values stay on the right and shrink instead of wrapping.
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            comparisonTitle(comparison)
                        }
                        Spacer(minLength: 4)
                        comparisonValues(comparison)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Text(MinerThermalPresentation.comparisonNote)
                    .fleetFont(.caption2)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(FleetSurfaceSpacing.cardInset)
            .background(FleetTheme.canvas.opacity(0.7), in: RoundedRectangle(cornerRadius: 12))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("detail.coolingComparison")
        }
    }

    func comparisonTitle(_ comparison: MinerCoolingComparison) -> some View {
        Text(comparison.title)
            .fleetFont(.caption, design: .monospaced)
            .foregroundStyle(FleetTheme.secondary)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .frame(width: coolingComparisonLabelWidth, alignment: .leading)
    }

    func comparisonValues(_ comparison: MinerCoolingComparison) -> some View {
        let color = comparisonColor(comparison)
        let currentText = coolingValue(comparison.current, unit: comparison.unit)
        let deltaText = coolingValue(abs(comparison.delta), unit: comparison.unit)
        let previousText = coolingValue(comparison.previous, unit: comparison.unit)
        return HStack(spacing: 5) {
            Text("Now \(currentText)")
                .monospacedDigit()
                .fleetNumericUpdate(currentText, reduceMotion: reduceMotion)
            Image(systemName: comparison.direction.symbol)
                .accessibilityHidden(true)
            Text(deltaText)
                .monospacedDigit()
                .fleetNumericUpdate(deltaText, reduceMotion: reduceMotion)
            Text("was \(previousText)")
                .monospacedDigit()
                .fleetNumericUpdate(previousText, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: CGFloat.infinity, alignment: .trailing)
        .fleetFont(.caption, design: .monospaced)
        .foregroundStyle(color)
        .lineLimit(1)
        .minimumScaleFactor(0.72)
        .accessibilityLabel(comparisonLabel(comparison))
    }

    @ViewBuilder
    func heroConditions(_ info: MinerInfo, compact: Bool = false) -> some View {
        // The two readings an owner checks first, promoted beside the hashrate.
        let temp = MinerHeroReading(
            title: "Temperature",
            symbol: "thermometer.medium",
            tint: FleetTheme.warning,
            value: FleetFormat.sensor(info, keys: "temp"),
            unit: "°C",
            caption: "Chip temperature",
            id: "detail.hero.temperature"
        )
        let power = MinerHeroReading(
            title: "Power",
            symbol: "bolt.fill",
            tint: FleetTheme.chartThird,
            value: FleetFormat.sensor(info, keys: "power"),
            unit: "W",
            caption: "Total device power",
            id: "detail.hero.power"
        )
        if dynamicTypeSize.isAccessibilitySize {
            heroCondition(temp, compact: compact)
            heroCondition(power, compact: compact)
        } else {
            HStack(alignment: .top, spacing: compact ? 10 : 12) {
                heroCondition(temp, compact: compact)
                heroCondition(power, compact: compact)
            }
            // Keep the pair the same height when one title wraps to two lines.
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func heroCondition(_ reading: MinerHeroReading, compact: Bool) -> some View {
        if !compact || reading.value != nil {
            heroConditionCard(reading, compact: compact)
        }
    }

    private func heroConditionCard(_ reading: MinerHeroReading, compact: Bool) -> some View {
        let display =
            reading.value.map { $0.formatted(.number.precision(.fractionLength(0...1))) }
            ?? "Not reported"
        let spokenUnit = reading.unit == "°C" ? "degrees Celsius" : "watts"
        return VStack(alignment: .leading, spacing: 5) {
            Label {
                Text(reading.title)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    .minimumScaleFactor(0.75)
            } icon: {
                Image(systemName: reading.symbol)
                    .frame(width: 26, height: 26)
                    .background(reading.tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 8))
            }
            .fleetFont(.caption, weight: .semibold)
            .foregroundStyle(reading.tint)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(display)
                    .fleetFont(.title2, weight: .bold, design: .rounded)
                    .monospacedDigit()
                    .foregroundStyle(FleetTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .fleetNumericUpdate(display, reduceMotion: reduceMotion)
                if reading.value != nil {
                    Text(reading.unit).fleetFont(.subheadline).foregroundStyle(FleetTheme.secondary)
                }
            }
            Text(reading.caption)
                .fleetFont(.caption2)
                .foregroundStyle(FleetTheme.secondary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: FleetLayout.isMac ? 14 : 12, border: reading.tint.opacity(0.22), cornerRadius: 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(compact ? "\(reading.title), \(reading.caption)\(store.isDemo ? " (sample)" : "")"
                            : reading.accessibilityLabel(display: display, isSample: store.isDemo))
        .accessibilityValue(compact && reading.value != nil ? "\(display) \(spokenUnit)" : "")
        .accessibilityIdentifier(reading.id)
    }
}
#endif
