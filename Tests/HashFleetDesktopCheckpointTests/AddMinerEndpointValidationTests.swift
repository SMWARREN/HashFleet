import Foundation
import Testing
import HashFleetCore
@testable import HashFleetDesktopCompatibility

struct AddMinerEndpointValidationTests {
    @Test func asicValidationUsesInjectedReadOnlyCheckAndSession() async throws {
        let probe = ValidationProbe()
        let session = URLSession.shared
        let device = MinerDevice(name: "Fixture ASIC", address: "asic.fixture.invalid")

        try await AddMinerEndpointValidation.validate(
            device: device,
            bearerToken: "unused",
            session: session,
            asicCheck: { checkedDevice, token, checkedSession in
                probe.record(kind: checkedDevice.kind, address: checkedDevice.address,
                             token: token, session: checkedSession)
            },
            xmrigCheck: { _, _, _ in Issue.record("ASIC validation must not select XMRig") }
        )

        let call = try #require(probe.call)
        #expect(call.kind == .espMiner)
        #expect(call.address == "asic.fixture.invalid")
        #expect(call.token == nil)
        #expect(call.session === session)
    }

    @Test func xmrigValidationPassesTokenAndSurfacesEndpointErrors() async throws {
        let probe = ValidationProbe()
        let session = URLSession.shared
        let device = MinerDevice(name: "Fixture XMRig", address: "xmrig.fixture.invalid", kind: .xmrig)
        let expected = ValidationFixtureError.unrecognizedEndpoint

        do {
            try await AddMinerEndpointValidation.validate(
                device: device,
                bearerToken: "fixture-token",
                session: session,
                asicCheck: { _, _, _ in Issue.record("XMRig validation must not select ASIC") },
                xmrigCheck: { checkedDevice, token, checkedSession in
                    probe.record(kind: checkedDevice.kind, address: checkedDevice.address,
                                 token: token, session: checkedSession)
                    throw expected
                }
            )
            Issue.record("Expected validation failure")
        } catch ValidationFixtureError.unrecognizedEndpoint {
            // Failed capability checks must reach the same visible error path as HTTP/API failures.
        }

        let call = try #require(probe.call)
        #expect(call.kind == .xmrig)
        #expect(call.address == "xmrig.fixture.invalid")
        #expect(call.token == "fixture-token")
        #expect(call.session === session)
    }
}

private enum ValidationFixtureError: Error { case unrecognizedEndpoint }

private final class ValidationProbe: @unchecked Sendable {
    struct Call {
        let kind: MinerDevice.Kind
        let address: String
        let token: String?
        let session: URLSession
    }

    private let lock = NSLock()
    private var storedCall: Call?

    var call: Call? {
        lock.lock()
        defer { lock.unlock() }
        return storedCall
    }

    func record(kind: MinerDevice.Kind, address: String, token: String?, session: URLSession) {
        lock.lock()
        storedCall = Call(kind: kind, address: address, token: token, session: session)
        lock.unlock()
    }
}
