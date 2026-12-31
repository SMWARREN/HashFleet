import Foundation
import HashFleetCore
// iOS simulator-only previews are not active in the Android demo.
enum NumberFirstPreview {
    static let minerDetail = false
    static let cooling = false
    static let tuning = false
    static let settingsHub = false
    static let sampleFirmwareVersion = "v0.0.1"
}

// Keep raw firmware payloads, pool credentials and identifiers out of view state.
private struct Reading: Encodable {
    let name: String?
    let rate: Double?
    let watts: Double?
    let metrics: [String: String]
    let sections: [DiagnosticSection]
    let trend: [Double]
    let temp, vrTemp, fan, uptime: Double?
    let accepted, rejected, blocks: Int?
    let best, sessionBest: String?
    let firmware, model: String?

    init(_ info: MinerInfo, demoName: String? = nil, history: [HashratePoint] = []) {
        name = demoName
        func sensor(_ key: String) -> Double? {
            FleetFormat.sensor(info, keys: key).flatMap { $0 > 0 && $0 <= 200 ? $0 : nil }
        }
        func nonnegative(_ key: String) -> Int? { info[key]?.intValue.flatMap { $0 >= 0 ? $0 : nil } }
        uptime = FleetFormat.sensor(info, keys: "uptimeSeconds")
        temp = sensor("temp")
        vrTemp = sensor("vrTemp")
        fan = FleetFormat.sensor(info, keys: "fanrpm", "fanRpm")
        accepted = nonnegative("sharesAccepted")
        rejected = nonnegative("sharesRejected")
        blocks = nonnegative("blockFound")
        best = info.bestDiff.isEmpty ? nil : String(info.bestDiff.prefix(32))
        sessionBest = MiningDifficultyFormat.short(info["bestSessionDiff"]?.doubleValue)
        firmware = info.version.isEmpty ? nil : String(info.version.prefix(60))
        model = info.asicModel.isEmpty ? nil : String(info.asicModel.prefix(40))
        trend = history.map(\.value)
        rate = FleetFormat.sensor(info, keys: "hashRate", "hashrate")
        watts = FleetFormat.sensor(info, keys: "power")
        func measure(_ key: String, _ unit: String, decimals: Int = 0) -> String {
            let sensor = FleetFormat.sensor(info, keys: key)
            return FleetFormat.measurement(sensor, unit: unit, decimals: decimals)
        }
        func temperature(_ key: String) -> String {
            let value = FleetFormat.sensor(info, keys: key).flatMap { $0 > 0 && $0 <= 200 ? $0 : nil }
            return FleetFormat.measurement(value, unit: "°C")
        }
        func count(_ key: String) -> String {
            guard let value = info[key]?.intValue, value >= 0 else { return "Not reported" }
            return FleetFormat.integer(value)
        }
        metrics = [
            "Hashrate": rate.map { FleetFormat.hashrateWithUnit($0) } ?? "Not reported",
            "Power": measure("power", "W", decimals: 1),
            "ASIC": temperature("temp"), "Regulator": temperature("vrTemp"),
            "Efficiency": FleetFormat.measurement(info.efficiencyJoulesPerTerahash, unit: "J/TH", decimals: 1),
            "Fan": FleetFormat.measurement(FleetFormat.sensor(info, keys: "fanrpm", "fanRpm"), unit: "RPM"),
            "Frequency": measure("frequency", "MHz"), "Uptime": measure("uptimeSeconds", "s"),
            "Accepted": count("sharesAccepted"), "Rejected": count("sharesRejected"),
            "Mining paused": info["miningPaused"]?.boolValue.map { $0 ? "Yes" : "No" } ?? "Not reported"
        ]
        sections = AndroidDiagnostics.sections(for: info)
    }
}

/// Mac diagnostic rows for electrical, thermal and performance. Labels, units and the
/// missing-versus-zero policy come from the pinned MinerDiagnosticsModel. Secrets stay out.
struct DiagnosticRow: Encodable {
    let label: String
    let value: String
}

struct DiagnosticSection: Encodable {
    let title: String
    let rows: [DiagnosticRow]
    let notes: [String]
}

