import Foundation
import HashFleetCore
import FoundationNetworking
import Dispatch

// Keep raw firmware payloads, pool credentials and identifiers out of view state.
private struct Reading: Encodable {
    let name: String?
    let rate: Double?
    let watts: Double?
    let metrics: [String: String]
    let trend: [Double]
    let temp, vrTemp, fan, uptime: Double?
    let accepted, rejected, blocks: Int?
    let best: String?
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
        // Reuse the original recognizer and unit conversion. Transport is supplied bytes only.
        let box = SummaryResult()
        Task.detached {
            defer { box.done.signal() }
            let device = MinerDevice(name: "CPU", address: "cpu.invalid", kind: .xmrig)
            let client = XMRigAPIClient(fixtureDevice: device) { req in
                guard let url = req.url, req.httpMethod == "GET", url.path == "/2/summary",
                      let ok = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
                else { throw MinerAPIError.invalidResponse }
                return (input, ok)
            }
            if let result = try? await client.summary() {
                box.value = try? JSONEncoder().encode(Reading(result))
            }
        }
        guard box.done.wait(timeout: .now() + 3) == .success else { return nil }
        return box.value
    }
}

// Written once before signal and only read after a successful wait on the Android worker thread.
private final class SummaryResult: @unchecked Sendable {
    let done = DispatchSemaphore(value: 0)
    var value: Data?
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
