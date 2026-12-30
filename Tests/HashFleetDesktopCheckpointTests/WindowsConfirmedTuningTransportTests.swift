import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
import HashFleetCore
@testable import HashFleetDesktopCompatibility

/// A closed transport for this suite. Requests to the fixture hostname are intercepted; an
/// unexpected request fails locally instead of falling through to a real miner or shared session.
final class ConfirmedTuningFixtureProtocol: URLProtocol, DesktopTuningFixtureTransport, @unchecked Sendable {
    struct Reply {
        let status: Int
        let body: Data
        let error: Error?

        static func json(_ value: String, status: Int = 200) -> Self {
            Self(status: status, body: Data(value.utf8), error: nil)
        }

        static let accepted = Self(status: 200, body: Data(), error: nil)

        static func fail(_ error: Error) -> Self {
            Self(status: 0, body: Data(), error: error)
        }
    }

    struct Captured {
        let method: String
        let path: String
        let body: Data
    }

    private struct Queue {
        var replies: [Reply]
        var requests: [Captured] = []
    }

    private final class State: @unchecked Sendable {
        let lock = NSLock()
        var queues: [String: Queue] = [:]
    }

    private static let state = State()

    static func session(id: String) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ConfirmedTuningFixtureProtocol.self]
        configuration.httpAdditionalHeaders = ["X-Confirmed-Tuning-Fixture": id]
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }

    static func install(_ replies: [Reply], id: String) {
        state.lock.lock()
        defer { state.lock.unlock() }
        state.queues[id] = Queue(replies: replies)
    }

    static func captured(id: String) -> [Captured] {
        state.lock.lock()
        defer { state.lock.unlock() }
        return state.queues[id]?.requests ?? []
    }

    static func remove(id: String) {
        state.lock.lock()
        defer { state.lock.unlock() }
        state.queues.removeValue(forKey: id)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    private func capturedRequest() throws -> URLRequest {
        var captured = request
        if captured.httpBody == nil, let stream = captured.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var body = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while true {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count < 0 { throw stream.streamError ?? URLError(.cannotDecodeRawData) }
                if count == 0 { break }
                body.append(contentsOf: buffer.prefix(count))
            }
            captured.httpBody = body
        }
        return captured
    }

    override func startLoading() {
        let loadedRequest: URLRequest
        do {
            loadedRequest = try capturedRequest()
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
            return
        }
        guard let id = loadedRequest.value(forHTTPHeaderField: "X-Confirmed-Tuning-Fixture"),
              let url = loadedRequest.url, url.scheme == "http", url.host == "tuning-fixture.invalid" else {
            Issue.record("Unexpected destination in the tuning transport fixture")
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }

        let captured = Captured(method: loadedRequest.httpMethod ?? "", path: url.path, body: loadedRequest.httpBody ?? Data())
        let reply: Reply? = Self.state.lock.withLock {
            guard var queue = Self.state.queues[id] else { return nil }
            queue.requests.append(captured)
            let next = queue.replies.isEmpty ? nil : queue.replies.removeFirst()
            Self.state.queues[id] = queue
            return next
        }
        guard let reply else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        if let error = reply.error {
            client?.urlProtocol(self, didFailWithError: error)
            return
        }
        guard let response = HTTPURLResponse(
            url: url, statusCode: reply.status, httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        ) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: reply.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@Suite("Windows confirmed tuning transport fixtures")
@MainActor
struct WindowsConfirmedTuningTransportTests {
    private func fixtureSession(id: String) -> URLSession {
        ConfirmedTuningFixtureProtocol.session(id: id)
    }

    private func fixtureDevice() -> MinerDevice {
        MinerDevice(name: "Synthetic miner", address: "http://tuning-fixture.invalid")
    }

    @Test func sendsExactlyOneReviewedPatchBetweenFreshReadsAndRetainsUnverifiedDecision() async throws {
        let id = UUID().uuidString
        let session = fixtureSession(id: id)
        defer { finish(session, id: id) }
        ConfirmedTuningFixtureProtocol.install([
            .json("{\"frequency\":600}"), // fresh preflight
            .accepted,                       // one PATCH acceptance
            .json("{\"frequency\":599}")   // fresh, mismatching readback
        ], id: id)

        let service = MinerTuningApplyService(session: session)
        let result = try await service.apply(
            device: fixtureDevice(), payload: .object(["frequency": .number(650)]),
            isDemo: false, writeAuthorized: { true }
        )

        guard case .unverified(let message) = result else {
            Issue.record("Expected the existing service's unverified result")
            return
        }
        #expect(message.contains("draft is retained"))
        let requests = ConfirmedTuningFixtureProtocol.captured(id: id)
        #expect(requests.map(\.method) == ["GET", "PATCH", "GET"])
        #expect(requests.map(\.path) == ["/api/system/info", "/api/system", "/api/system/info"])
        #expect(requests.filter { $0.method == "PATCH" }.count == 1)
        let patch = try #require(requests.first { $0.method == "PATCH" })
        #expect(String(data: patch.body, encoding: .utf8) == "{\"frequency\":650}")
    }

    @Test func revokedAuthorizationAfterPreflightSendsNoWrite() async {
        let id = UUID().uuidString
        let session = fixtureSession(id: id)
        defer { finish(session, id: id) }
        ConfirmedTuningFixtureProtocol.install([.json("{\"frequency\":600}")], id: id)
        var authorizationChecks = 0
        let service = MinerTuningApplyService(session: session)

        do {
            _ = try await service.apply(
                device: fixtureDevice(), payload: .object(["frequency": .number(650)]),
                isDemo: false,
                writeAuthorized: {
                    authorizationChecks += 1
                    return authorizationChecks == 1
                }
            )
            Issue.record("Expected authorization revocation to block the write")
        } catch MinerTuningApplyService.ApplyError.blocked(let message) {
            #expect(message.contains("connection changed during review"))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        let requests = ConfirmedTuningFixtureProtocol.captured(id: id)
        #expect(authorizationChecks == 2)
        #expect(requests.map(\.method) == ["GET"])
        #expect(requests.filter { $0.method == "PATCH" }.isEmpty)
    }

    @Test func failedPatchIsNeverRetried() async {
        let id = UUID().uuidString
        let session = fixtureSession(id: id)
        defer { finish(session, id: id) }
        ConfirmedTuningFixtureProtocol.install([
            .json("{\"frequency\":600}"),
            .fail(URLError(.timedOut))
        ], id: id)
        let service = MinerTuningApplyService(session: session)

        do {
            _ = try await service.apply(
                device: fixtureDevice(), payload: .object(["frequency": .number(650)]),
                isDemo: false, writeAuthorized: { true }
            )
            Issue.record("Expected the fixture PATCH to time out")
        } catch let error as URLError {
            #expect(error.code == .timedOut)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        let requests = ConfirmedTuningFixtureProtocol.captured(id: id)
        #expect(requests.map(\.method) == ["GET", "PATCH"])
        #expect(requests.filter { $0.method == "PATCH" }.count == 1)
    }

    @Test func freshIdentityPolicyDenialSendsNoWrite() async {
        let id = UUID().uuidString
        let session = fixtureSession(id: id)
        defer { finish(session, id: id) }
        ConfirmedTuningFixtureProtocol.install([
            .json("{\"frequency\":600,\"boardVersion\":\"601a\"}")
        ], id: id)
        let service = MinerTuningApplyService(session: session)

        do {
            _ = try await service.apply(
                device: fixtureDevice(), payload: .object(["coreVoltage": .number(1151)]),
                isDemo: false, writeAuthorized: { true }
            )
            Issue.record("Expected the original 601a voltage policy to deny this payload")
        } catch MinerTuningApplyService.ApplyError.blocked(let message) {
            #expect(message.contains("1150 mV"))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        let requests = ConfirmedTuningFixtureProtocol.captured(id: id)
        #expect(requests.map(\.method) == ["GET"])
        #expect(requests.filter { $0.method == "PATCH" }.isEmpty)
    }

    @Test func demoReadOnlyAndUnreviewableFieldsDoNotTouchTransport() async {
        let id = UUID().uuidString
        let session = fixtureSession(id: id)
        defer { finish(session, id: id) }
        ConfirmedTuningFixtureProtocol.install([], id: id)
        let service = MinerTuningApplyService(session: session)
        let tuning = JSONValue.object(["frequency": .number(650)])

        for (payload, demo, authorized) in [
            (tuning, true, true),
            (tuning, false, false),
            (.object(["fanSpeed": .number(70)]), false, true)
        ] {
            do {
                _ = try await service.apply(
                    device: fixtureDevice(), payload: payload, isDemo: demo,
                    writeAuthorized: { authorized }
                )
                Issue.record("Expected the original service to reject the request before transport")
            } catch MinerTuningApplyService.ApplyError.blocked {
                // The original guards, not the fixture transport, must deny these requests.
            } catch {
                Issue.record("Unexpected error: \(error)")
            }
        }
        #expect(ConfirmedTuningFixtureProtocol.captured(id: id).isEmpty)
    }

    private func finish(_ session: URLSession, id: String) {
        session.invalidateAndCancel()
        ConfirmedTuningFixtureProtocol.remove(id: id)
    }
}