enum AndroidDiagnostics {
    static func sections(for info: MinerInfo) -> [DiagnosticSection] {
        let model = MinerDiagnosticsModel(info: info)
        return [
            electrical(model.electrical),
            thermal(model.thermal),
            performance(model),
            pool(model.pool),
            system(model.system)
        ]
    }

    private static func electrical(_ clocks: MinerDiagnosticsModel.ElectricalAndClocks) -> DiagnosticSection {
        DiagnosticSection(
            title: "Electrical & clocks",
            rows: [
                row("Frequency (configured)", MinerDiagnosticsModel.formatFrequency(clocks.configuredFrequencyMHz)),
                row("Frequency (measured)", MinerDiagnosticsModel.formatFrequency(clocks.actualFrequencyMHz)),
                row("Core voltage (configured)", MinerDiagnosticsModel.formatMillivolts(clocks.configuredCoreVoltageMV)),
                row("Core voltage (measured)", MinerDiagnosticsModel.formatMillivolts(clocks.actualCoreVoltageMV)),
                row("Board input voltage", MinerDiagnosticsModel.formatMillivolts(clocks.inputVoltageMV)),
                row("Nominal board voltage", MinerDiagnosticsModel.formatVolts(clocks.nominalVoltageV)),
                row("Regulator current (DC)", MinerDiagnosticsModel.formatMilliamps(clocks.currentMilliamps)),
                row("Power draw", MinerDiagnosticsModel.formatWatts(clocks.powerWatts)),
                row("Est. daily energy", MinerDiagnosticsModel.formatEnergyKWhPerDay(clocks.dailyEnergyEstimateKWh)),
                row(
                    "Reported efficiency",
                    clocks.efficiencyJoulesPerTerahash.map {
                        "\($0.formatted(.number.precision(.fractionLength(1)))) J/TH"
                    } ?? "Not reported"
                )
            ],
            notes: [
                MinerDiagnosticsModel.ElectricalAndClocks.energyEstimateDisclaimer,
                MinerDiagnosticsModel.ElectricalAndClocks.mainsCurrentDisclaimer
            ]
        )
    }

    private static func thermal(_ cooling: MinerDiagnosticsModel.ThermalAndCooling) -> DiagnosticSection {
        var rows = [
            row("Primary chip temp", MinerDiagnosticsModel.formatTemperature(cooling.primaryChipTempCelsius)),
            row(
                "Secondary chip temp",
                cooling.isSecondaryTempAvailable
                    ? MinerDiagnosticsModel.formatTemperature(cooling.secondaryChipTempCelsius)
                    : "Not reported / unavailable"
            ),
            row(
                "VR / regulator temp",
                cooling.isVRTempAvailable
                    ? MinerDiagnosticsModel.formatTemperature(cooling.vrTempCelsius)
                    : "Not reported / unavailable"
            ),
            row("Fan speed (control)", MinerDiagnosticsModel.formatPercentage(cooling.fanSpeedPercent, decimals: 0)),
            row("Primary fan speed", MinerDiagnosticsModel.formatFanRPM(cooling.fan1RPM)),
            row(
                "Secondary fan speed",
                cooling.isFan2Available
                    ? MinerDiagnosticsModel.formatFanRPM(cooling.fan2RPM)
                    : "Not reported / unavailable"
            )
        ]
        if let target = cooling.targetTempCelsius {
            rows.append(row("Target temperature", MinerDiagnosticsModel.formatTemperature(target)))
        }
        if let minFan = cooling.minFanSpeedPercent {
            rows.append(row("Minimum fan speed", MinerDiagnosticsModel.formatPercentage(minFan, decimals: 0)))
        }
        return DiagnosticSection(title: "Thermal & cooling", rows: rows, notes: [])
    }

