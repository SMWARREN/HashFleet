#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

extension MinerTuningSessionView {
    #if !HASHFLEET_DESKTOP_ADAPTER
    var info: MinerInfo? { store.snapshot(for: device.id)?.info }

    /// Self-contained title identity so every entry point (quick link, card gear, dashboard,
    /// settings hub) shows the miner name and coin instead of relying on an inherited environment.
    var navigationIdentity: MinerNavigationIdentity {
        let context = MinerMiningContext.resolve(info: info)
        let coin = context.pool?.coin
        return MinerNavigationIdentity(
            deviceName: device.name,
            poolName: context.pool == nil ? nil : context.providerLabel,
            coin: coin,
            market: coin.flatMap { insights?.coinMarkets[$0] }
        )
    }
    #endif

    var capabilityReport: MinerCapabilityReport? {
        store.capabilities.reports[device.id]
    }

    var reference: MinerTuningReference? {
        guard let asic = capabilityReport?.asic else { return nil }
        return try? MinerTuningReference(json: asic)
    }

    var configuredFrequency: Double? { MinerTuningSessionMath.validFrequency(info?.raw["frequency"]?.doubleValue) }
    var configuredVoltage: Double? { info.flatMap(MinerTuningPreviewDraft.configuredVoltage(from:)) }
    #if !HASHFLEET_DESKTOP_ADAPTER
    private var actualFrequency: Double? { MinerTuningSessionMath.validFrequency(info?.raw["actualFrequency"]?.doubleValue) }
    private var measuredVoltage: Double? { MinerTuningSessionMath.validMeasuredVoltage(diagnostics.electrical.actualCoreVoltageMV) }

    var chipCount: Int {
        max(1, MinerTuningSessionMath.chipCount(reference: reference, info: info) ?? 1)
    }

    var chipCountWasReported: Bool {
        MinerTuningSessionMath.chipCount(reference: reference, info: info) != nil
    }

    private var diagnostics: MinerDiagnosticsModel {
        MinerDiagnosticsModel(info: info ?? MinerInfo(raw: [:]))
    }

    private var coreReadings: [MinerTuningCoreReading] {
        MinerTuningSessionMath.coreReadings(
            count: chipCount,
            primaryTemperature: diagnostics.thermal.primaryChipTempCelsius,
            secondaryTemperature: diagnostics.thermal.secondaryChipTempCelsius,
            voltageMillivolts: diagnostics.electrical.actualCoreVoltageMV
                ?? diagnostics.electrical.configuredCoreVoltageMV
        )
    }

    var referenceMaximum: Double? { MinerTuningSessionMath.referenceMaximum(reference) }
    #endif

    var isBeyondReference: Bool {
        MinerTuningSessionMath.isBeyondReference(frequency, reference: reference)
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    private var controlRange: ClosedRange<Double> {
        MinerTuningSessionMath.controlRange(
            current: setpoints.frequencyBaseline ?? 1, reference: reference
        )
    }

    var voltageReferenceMaximum: Double? { MinerTuningSessionMath.voltageReferenceMaximum(reference) }
    #endif

    var isVoltageBeyondReference: Bool {
        MinerTuningSessionMath.isVoltageBeyondReference(coreVoltage, reference: reference)
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    private var voltageRange: ClosedRange<Double> {
        MinerTuningSessionMath.voltageControlRange(
            current: setpoints.voltageBaseline ?? 1,
            reference: reference
        )
    }

    /// Car-style instrument cluster: frequency "tach" beside a core-voltage gauge, with a strip
    /// that compares what is staged against what the miner runs now.
    var advancedControlsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            if MinerTuningPreviewDraft.voltageIsMeasuredOnly(
                family: device.firmwareFamily ?? info?.raw["firmwareFamily"]?.stringValue
            ) {
                FleetMinerDetailGrid(maximumColumns: FleetLayout.isMac ? 2 : 1, minimumColumnWidth: 250, spacing: 14) {
                    if FleetLayout.isMac { frequencyDial.disabled(editsLocked) }
                    measuredVoltageCard
                    if !FleetLayout.isMac { frequencyDial.disabled(editsLocked) }
                }
            } else {
                MinerTuningDialPair(
                    frequency: frequencyDial,
                    voltage: MinerTuningDial(
                        title: "Core voltage",
                        unit: "mV",
                        setpoint: voltageBinding,
                        range: voltageRange,
                        liveValue: measuredVoltage,
                        configuredValue: configuredVoltage,
                        referenceMaximum: voltageReferenceMaximum,
                        isBeyondReference: isVoltageBeyondReference,
                        isRestricted: voltageRestriction != nil,
                        isEnabled: setpoints.coreVoltage != nil,
                        referenceOptions: reference?.voltageOptions ?? [],
                        step: 5,
                        coarseStep: 25,
                        accessibilityPrefix: "tuningSession.voltage",
                        valueIdentifier: "tuningSession.voltageValue",
                        compact: compactAdvanced
                    )
                )
                .disabled(editsLocked)
            }
            if !compactAdvanced, setpoints.frequency != nil, setpoints.coreVoltage != nil {
                MinerTuningDeltaStrip(
                    stagedFrequency: frequency,
                    configuredFrequency: configuredFrequency,
                    stagedVoltage: coreVoltage,
                    configuredVoltage: configuredVoltage
                )
            }
            if !compactAdvanced {
                Text("Frequency and core voltage are board-wide. Only the dials you move are sent, and nothing is sent while you drag.")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tuningSession.advancedControlsSection")
    }

    private var frequencyDial: MinerTuningDial {
        MinerTuningDial(
            title: "Frequency",
            unit: "MHz",
            setpoint: frequencyBinding,
            range: controlRange,
            liveValue: actualFrequency,
            configuredValue: configuredFrequency,
            referenceMaximum: referenceMaximum,
            isBeyondReference: isBeyondReference,
            isEnabled: setpoints.frequency != nil,
            referenceOptions: reference?.frequencyOptions ?? [],
            step: 1,
            coarseStep: 10,
            accessibilityPrefix: "tuningSession.master",
            valueIdentifier: "tuningSession.frequencyValue",
            compact: compactAdvanced
        )
    }

    private var measuredVoltageCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Core voltage")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("tuningSession.voltage.title")
            Text(measuredVoltage.map { "Live \(formattedVoltage($0))" } ?? "Not reported")
                .fleetFont(.title3, weight: .semibold)
                .monospacedDigit()
                .foregroundStyle(measuredVoltage == nil ? FleetTheme.secondary : FleetTheme.positive)
                .accessibilityIdentifier("tuningSession.voltage.live")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 18)
    }

    func asicSection(proxy: ScrollViewProxy) -> some View {
        MinerTuningASICRail(
            proxy: proxy,
            chipCount: chipCount, coreReadings: coreReadings,
            frequency: setpoints.frequency,
            stagedVoltage: setpoints.coreVoltage,
            referenceMaximum: referenceMaximum,
            isAnyBeyondReference: isAnyBeyondReference
        )
    }

    var liveContextCard: some View {
        MinerTuningLiveContextCard(
            configuredFrequency: formattedFrequency(configuredFrequency), measuredFrequency: formattedFrequency(actualFrequency),
            configuredVoltage: formattedVoltage(configuredVoltage), measuredVoltage: formattedVoltage(measuredVoltage),
            asicErrors: hardwareErrorText, isChecking: store.capabilities.checking.contains(device.id)
        )
    }

    private var hardwareErrorText: String {
        guard let info else { return "Not reported" }
        return MinerShareSummary(info: info).firmwareErrorPercentageDisplay ?? "Not reported"
    }
    #endif
}
