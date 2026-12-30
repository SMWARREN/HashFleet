import Foundation
import HashFleetCore

extension DemoFleet {
    /// One synthetic miner per supported pool preset. Never copied from the user's real fleet.
    static var poolIconDevices: [MinerDevice] {
        SoloPoolPreset.allCases.indices.map { index in
            MinerDevice(
                name: "Demo \(index.isMultiple(of: 2) ? "Gamma" : "Supra") \(index + 1)",
                address: "pool-icon-\(index).invalid"
            )
        }
    }

    static func poolIconSnapshots(for devices: [MinerDevice]) -> [UUID: MinerSnapshot] {
        var result = snapshots(for: devices)
        let pools: JSONValue = .array(
            SoloPoolPreset.allCases.enumerated().map { slot, preset in
                .object([
                    "id": .integer(Int64(slot)), "stratumURL": .string(preset.server),
                    "stratumPort": .integer(Int64(preset.port))
                ])
            }
        )
        for (index, device) in devices.enumerated() {
            guard var snapshot = result[device.id], var raw = snapshot.info?.raw else { continue }
            raw["pools"] = pools
            raw["activePoolIndex"] = .integer(Int64(index % SoloPoolPreset.allCases.count))
            raw["isUsingFallbackStratum"] = .integer(0)
            raw["ASICModel"] = .string(index.isMultiple(of: 2) ? "BM1370" : "BM1368")
            raw["version"] = .string("Mock pool icon preview")
            snapshot.info = MinerInfo(raw: raw)
            result[device.id] = snapshot
        }
        return result
    }
}