    private static func performance(_ model: MinerDiagnosticsModel) -> DiagnosticSection {
        let hashrate = model.hashrate
        var rows = [
            row("Hashrate (current)", MinerDiagnosticsModel.formatHashrate(hashrate.currentHashrateGHs)),
            row("Hashrate (1m avg)", MinerDiagnosticsModel.formatHashrate(hashrate.hashrate1mGHs)),
            row("Hashrate (10m avg)", MinerDiagnosticsModel.formatHashrate(hashrate.hashrate10mGHs)),
            row("Hashrate (1h avg)", MinerDiagnosticsModel.formatHashrate(hashrate.hashrate1hGHs))
        ]
        if let trend = model.hashrateTrend {
            rows.append(row("Recent trend", trend.title))
        }
        rows += [
            row("Expected hashrate", MinerDiagnosticsModel.formatHashrate(hashrate.expectedHashrateGHs)),
            row("ASIC error rate", MinerDiagnosticsModel.formatPercentage(hashrate.asicErrorPercentage)),
            row("Rejected share rate", MinerDiagnosticsModel.formatPercentage(hashrate.rejectedSharePercentage)),
            row("Shares accepted", hashrate.sharesAccepted.map { "\($0.formatted())" } ?? "Not reported"),
            row("Shares rejected", hashrate.sharesRejected.map { "\($0.formatted())" } ?? "Not reported"),
            row("Shares pending (SV2)", hashrate.sharesPending.map { "\($0.formatted())" } ?? "0 (SV1 or synced)")
        ]
        return DiagnosticSection(title: "Hashrate & performance", rows: rows, notes: model.attentionNotes)
    }

    /// Timing, difficulty and fallback status only. URLs, hosts, users and passwords stay out.
    private static func pool(_ connection: MinerDiagnosticsModel.PoolAndConnection) -> DiagnosticSection {
        var rows = [
            row(
                "Using fallback",
                connection.isUsingFallback.map { $0 ? "Yes" : "No" } ?? "Not reported"
            ),
            row(
                "Pool response time",
                connection.responseTimeMs.map {
                    "\($0.formatted(.number.precision(.fractionLength(0...1)))) ms"
                } ?? "Not reported"
            ),
            row("Pool difficulty", MiningDifficultyFormat.short(connection.poolDifficulty) ?? "Not reported")
        ]
        if let batch = connection.responseShareBatch {
            rows.append(row("Response share batch", "\(batch)"))
        }
        if let primaryPort = connection.primaryPort {
            rows.append(row("Primary port", "\(primaryPort)"))
        }
        if let fallbackPort = connection.fallbackPort {
            rows.append(row("Fallback port", "\(fallbackPort)"))
        }
        if let primaryProtocol = protocolLabel(connection.primaryProtocol) {
            rows.append(row("Primary protocol", primaryProtocol))
        }
        if let fallbackProtocol = protocolLabel(connection.fallbackProtocol) {
            rows.append(row("Fallback protocol", fallbackProtocol))
        }
        if let primaryTLS = connection.primaryTLS {
            rows.append(row("Primary TLS", primaryTLS ? "Enabled" : "Disabled"))
        }
        if let fallbackTLS = connection.fallbackTLS {
            rows.append(row("Fallback TLS", fallbackTLS ? "Enabled" : "Disabled"))
        }
        if let family = connection.poolConnectionInfo {
            rows.append(row("Address family", family))
        }
        return DiagnosticSection(title: "Pool & connection", rows: rows, notes: [])
    }

    /// Firmware facts that are not a network name or hardware address. SSID and MAC stay out.
    private static func system(_ firmware: MinerDiagnosticsModel.SystemAndFirmware) -> DiagnosticSection {
        var rows = [
            row("Session uptime", MinerDiagnosticsModel.formatDuration(firmware.sessionUptimeSeconds)),
            row("Total uptime", MinerDiagnosticsModel.formatDuration(firmware.totalUptimeSeconds)),
            row("Free heap", MinerDiagnosticsModel.formatHeapBytes(firmware.freeHeapBytes))
        ]
        if let cpu = firmware.cpuUsagePercent {
            rows.append(row("CPU usage", MinerDiagnosticsModel.formatPercentage(cpu, decimals: 1)))
        }
        if let reset = boundedLabel(firmware.resetReason) {
            rows.append(row("Last reset reason", reset))
        }
        if let partition = boundedLabel(firmware.runningPartition) {
            rows.append(row("Running partition", partition))
        }
        if let version = boundedLabel(firmware.firmwareVersion) ?? (firmware.firmwareVersion == "Demo fixture" ? "Demo fixture" : nil) {
            rows.append(row("Firmware version", version))
        }
        if let axeOS = boundedLabel(firmware.axeOSVersion) {
            rows.append(row("AxeOS version", axeOS))
        }
        if let board = boundedLabel(firmware.boardVersion) {
            rows.append(row("Board version", board))
        }
        if let rssi = firmware.wifiRSSI, rssi.isFinite, rssi >= -120, rssi <= 0 {
            rows.append(row("Wi-Fi signal", "\(rssi.formatted(.number.precision(.fractionLength(0)))) dBm"))
        }
        return DiagnosticSection(title: "System & firmware", rows: rows, notes: [])
    }

