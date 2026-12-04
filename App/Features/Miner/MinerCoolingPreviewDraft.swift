import SwiftUI
import HashFleetCore
#if os(iOS)
import UIKit
#endif

/// Validated configuration, not sensor data. A missing field never becomes an editable default.
struct MinerCoolingPreviewDraft: Equatable {
    enum Field: String {
        case target = "temptarget"
        case manual = "manualFanSpeed"
        case minimum = "minFanSpeed"

        var bounds: ClosedRange<Int> {
            switch self {
            case .target: MinerTuningDraft.coolingTargetBounds
            case .manual: MinerTuningDraft.manualFanSpeedBounds
            case .minimum: MinerTuningDraft.minimumFanSpeedBounds
            }
        }

        var title: String {
            switch self {
            case .target: "Temperature target"
            case .manual: "Manual fan speed"
            case .minimum: "Minimum fan speed"
            }
        }

        var suffix: String { self == .target ? "°C" : "%" }
        var spokenUnit: String { self == .target ? "degrees Celsius" : "percent" }
    }

    private(set) var automatic: Bool?
    private var values: [Field: Int] = [:]
    /// False when the firmware does not report its fan mode (Canaan Avalon: `FanR` is the live duty
    /// and `fan-spd,-1` selects automatic, Avalon_Nano3s driver-avalon.c:1940). The user then picks
    /// a mode explicitly and the manual speed is only a starting point, not a configured value.
    private(set) var reportsMode = true
    /// Lowest manual duty the firmware accepts (Avalon `fan-spd` 15-100).
    private(set) var manualMinimum = 0
    /// Wire value for automatic mode. NerdQAxe / BS-1 PID (the mode that follows the target) is 2.
    private(set) var automaticValue: Int64 = 1
    /// False for firmware that supports automatic fan mode without a temperature target.
    private(set) var requiresAutoTarget = true

    init(info: MinerInfo?) {
        let raw = info?.raw ?? [:]
        let family = (raw["firmwareFamily"]?.stringValue ?? "").lowercased()
        manualMinimum = MinerDriverCapabilities.forFamily(family.isEmpty ? nil : family, info: info).fanMinPct
        if ["nerdqaxe", "nerdoctaxe", "bitfortun"].contains(family) { automaticValue = 2 }
        if family == "thoros" || family == "nmaxe" { requiresAutoTarget = false }
        if family == "canaan" {
            reportsMode = false
            if let duty = raw["fanspeed"]?.doubleValue, duty.isFinite {
                values[.manual] = min(100, max(manualMinimum, Int(duty.rounded())))
            }
            return
        }
        automatic = Self.automaticMode(raw["autofanspeed"])
        let reported: [Field: JSONValue] = [
            // NerdQAxe / Bitfortun BS-1 name the PID target `pidTargetTemp` and report -1 without PID.
            .target: raw["temptarget"] ?? raw["pidTargetTemp"],
            .manual: raw["manualFanSpeed"],
            .minimum: raw["minFanSpeed"]
        ].compactMapValues { $0 }
        for (field, value) in reported {
            if let number = value.doubleValue, let value = Int(exactly: number), field.bounds.contains(value) {
                values[field] = value
            }
        }
    }

    /// AxeOS sends 0/1 or a bool. NerdQAxe and BS-1 use 0 manual, 1 classic curve, 2 PID
    /// (nvs_config.h CONFIG_AUTO_FAN_SPEED_VALUE), so any non-zero mode is automatic.
    static func automaticMode(_ value: JSONValue?) -> Bool? {
        if let flag = value?.boolValue { return flag }
        guard let number = value?.doubleValue, number.isFinite, number >= 0 else { return nil }
        return number != 0
    }

    /// The miner reports enough to show at least one usable fan mode.
    var hasControls: Bool {
        supportsMode(automatic: true) || supportsMode(automatic: false)
    }

    subscript(field: Field) -> Int? { values[field] }

    static func == (lhs: Self, rhs: Self) -> Bool {
        guard lhs.reportsMode == rhs.reportsMode, lhs.automatic == rhs.automatic else { return false }
        if lhs.reportsMode { return lhs.values == rhs.values }
        // Live duty is used to seed a choice. Only its availability changes which modes are usable.
        return lhs.supportsMode(automatic: false) == rhs.supportsMode(automatic: false)
    }

