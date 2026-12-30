import Foundation
@_exported import HashFleetCore

/// Offline Workshop Gamma values from App/Store/DemoFleet.swift. Never opens a device.
public enum ReportFixture {
    public static let sample = MinerInfo(raw: [
        "hashRate": .number(1218), "power": .number(19.2), "temp": .number(53),
        "fanrpm": .number(4200), "uptimeSeconds": .number(245820),
        "vrTemp": .number(61), "fanspeed": .number(65), "voltage": .number(5200),
        "frequency": .number(575), "coreVoltage": .number(1150), "temptarget": .number(55),
        "sharesAccepted": .number(12486), "sharesRejected": .number(3),
        "version": .string("Demo fixture"), "wifiRSSI": .number(-48)
    ])

    public static func summary(_ reading: MinerInfo) -> String {
        let rate = FleetFormat.sensor(reading, keys: "hashRate").map { FleetFormat.hashrateWithUnit($0) } ?? "Not reported"
        let power = FleetFormat.measurement(FleetFormat.sensor(reading, keys: "power"), unit: "W", decimals: 1)
        return "Hashrate: \(rate) | Power: \(power)"
    }
}
