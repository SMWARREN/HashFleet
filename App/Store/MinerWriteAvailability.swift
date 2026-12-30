import Foundation
import HashFleetCore

enum MinerWriteAvailability {
    static func allows(
        _ snapshot: MinerSnapshot?,
        device: MinerDevice,
        currentDevices: [MinerDevice],
        isDemo: Bool,
        now: Date = .now
    ) -> Bool {
        !isDemo
            && currentDevices.contains { $0.id == device.id && $0.address == device.address }
            && allows(snapshot, now: now)
    }

    static func allows(_ snapshot: MinerSnapshot?, now: Date = .now) -> Bool {
        guard let snapshot, !snapshot.isCached, !snapshot.isReconnecting, snapshot.error == nil, snapshot.info != nil,
            let updatedAt = snapshot.updatedAt
        else { return false }
        // Identical HTTP responses intentionally retain updatedAt, but still advance the
        // complete observation clock. A freshly re-read unchanged value is not stale cache.
        let observed = max(updatedAt, snapshot.completeSnapshotAt ?? updatedAt)
        let age = now.timeIntervalSince(observed)
        return age >= -60 && age <= FleetGlance.freshnessInterval * 3
    }
}
