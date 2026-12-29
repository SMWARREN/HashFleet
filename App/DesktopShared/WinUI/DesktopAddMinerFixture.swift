#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HashFleetCore
import SwiftCrossUI

/// Only the Add Miner sheet gets this capability. It cannot enable workspace networking.
struct DesktopAddMinerFixture: Sendable {
    let address: String
    let notice: String
    let manualRejection: String
    let check: AddMinerEndpointValidation.EndpointCheck
    let makeDiscovery: @MainActor @Sendable () -> MinerDiscoveryCoordinator
    private let permitsURL: @Sendable (URL) -> Bool

    init(address: String, notice: String, manualRejection: String, permitsURL: @escaping @Sendable (URL) -> Bool,
         check: @escaping AddMinerEndpointValidation.EndpointCheck,
         makeDiscovery: @escaping @MainActor @Sendable () -> MinerDiscoveryCoordinator) {
        self.address = address
        self.notice = notice
        self.manualRejection = manualRejection
        self.permitsURL = permitsURL
        self.check = check
        self.makeDiscovery = makeDiscovery
    }

    func permitsManual(_ device: MinerDevice, url: URL, token: String) -> Bool {
        device.kind == .espMiner && token.isEmpty && permitsURL(url)
    }

    #if DEBUG
    private static let manualAddress = "bench-add.invalid:8080"
    static let acceptance = Self(address: manualAddress,
                                 notice: "Add Miner fixture. Use \(manualAddress). No real miners are contacted.",
                                 manualRejection: "Use the synthetic address shown in this fixture.",
                                 permitsURL: { $0.absoluteString == "http://\(manualAddress)" },
                                 check: { device, token, session in
        guard device.kind == .espMiner, token == nil else { throw URLError(.unsupportedURL) }
        // Exercise the real request construction and firmware decoder without using any URLSession
        // request API. Even a backend that does not honor URLProtocol cannot resolve this address.
        let request = try MinerAPIClient(device: device, session: session).request(for: .info)
        _ = try MinerAPIClient.decodeInfoResponse(response(for: request))
    }, makeDiscovery: {
        let candidates = [
            MinerDiscoveryCandidate(address: "discovery-one.invalid", name: "Workshop fixture", model: "BM1370",
                                    detectedFamily: "bitaxe"),
            MinerDiscoveryCandidate(address: "discovery-two.invalid", name: "Office fixture", model: "BM1370",
                                    detectedFamily: "bitaxe")
        ]
        let plan = MinerDiscoveryScanPlan(localAddress: "192.0.2.10", hosts: candidates.map(\.address))
        return MinerDiscoveryCoordinator(planProvider: { plan }, runner: { _, progress in
            progress(Array(candidates.prefix(1)), 1)
            try await Task.sleep(for: .seconds(5))
            return candidates
        })
    })

    static func response(for request: URLRequest) throws -> Data {
        guard request.url?.absoluteString == "http://\(manualAddress)\(MinerEndpoint.info.path)",
              request.httpMethod == "GET", request.httpBody == nil, request.httpBodyStream == nil,
              request.value(forHTTPHeaderField: "Authorization") == nil,
              request.value(forHTTPHeaderField: "Cookie") == nil else {
            throw URLError(.unsupportedURL)
        }
        return Data(#"{"hashRate":1250,"temp":44,"ASICModel":"BM1370","version":"fixture-1.0","hostname":"bench-add"}"#.utf8)
    }
    #endif
}

private enum DesktopExternalActionsKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var desktopExternalActionsEnabled: Bool {
        get { self[DesktopExternalActionsKey.self] }
        set { self[DesktopExternalActionsKey.self] = newValue }
    }
}
#endif