    private static func protocolLabel(_ value: String?) -> String? {
        guard let label = value?.uppercased(), ["SV1", "SV2"].contains(label) else { return nil }
        return label
    }

    /// Limit firmware labels and omit network addresses.
    private static func boundedLabel(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 32, trimmed.unicodeScalars.allSatisfy({ scalar in
            CharacterSet.alphanumerics.contains(scalar) || scalar == "-" || scalar == "." || scalar == "_"
        }) else { return nil }
        let lower = trimmed.lowercased()
        if lower.contains("password") || lower.contains("secret") { return nil }
        if trimmed.contains(".") && !trimmed.hasPrefix("v") && trimmed.first?.isNumber != true { return nil }
        if trimmed.split(separator: ".").count == 4 && trimmed.split(separator: ".").allSatisfy({ UInt8($0) != nil }) {
            return nil
        }
        return trimmed
    }

    private static func row(_ label: String, _ value: String) -> DiagnosticRow {
        DiagnosticRow(label: label, value: value)
    }
}

private struct Sample: Decodable {
    let rate: Double?
    let watts: Double?
}

enum AndroidFleet {
    static func response(_ operation: Int32, _ input: Data) throws -> Data? {
        let encoder = JSONEncoder()
        switch operation {
        case 13...24: return try PublicReadings.response(operation, data: input)
        case 0:
            let devices = DemoFleet.devices
            let snapshots = DemoFleet.snapshots(for: devices)
            let readings: [Reading] = devices.compactMap { device in
                guard let snapshot = snapshots[device.id], let info = snapshot.info else { return nil }
                return Reading(info, demoName: device.name, history: snapshot.history)
            }
            return try encoder.encode(readings)
        case 1:
            let info = try MinerAPIClient.decodeInfoResponse(input)
            return try encoder.encode(Reading(info))
        case 2: return try validatedInfoURL(input)
        case 3: return try fleetSummary(input, encoder: encoder)
        case 4:
            let steps = input.first == 1 ? FleetGuidedDemoStep.essentials : FleetGuidedDemoStep.all
            return try encoder.encode(steps.map { ["title": $0.title, "id": $0.id, "screen": $0.screen.rawValue] })
        case 5: return try soloOdds(input, encoder: encoder)
        case 6...12: return try minerResponse(operation, input, encoder: encoder)
        default: return nil
        }
    }

    private static func minerResponse(_ operation: Int32, _ input: Data, encoder: JSONEncoder) throws -> Data? {
        switch operation {
        case 6:
            let entries = try JSONDecoder().decode([MinerScoreboardEntry].self, from: input)
            guard entries.count <= 128 else { return nil }
            return try encoder.encode(entries.sorted { $0.difficulty > $1.difficulty }.map {
                ["difficulty": $0.difficulty, "time": $0.occurredAt.timeIntervalSince1970]
            })
        case 7:
            let json = try JSONDecoder().decode(JSONValue.self, from: input)
            guard MinerShapeValidator.isValidASICShape(json) else { return nil }
            return Data("Verified ASIC configuration".utf8)
        case 8:
            let endpoints: [MinerEndpoint] = [.info, .asic, .scoreboard, .theme, .statistics]
            return try encoder.encode(endpoints.map { ["title": $0.title, "path": $0.path] })
        case 9: return try settingsPayload(input, encoder: encoder)
        case 10:
            return Data(MinerTuningPoolDraft.replacementNotice.utf8)
        case 11:
            let info = try MinerAPIClient.decodeInfoResponse(input)
            guard let raw = info["macAddr"]?.stringValue,
                  let mac = FleetScheduledCheckTarget.normalizedMAC(raw) else { return nil }
            return Data(mac.utf8)
        case 12: return cpuSummary(input)
        default: return nil
        }
    }

