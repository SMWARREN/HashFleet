import Foundation
import HashFleetCore

extension FleetHistorySource {
    static func load(
        devices: [MinerDevice], since: Date, until: Date, database: MinerTelemetryDatabase
    ) async -> [UUID: [HashratePoint]] {
        var result: [UUID: [HashratePoint]] = [:]
        for device in devices {
            guard !Task.isCancelled else { return [:] }
            let readings = await database.getHashrateReadings(minerId: device.id.uuidString, since: since, until: until)
            guard !Task.isCancelled else { return [:] }
            result[device.id] = readings.map { HashratePoint(date: $0.timestamp, value: $0.hashrate) }
        }
        return result
    }
}

struct FleetHistoryLoadIdentity: Equatable {
    let window: HistoryWindow
    let devices: [UUID]
    let savedHistoryAllowed: Bool
}
