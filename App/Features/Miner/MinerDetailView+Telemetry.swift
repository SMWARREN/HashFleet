#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
import HashFleetCore

extension MinerDetailView {
    func desktopReadingCards(_ info: MinerInfo, columns: Int) -> some View {
        DesktopOverviewAxis(stacked: columns < 2, rowSpacing: 10, stackSpacing: 10) {
            desktopBestShares(info, paired: columns >= 2)
            desktopDeviceReadings(info)
        }
    }

    private func desktopBestShares(_ info: MinerInfo, paired: Bool) -> some View {
        let best = MiningDifficultyFormat.short(info.raw["bestDiff"])
        let session = MiningDifficultyFormat.short(info.raw["bestSessionDiff"])
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                FleetOverviewSecondarySymbol(name: "trophy.fill")
                    .stroke(FleetTheme.accent, style: .init(width: 1.4))
                    .frame(width: 14, height: 14).desktopDecorativeArtwork()
                Text("BEST SHARES").desktopTextAccessibility(id: "detail.bestShare.heading", isHeading: true)
                    .fleetFont(.caption2, weight: .medium, design: .monospaced).foregroundColor(FleetTheme.accent)
                Spacer(minLength: 4)
                Text(store.isDemo ? "Demo sample" : "Reported by miner").fleetFont(.caption2)
                    .foregroundColor(FleetTheme.secondary)
            }
            HStack(spacing: 12) {
                desktopShareReading("Best", value: best, id: "detail.bestShare.ever")
                Rectangle().fill(FleetTheme.separator).frame(width: 1, height: 34).desktopDecorativeArtwork()
                desktopShareReading("Best this session", value: session, id: "detail.bestShare.session")
            }
            Text("A higher difficulty share is a stronger share, not a mined block.")
                .fleetFont(.caption2).foregroundColor(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: paired ? .infinity : nil, alignment: .leading)
        .fleetCard(padding: 10, border: FleetTheme.comparisonBorder.opacity(0.25), borderWidth: 0.5)
    }

    private func desktopShareReading(_ title: String, value: String?, id: String) -> some View {
        let display = value ?? "Not reported"
        return VStack(alignment: .leading, spacing: 1) {
            Text(title).desktopDecorativeText().fleetFont(.caption).foregroundColor(FleetTheme.secondary)
            Text(display).desktopTextAccessibility(id: id, spokenText: "\(title), \(display)")
                .fleetFont(.title3, weight: .bold).foregroundColor(FleetTheme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func desktopDeviceReadings(_ info: MinerInfo) -> some View {
        let model = MinerDiagnosticsModel(info: info)
        let thermal = model.thermal, electrical = model.electrical
        let family = info.raw["firmwareFamily"]?.stringValue ?? device.firmwareFamily
        let isCanaan = ["canaan", "canaannano3"].contains(family?.lowercased() ?? "")
        let rows = [
            DesktopDeviceReading("Fan speed", thermal.fan1RPM, "RPM"),
            DesktopDeviceReading("Fan 2 speed", thermal.fan2RPM, "RPM"),
            DesktopDeviceReading("Fan duty", thermal.fanSpeedPercent, "%"),
            DesktopDeviceReading("Voltage regulator", thermal.vrTempCelsius, "°C"),
            DesktopDeviceReading("Temperature 2", thermal.secondaryChipTempCelsius, "°C"),
            DesktopDeviceReading("Target temperature", thermal.targetTempCelsius, "°C"),
            DesktopDeviceReading("Input voltage", electrical.inputVoltageMV.map { $0 / 1_000 }, "V", decimals: 2),
            DesktopDeviceReading(isCanaan ? "Frequency" : "Configured frequency", electrical.configuredFrequencyMHz, "MHz"),
            DesktopDeviceReading("Actual frequency", electrical.actualFrequencyMHz, "MHz"),
            // Canaan's normalized coreVoltage is a measured chip average, not a setpoint.
            DesktopDeviceReading("Configured core voltage", isCanaan ? nil : electrical.configuredCoreVoltageMV, "mV"),
            DesktopDeviceReading("Actual core voltage", electrical.actualCoreVoltageMV ?? (isCanaan ? electrical.configuredCoreVoltageMV : nil), "mV"),
            DesktopDeviceReading("Efficiency", electrical.efficiencyJoulesPerTerahash, "J/TH", decimals: 1),
            DesktopDeviceReading("Wi-Fi signal", model.system.wifiRSSI, "dBm"),
            DesktopDeviceReading(device.kind == .xmrig ? "XMRig version" : "Firmware version", model.system.firmwareVersion)
        ].compactMap { $0 }
        return VStack(alignment: .leading, spacing: 6) {
            Text("Device readings").desktopTextAccessibility(id: "detail.deviceReadings.heading", isHeading: true)
                .fleetFont(.subheadline, weight: .semibold)
            if rows.isEmpty {
                Text("No device readings reported.").fleetFont(.caption).foregroundColor(FleetTheme.secondary)
            }
            ForEach(rows, id: \.title) { row in
                HStack(alignment: .top, spacing: 8) {
                    Text(row.title).desktopDecorativeText()
                    Spacer(minLength: 4)
                    Text(row.value).desktopTextAccessibility(id: "detail.previewReading.\(row.title)",
                                                            spokenText: "\(row.title), \(row.value)")
                        .multilineTextAlignment(.trailing)
                }.fleetFont(.caption)
            }
        }
        .foregroundColor(FleetTheme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 10, borderWidth: 0, cornerRadius: 16)
    }

    func firmwareTelemetryView(_ info: MinerInfo) -> some View {
        let snapshot = store.snapshot(for: device.id)
        let observedAt = snapshot?.completeSnapshotAt ?? snapshot?.updatedAt
        return VStack(alignment: .leading, spacing: 8) {
            Text("Firmware telemetry").fleetFont(.headline)
                .fleetOverviewID("detail.firmwareTelemetry.heading", heading: true)
            if let onOpenFirmwareTelemetry {
                Button("Open firmware telemetry", action: onOpenFirmwareTelemetry)
                    .desktopSidebarControl("Open firmware telemetry", id: "detail.firmwareTelemetry.open")
            }
            FirmwareTelemetryView(
                info: info, observedAt: observedAt, minerIdentity: device.id.uuidString,
                isCached: snapshot?.isCached ?? true, error: snapshot?.error,
                isReconnecting: snapshot?.isReconnecting ?? true,
                freshness: MinerSnapshotFreshness(updatedAt: observedAt)
            )
        }
    }
}

private struct DesktopDeviceReading {
    let title: String
    let value: String

    init?(_ title: String, _ value: String?) {
        guard let value else { return nil }
        self.title = title
        self.value = value
    }

    init?(_ title: String, _ value: Double?, _ unit: String, decimals: Int = 0) {
        self.init(title, value.map { FleetFormat.measurement($0, unit: unit, decimals: decimals) })
    }
}
#else
import HashFleetCore
import SwiftUI

extension MinerDetailView {
    /// Supplies actual sample time and snapshot provenance so retained/error states never append history.
    func firmwareTelemetryView(_ info: MinerInfo) -> some View {
        let observedAt = snapshot?.completeSnapshotAt ?? snapshot?.updatedAt
        return FirmwareTelemetryView(
            info: info,
            observedAt: observedAt,
            minerIdentity: currentDevice.id.uuidString,
            isCached: snapshot?.isCached ?? true,
            error: snapshot?.error,
            isReconnecting: snapshot?.isReconnecting ?? true,
            freshness: MinerSnapshotFreshness(updatedAt: observedAt)
        )
    }

    /// Builds the detail telemetry sections from the same current MinerInfo sample.
    @ViewBuilder
    func telemetrySections(_ info: MinerInfo) -> some View {
        if usesNumberFirstDetail {
            numberFirstTelemetry(info)
        } else if isXMRig {
            hashrateHero(info)
            minerHistoryCard
            bestShares(info)
            xmrigControlLink
            identity(info)
        } else if dashboardMode == .essentials {
            #if os(macOS)
            if FleetLayout.isMac && usesWideDetail {
                desktopEssentialsTelemetrySections(info)
            } else {
                essentialsTelemetrySections(info)
            }
            #else
            essentialsTelemetrySections(info)
            #endif
        } else {
        let diagnostics = MinerDiagnosticsModel(info: info)
        if FleetLayout.isMac && usesWideDetail {
            desktopTelemetrySections(info, diagnostics: diagnostics)
        } else if usesWideDetail {
            // Wide windows: readings on the left, controls and secondary cards on the right, so
            // the whole miner fits without long scrolling. Order within each column is unchanged.
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    primaryMinerReadings(info)
                    firmwareTelemetryView(info)
                    bestShares(info)
                    MinerDetailSection { metrics(info, diagnostics: diagnostics) }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                VStack(alignment: .leading, spacing: 14) {
                    controlMinerCard
                    identity(info)
                    poolsSection
                    MinerDiagnosticsView(model: diagnostics)
                    // Keep the shorter side useful instead of leaving a tall empty desktop column.
                    // On compact layouts these links retain their original position below telemetry.
                    controls
                        .fleetStaggeredEntrance(index: 6, reduceMotion: reduceMotion)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        } else {
            primaryMinerReadings(info)
            firmwareTelemetryView(info)
            bestShares(info)
            controlMinerCard
            identity(info)
            MinerDetailSection { metrics(info, diagnostics: diagnostics) }
            poolsSection
            MinerDiagnosticsView(model: diagnostics)
        }
        }
    }

    func primaryMinerReadings(_ info: MinerInfo, compact: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            hashrateHero(info, compact: compact)
            heroConditions(info, compact: compact)
            minerHistoryCard
        }
    }

    func essentialsTelemetrySections(_ info: MinerInfo) -> some View {
        let availability = NumberFirstPreview.minerAvailability(info, device: device, store: store)
        let usesEssentialsPools = !store.isDemo && dashboardMode == .essentials
        let showsSettings = availability.showsSettingsHub(in: dashboardMode, usesEssentialsPools: usesEssentialsPools)
        let hasBestShares = MiningDifficultyFormat.parse(info.raw["bestDiff"]) != nil
            || MiningDifficultyFormat.parse(info.raw["bestSessionDiff"]) != nil
        // Never put the history behind a disclosure or in a secondary column.
        return VStack(alignment: .leading, spacing: 10) {
            primaryMinerReadings(info, compact: true)
            if availability.cooling || availability.tuning || !availability.quickActions.isEmpty || showsSettings {
                numberFirstControls(availability, showsSettings: showsSettings)
            }
            if hasBestShares {
                bestShares(info, compact: true)
            }
            AnyView(essentialsAPITools)
            DisclosureGroup(isExpanded: $showsSecondaryReadings) {
                VStack(alignment: .leading, spacing: 14) {
                    firmwareTelemetryView(info)
                    if !isXMRig { uptimeHeatmap }
                    identity(info)
                    metrics(info, diagnostics: MinerDiagnosticsModel(info: info))
                    poolsSection
                }
                .padding(.top, 8)
            } label: {
                Text("More miner readings")
                    .fleetFont(.headline)
                    .foregroundStyle(FleetTheme.ink)
                    .frame(minHeight: 44)
            }
            .fleetCard(padding: 10, cornerRadius: 16)
            fleetManagementControls.buttonStyle(.plain)
        }
    }

    #if os(macOS)
    func desktopEssentialsTelemetrySections(_ info: MinerInfo) -> some View {
        let availability = NumberFirstPreview.minerAvailability(info, device: device, store: store)
        let usesEssentialsPools = !store.isDemo && dashboardMode == .essentials
        let showsSettings = availability.showsSettingsHub(in: dashboardMode, usesEssentialsPools: usesEssentialsPools)
        let hasBestShares = MiningDifficultyFormat.parse(info.raw["bestDiff"]) != nil
            || MiningDifficultyFormat.parse(info.raw["bestSessionDiff"]) != nil
        return VStack(alignment: .leading, spacing: 12) {
            primaryMinerReadings(info, compact: true)
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 12) {
                    if availability.cooling || availability.tuning || !availability.quickActions.isEmpty || showsSettings {
                        numberFirstControls(availability, showsSettings: showsSettings)
                    }
                    if hasBestShares {
                        bestShares(info, compact: true)
                    }
                    essentialsAPITools
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                VStack(alignment: .leading, spacing: 12) {
                    DisclosureGroup(isExpanded: $showsSecondaryReadings) {
                        VStack(alignment: .leading, spacing: 12) {
                            firmwareTelemetryView(info)
                            uptimeHeatmap
                            identity(info)
                            metrics(info, diagnostics: MinerDiagnosticsModel(info: info))
                            poolsSection
                        }
                        .padding(.top, 8)
                    } label: {
                        Text("More miner readings")
                            .fleetFont(.headline)
                            .foregroundStyle(FleetTheme.ink)
                            .frame(minHeight: 44)
                    }
                    .fleetCard(padding: 10, cornerRadius: 16)
                    fleetManagementControls.buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
    }
    #endif
}
#endif