    private static func validatedInfoURL(_ input: Data) throws -> Data? {
        // Numeric private LAN only. No DNS, credentials, arbitrary paths or query strings.
        guard let address = String(data: input, encoding: .utf8) else { return nil }
        let device = MinerDevice(name: "", address: address)
        let url = try device.validatedURL()
        guard url.scheme == "http", let host = url.host, MinerDevice.isIPAddress(host),
              !host.hasSuffix("."), !host.contains(":"),
              address == host || url.port.map({ address == "\(host):\($0)" }) == true || address == "\(host):80"
        else { return nil }
        let octets = host.split(separator: ".").compactMap { UInt8($0) }
        guard octets.count == 4, octets[0] == 10 || (octets[0] == 172 && (16...31).contains(octets[1]))
            || (octets[0] == 192 && octets[1] == 168) else { return nil }
        return Data((url.absoluteString + MinerEndpoint.info.path).utf8)
    }

    private static func fleetSummary(_ input: Data, encoder: JSONEncoder) throws -> Data? {
        let samples = try JSONDecoder().decode([Sample].self, from: input)
        let rates = samples.compactMap(\.rate), powers = samples.compactMap(\.watts)
        let rate = rates.reduce(0, +), power = powers.reduce(0, +)
        let complete = !samples.isEmpty && rates.count == samples.count && powers.count == samples.count
        return try encoder.encode([
            "rate": rates.isEmpty ? "No readings" : FleetFormat.hashrateWithUnit(rate),
            "power": FleetFormat.measurement(powers.isEmpty ? nil : power, unit: "W", decimals: 1),
            "efficiency": FleetFormat.measurement(complete && rate > 0 && power > 0 ? power / (rate / 1000) : nil,
                                                  unit: "J/TH", decimals: 1),
            "coverage": "\(rates.count) of \(samples.count) reporting hashrate  ·  \(powers.count) reporting power"
        ])
    }

    private static func soloOdds(_ input: Data, encoder: JSONEncoder) throws -> Data? {
        let values = try JSONDecoder().decode([Double].self, from: input)
        guard values.count == 2 else { return nil }
        let odds = [1, 7, 30, 365].compactMap { days -> Double? in
            SoloMiningMath.estimate(hashrateHPS: values[0] * 1e9, difficulty: values[1],
                                    duration: TimeInterval(days * 86400))?.probabilityAtLeastOne
        }
        guard odds.count == 4 else { return nil }
        return try encoder.encode(odds)
    }

    private static func settingsPayload(_ input: Data, encoder: JSONEncoder) throws -> Data? {
        let fields = try JSONDecoder().decode([String: String].self, from: input)
        guard fields["acknowledged"] == "yes" else { return nil }
        switch fields["kind"] {
        case "cooling":
            guard let target = fields["target"], let value = Int(target), (35...66).contains(value) else { return nil }
            return try encoder.encode(MinerTuningDraft.coolingPayload(automatic: true, manualSpeed: "", target: target))
        case "pool":
            guard let slot = fields["slot"].flatMap(Int.init), let server = fields["server"],
                  let port = fields["port"], let user = fields["user"],
                  server.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 46 || $0 == 45 }),
                  !user.contains(where: { $0.isWhitespace || $0.isNewline }) else { return nil }
            let draft = MinerTuningPoolDraft(slot: slot, server: server, port: port, user: user,
                stratumProtocol: "SV1", replacePassword: false, password: "")
            return try encoder.encode(draft.payload(replacementAcknowledged: true))
        default: return nil
        }
    }

    private static func cpuSummary(_ input: Data) -> Data? {
        guard let info = try? CPUParser.decode(input) else { return nil }
        return try? JSONEncoder().encode(Reading(info))
    }
}

// JNI passes UTF-8 bytes with explicit lengths, not Java modified UTF-8.
@_cdecl("hf_call")
public func call(_ op: Int32, _ bytes: UnsafeRawPointer, _ size: Int32,
                 _ length: UnsafeMutablePointer<Int32>) -> UnsafeMutableRawPointer? {
    guard size >= 0, size <= 1_048_576,
          let data = try? AndroidFleet.response(op, Data(bytes: bytes, count: Int(size))),
          let count = Int32(exactly: data.count), let result = malloc(data.count) else { return nil }
    length.pointee = count
    data.copyBytes(to: result.assumingMemoryBound(to: UInt8.self), count: data.count)
    return result
}