    var activeFields: [Field] {
        switch automatic {
        case true?: reportsMode ? [.target, .minimum] : []
        case false?: [.manual]
        case nil: []
        }
    }

    func supportsMode(automatic: Bool) -> Bool {
        if !reportsMode { return automatic || self[.manual] != nil }
        guard self.automatic != nil else { return false }
        if automatic { return !requiresAutoTarget || self[.target] != nil }
        return self[.manual] != nil
    }

    mutating func select(automatic: Bool) {
        if supportsMode(automatic: automatic) { self.automatic = automatic }
    }

    func adjusted(_ field: Field, increasing: Bool) -> Int? {
        guard activeFields.contains(field), let current = self[field] else { return nil }
        let next = current + (increasing ? 1 : -1)
        let lower = field == .manual ? max(field.bounds.lowerBound, manualMinimum) : field.bounds.lowerBound
        return (lower...field.bounds.upperBound).contains(next) ? next : nil
    }

    mutating func adjust(_ field: Field, increasing: Bool) {
        if let next = adjusted(field, increasing: increasing) { values[field] = next }
    }

    /// Copy only changed, active settings. A mode switch includes its reported active setpoint.
    func changes(from applied: Self) -> [String: JSONValue] {
        guard let automatic, supportsMode(automatic: automatic) else { return [:] }
        var changes: [String: JSONValue] = [:]
        let modeChanged = automatic != applied.automatic
        if modeChanged { changes["autofanspeed"] = .integer(automatic ? automaticValue : 0) }
        for field in activeFields {
            if let value = self[field], value != applied[field] || (modeChanged && field != .minimum) {
                changes[field.rawValue] = .integer(Int64(value))
            }
        }
        return changes
    }

    func applying(_ changes: [String: JSONValue]) -> Self {
        var applied = self
        if let mode = changes["autofanspeed"]?.boolValue { applied.select(automatic: mode) }
        for field in applied.activeFields {
            if let value = changes[field.rawValue]?.intValue, field.bounds.contains(value), self[field] != nil {
                applied.values[field] = value
            }
        }
        return applied
    }

    /// Unlike the offline fixture, a live mode change does not rewrite its unchanged setpoint.
    /// Use the same field validators as the standard Cooling page before selecting the changed keys.
    func liveChanges(from baseline: Self) throws -> [String: JSONValue] {
        if !reportsMode {
            // Nothing is known about the current mode, so a chosen mode is always a change.
            switch automatic {
            case true?: return ["autofanspeed": .integer(1)]
            case false?:
                guard let speed = self[.manual] else { return [:] }
                return ["autofanspeed": .integer(0), Field.manual.rawValue: .integer(Int64(speed))]
            case nil: return [:]
            }
        }
        guard let automatic, baseline.supportsMode(automatic: automatic), supportsMode(automatic: automatic) else {
            throw MinerToolError.message("Cooling configuration is unavailable. Refresh the miner first.")
        }
        if automatic && !requiresAutoTarget && self[.target] == nil {
            return automatic != baseline.automatic ? ["autofanspeed": .integer(automaticValue)] : [:]
        }
        var validated = try MinerTuningDraft.coolingPayload(
            automatic: automatic, manualSpeed: self[.manual].map(String.init) ?? "",
            target: self[.target].map(String.init) ?? ""
        ).objectValue ?? [:]
        if automatic, let minimum = self[.minimum], minimum != baseline[.minimum] {
            validated[Field.minimum.rawValue] = try MinerTuningDraft.minimumFanSpeedPayload(String(minimum))
                .objectValue?[Field.minimum.rawValue]
        }
        return validated.compactMapValues { $0 }.filter { key, _ in
            if key == "autofanspeed" { return automatic != baseline.automatic }
            guard let field = Field(rawValue: key) else { return false }
            return baseline[field] != nil && self[field] != baseline[field]
        }.merging(automatic && automatic != baseline.automatic
                  ? ["autofanspeed": .integer(automaticValue)] : [:]) { _, new in new }
    }
}

/// The demo has no send closure. Only the separate live phone route supplies a destination.
