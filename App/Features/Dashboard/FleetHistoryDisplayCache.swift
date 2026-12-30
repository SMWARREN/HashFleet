import Foundation
import HashFleetCore

/// Display inputs consumed by series labels and chart-kind membership.
struct FleetHistoryDeviceMetadata: Equatable, Sendable {
    let id: UUID
    let name: String
    let address: String
    let kind: MinerDevice.Kind
}

struct FleetHistoryPageIdentity: Equatable {
    let window: HistoryWindow
    let recentRange: FleetRecentRange
    let displayMode: FleetHistoryDisplay
    let kind: FleetHistoryKind
    let currentSignatures: [MinerHistorySignature]
    let storedSignatures: [MinerHistorySignature]
    let storedRevision: Int
    let deviceMetadata: [FleetHistoryDeviceMetadata]
}

final class FleetHistoryPageCache {
    private var identity: FleetHistoryPageIdentity?
    private var value: FleetHistoryCard.PageData?

    func resolve(
        _ identity: FleetHistoryPageIdentity,
        make: () -> FleetHistoryCard.PageData
    ) -> FleetHistoryCard.PageData {
        if self.identity == identity, let value { return value }
        let value = make()
        self.identity = identity
        self.value = value
        return value
    }
}

struct FleetHistoryRangeIdentity: Equatable {
    let kind: FleetHistoryKind
    let currentSignatures: [MinerHistorySignature]
    let storedSignatures: [MinerHistorySignature]
    let storedRevision: Int
}

/// Range controls can be evaluated many times during one native layout/navigation update.
/// Reuse their derived data without observing or mutating SwiftUI state during body evaluation.
final class FleetHistoryRangeCache {
    private var identity: FleetHistoryRangeIdentity?
    private var resolvedAt = Date.distantFuture
    private var expiration = Date.distantPast
    private var ranges: [FleetRecentRange] = []

    func resolve(
        _ identity: FleetHistoryRangeIdentity, now: Date,
        make: () -> (ranges: [FleetRecentRange], expiration: Date)
    ) -> [FleetRecentRange] {
        if self.identity == identity, now >= resolvedAt, now < expiration { return ranges }
        let result = make()
        self.identity = identity
        resolvedAt = now
        expiration = result.expiration
        ranges = result.ranges
        return ranges
    }
}
