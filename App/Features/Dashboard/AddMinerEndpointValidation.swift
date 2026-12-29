import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HashFleetCore

/// Read-only manual endpoint check used before the desktop Add Miner flow saves a device.
/// A caller-supplied session keeps checks on the fleet's configured transport and lets tests use
/// an isolated URLProtocol fixture rather than a real miner or network.
enum AddMinerEndpointValidation {
    typealias EndpointCheck = @Sendable (MinerDevice, String?, URLSession) async throws -> Void

    static func validate(
        device: MinerDevice,
        bearerToken: String?,
        session: URLSession,
        asicCheck: EndpointCheck? = nil,
        xmrigCheck: EndpointCheck? = nil
    ) async throws {
        switch device.kind {
        case .espMiner:
            if let asicCheck {
                try await asicCheck(device, nil, session)
            } else {
                _ = try await MinerAPIClient(device: device, session: session).info()
            }
        case .xmrig:
            if let xmrigCheck {
                try await xmrigCheck(device, bearerToken, session)
            } else {
                _ = try await XMRigAPIClient(
                    device: device, bearerToken: bearerToken, session: session
                ).summary()
            }
        }
    }
}
