import Foundation
import HashFleetCore

/// Shared, presentation-only helpers so settings and compatibility use the same vocabulary.
/// Nothing here infers support from a model name.
enum MinerCapabilityPresentation {
    static let notReported = "Not reported"

    /// Returns a count only when firmware reports it or its built-in board version
    /// is in the audited device matrix. Temperature keys and ASIC model strings are
    /// not evidence of chip count: `temp2` is emitted even without a second reading,
    /// and BM1370 boards can have one, two, or six ASICs.
    static func asicCount(info: MinerInfo?) -> Int? {
        if let count = info?.raw["asicCount"]?.intValue, count > 0 {
            return count
        }
        if let reported = text(info?.raw["asicCount"]).flatMap(Int.init), reported > 0 {
            return reported
        }
        guard let board = boardVersion(info: info, asic: nil)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !board.isEmpty else {
            return nil
        }
        return boardASICCounts[board]
    }

    static func asicDescriptor(info: MinerInfo?) -> String? {
        let model = asicModel(info: info, asic: nil)
        return asicCount(info: info).map { "\($0)× \(model ?? "ASIC")" } ?? model
    }

    private static let boardASICCounts: [String: Int] = [
        "2.2": 1, "102": 1,
        "0.11": 1, "201": 1, "202": 1, "203": 1, "204": 1, "205": 1, "207": 1,
        "302": 6, "303": 6,
        "400": 1, "401": 1, "402": 1, "403": 1,
        "600": 1, "601": 1, "602": 1, "603": 1,
        "650": 2, "801": 2, "1300": 6, "1201": 2,
        "701": 6, "702": 6
    ]

    static func asicModel(info: MinerInfo?, asic: JSONValue?) -> String? {
        text(info?.raw["ASICModel"]) ?? text(info?.raw["asicModel"])
            ?? text(asic?["ASICModel"]) ?? text(asic?["asicModel"])
    }

    static func boardVersion(info: MinerInfo?, asic: JSONValue?) -> String? {
        text(info?.raw["boardVersion"]) ?? text(asic?["boardVersion"])
    }

    static func firmwareVersion(info: MinerInfo?) -> String? {
        text(info?.raw["version"]) ?? text(info?.raw["firmwareVersion"])
    }

    static func axeOSVersion(info: MinerInfo?) -> String? {
        text(info?.raw["axeOSVersion"])
    }

    static func hostname(info: MinerInfo?) -> String? {
        text(info?.raw["hostname"]) ?? text(info?.raw["fullHostname"])
    }

    /// A trimmed, non-empty reported string, or `nil` when the device did not report one.
    /// Numbers are accepted because some firmware sends versions and identifiers unquoted.
    static func text(_ value: JSONValue?) -> String? {
        guard let value else { return nil }
        switch value {
        case .string(let raw):
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        case .number, .integer, .unsignedInteger:
            return value.stringValue
        default:
            return nil
        }
    }

    /// Wording for a form field the current telemetry does not include. Never says "unsupported":
    /// a missing field can mean older firmware, a partial payload or simply no recent read.
    static func missingFieldNote(_ label: String, key: String) -> String {
        "This miner did not report \(label) (\(key)), so there is no current value to start from. " +
            "That is not proof the firmware rejects it. Enter a value if you know this device accepts it, " +
            "and review the exact change before sending."
    }
}
