import Foundation
import HashFleetCore

struct HashratePoint: Identifiable, Equatable, Sendable {
    var id: Date { date }
    let date: Date
    let value: Double
}

struct MinerSnapshot: Equatable, Sendable {
    var info: MinerInfo?
    /// The immediately preceding successful response. This is intentionally in-memory only and is
    /// never persisted or shared with widgets. It supports honest current-vs-previous UI without
    /// treating a missing field or a failed poll as a fabricated zero.
    var previousInfo: MinerInfo?
    var error: String?
    var updatedAt: Date?
    /// Last time a complete HTTP snapshot was received. Live WebSocket frames are partial and may
    /// keep arriving without updating every displayed metric, so they must not reset this clock.
    var completeSnapshotAt: Date?
    var powerObservedAt: Date?
    var history: [HashratePoint] = []
    var isCached = false
    /// Presentation-only: the last connection result is awaiting a foreground check.
    /// Keep errors and cached readings intact until that check actually completes.
    var isReconnecting = false
}
