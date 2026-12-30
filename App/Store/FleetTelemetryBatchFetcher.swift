import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HashFleetCore

/// Fetches one bounded batch away from FleetStore's main actor. URLSession itself is asynchronous,
/// but keeping request construction and JSON decoding in this nonisolated type prevents a large
/// fleet refresh from inheriting the UI actor for the synchronous portions of each request.
internal enum FleetTelemetryBatchFetcher {
    static func fetch(_ devices: [MinerDevice], session: URLSession,
                      reader: FleetStore.TelemetryReader? = nil) async -> [PollResult] {
        let indexedResults = await withTaskGroup(of: (Int, PollResult).self, returning: [(Int, PollResult)].self) { group in
            for (index, device) in devices.enumerated() {
                group.addTask(priority: .utility) {
                    do {
                        let info: MinerInfo
                        if let reader {
                            info = try await reader(device)
                        } else if device.kind == .espMiner {
                            info = try await MinerFirmwareAdapter(device: device, session: session).info()
                        } else {
                            let token = MinerCredentialStore.token(for: device.keychainCredentialReference)
                            info = try await XMRigAPIClient(
                                device: device,
                                bearerToken: token,
                                session: session
                            ).summary()
                        }
                        return (index, PollResult(id: device.id, info: info, error: nil))
                    } catch {
                        return (index, PollResult(id: device.id, info: nil, error: error.localizedDescription))
                    }
                }
            }

            var results: [(Int, PollResult)] = []
            results.reserveCapacity(devices.count)
            for await result in group {
                results.append(result)
            }
            return results
        }

        // Keep notification and snapshot application deterministic even though requests finish in
        // arbitrary order. The outer refresh still limits this helper to four devices at a time.
        return indexedResults.sorted { $0.0 < $1.0 }.map(\.1)
    }
}
