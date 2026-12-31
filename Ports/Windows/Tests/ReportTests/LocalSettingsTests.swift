import Foundation
import XCTest
@testable import ReportCore

final class LocalSettingsTests: XCTestCase {
    private let base = "http://127.0.0.1:18388"
    private let cooling = SettingsEdit.automatic(target: "54")
    private let pool = SettingsEdit.pool(slot: 3, server: "backup.invalid", port: "3333", worker: "demo")
    private let fixture = """
    {"macAddr":"02:00:00:00:00:88","boardVersion":"virtual-gamma","version":"lab-1","hashRate":1234,
     "autofanspeed":1,"temptarget":55,"pools":[{"id":3,"stratumURL":"primary.invalid","stratumPort":3333,
     "stratumUser":"demo","stratumProtocol":"SV1","stratumPassword":"private-fixture"}]}
    """

    private func changed(_ from: String, _ to: String) -> Data {
        Data(fixture.replacingOccurrences(of: from, with: to).utf8)
    }

    private func review(_ edit: SettingsEdit, bytes: Data? = nil, scope: RosterScope = .loopbackFixture) throws -> SettingsReview {
        let url = try XCTUnwrap(URL(string: base))
        let entry = LocalRoster.Entry(id: UUID(), name: "Test", baseURL: url, expectedMAC: "02:00:00:00:00:88")
        let reading = try LocalReading(bytes ?? Data(fixture.utf8), baseURL: url, expected: entry)
        return try SettingsReview(entry: entry, scope: scope, reading: reading, edit: edit)
    }

    func testScopeCapabilityAndInputGates() throws {
        XCTAssertThrowsError(try review(cooling, scope: .privateLAN))
        XCTAssertThrowsError(try review(cooling, bytes: changed("version", "missing")))
        XCTAssertThrowsError(try review(cooling, bytes: changed("autofanspeed", "missing")))
        XCTAssertThrowsError(try review(cooling, bytes: changed("55", "54")))
        for target in ["34", "67", "55.2", "", "001xx"] {
            XCTAssertThrowsError(try review(.automatic(target: target)))
        }
        for target in ["35", "66"] {
            XCTAssertNoThrow(try review(.automatic(target: target)))
        }
        XCTAssertThrowsError(try review(pool, bytes: changed("SV1", "SV2")))
        XCTAssertThrowsError(try review(pool, bytes: changed("\"id\":3", "\"id\":0")))
        XCTAssertThrowsError(try review(pool, bytes: changed("\"pools\":[", "\"pools\":[{\"id\":3},")))
        XCTAssertThrowsError(try review(pool, bytes: changed("\"pools\":[", "\"pools\":[{},")))
        XCTAssertThrowsError(try review(.pool(slot: 3, server: "pool.invalid", port: "65536", worker: "demo")))
    }

    func testChangedIdentityFirmwareOrConfigurationNeverSends() async throws {
        let cases: [(SettingsEdit, Data)] = [
            (cooling, changed(":88", ":99")), (cooling, changed("lab-1", "lab-2")),
            (cooling, changed("virtual-gamma", "other")), (cooling, changed("55", "53")),
            (pool, changed("primary.invalid", "other.invalid")), (pool, changed("demo", "other")),
            (pool, changed("private-fixture", "updated")), (pool, Data())
        ]
        for (edit, data) in cases {
            let action = try review(edit)
            do {
                _ = try await action.apply(read: { _ in data }, send: { _ in XCTFail("Unverified write") })
                XCTFail("Expected a preflight rejection")
            } catch {
                if case SettingsError.unconfirmed = error { XCTFail("Failure must occur before send") }
            }
        }
    }

    func testCoolingSendsExactlyReviewedBytesOnce() async throws {
        let action = try review(cooling)
        var requests: [String] = []
        let result = try await action.apply(read: { url in
            requests.append("GET " + url.path)
            return requests.count == 1 ? Data(self.fixture.utf8) : self.changed("55", "54")
        }, send: { packet in
            requests.append(packet.method + " " + packet.url.path)
            XCTAssertEqual(try JSONDecoder().decode([String: Int].self, from: packet.body), ["autofanspeed": 1, "temptarget": 54])
            XCTAssertTrue(action.request.hasSuffix(try XCTUnwrap(String(data: packet.body, encoding: .utf8))))
        })
        XCTAssertEqual(result.coolingTarget, 54)
        XCTAssertEqual(requests, ["GET /api/system/info", "PATCH /api/system", "GET /api/system/info"])
        do {
            _ = try await action.apply(read: { _ in XCTFail("Replay"); return Data() }, send: { _ in XCTFail("Replay") })
            XCTFail("Review was reusable")
        } catch SettingsError.stale { /* Expected. */ }
    }

    func testPoolUsesExplicitSlotAndNeverEchoesPassword() async throws {
        let action = try review(pool)
        XCTAssertFalse(action.request.contains("private-fixture"))
        var writes = 0
        let result = try await action.apply(read: { _ in
            writes == 0 ? Data(self.fixture.utf8) : self.changed("primary.invalid", "backup.invalid")
        }, send: { packet in
            writes += 1
            XCTAssertEqual(packet.method, "PUT")
            XCTAssertEqual(packet.url.absoluteString, self.base + "/api/system/pools/3")
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: packet.body) as? [String: Any])
            XCTAssertEqual(json["stratumPassword"] as? String, "*****")
            XCTAssertEqual(json.count, 5)
        })
        XCTAssertEqual(writes, 1)
        XCTAssertEqual(result.editableSlots, [3])
        XCTAssertNil(result.info["pools"])
    }

    func testAcknowledgementIsNotReadbackAndFailureNeverRetries() async throws {
        for reply in [Data(fixture.utf8), changed(":88", ":99"), Data()] {
            let action = try review(pool)
            var sends = 0
            do {
                _ = try await action.apply(read: { _ in sends == 0 ? Data(self.fixture.utf8) : reply }, send: { _ in sends += 1 })
                XCTFail("Unverified write reported as successful")
            } catch SettingsError.unconfirmed { /* Expected. */ }
            XCTAssertEqual(sends, 1)
        }
    }

    func testPoolNoOpNeverWrites() async throws {
        let same = changed("primary.invalid", "backup.invalid")
        let action = try review(pool, bytes: same)
        do {
            _ = try await action.apply(read: { _ in same }, send: { _ in XCTFail("Redundant slot replacement") })
            XCTFail("Expected unchanged")
        } catch SettingsError.unchanged { /* Expected. */ }
    }
}
