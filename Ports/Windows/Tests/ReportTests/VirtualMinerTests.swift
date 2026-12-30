import Foundation
import XCTest
@testable import ReportCore

final class VirtualMinerTests: XCTestCase {
    private static func fixture(_ target: Int, _ host: String = "primary.invalid") -> Data {
        Data("""
        {"boardVersion":"virtual-gamma","macAddr":"02:00:00:00:00:88","version":"settings-lab-1",
         "hostname":"Virtual Gamma","autofanspeed":1,"temptarget":\(target),"stratumURL":"\(host)",
         "pools":[{"stratumURL":"\(host)","stratumPort":3333,"stratumUser":"demo","stratumProtocol":"SV1"}]}
        """.utf8)
    }

    func testDiagnosticProjectionDoesNotExposeSensitiveFields() throws {
        var raw = try JSONDecoder().decode(MinerInfo.self, from: Self.fixture(55)).raw
        for key in ["ssid", "resetReason", "stratumPassword", "stratumUser", "fallbackStratumURL"] {
            raw[key] = .string("sensitive-fixture")
        }
        let snapshot = try LabSnapshot(JSONEncoder().encode(raw))
        let model = MinerDiagnosticsModel(info: snapshot.info)
        XCTAssertNil(model.system.wifiSSID)
        XCTAssertNil(model.system.resetReason)
        XCTAssertNil(model.pool.fallbackURL)
        XCTAssertEqual(model.pool.primaryPort, 3333)
        XCTAssertEqual(model.system.firmwareVersion, "settings-lab-1")
        XCTAssertNil(snapshot.info.raw["pools"])
        XCTAssertNil(snapshot.info.raw["stratumPassword"])
    }

    func testBoundsAndSimulatorIdentity() throws {
        for value in [35, 66] { XCTAssertNoThrow(try LabChange.cooling(value).request) }
        for value in [34, 67] { XCTAssertThrowsError(try LabChange.cooling(value).request) }
        XCTAssertThrowsError(try LabSnapshot(Self.fixture(55, "example.org")))
        XCTAssertThrowsError(try LabSnapshot(Data("{}".utf8)))
    }

    func testChangedBeforeApplyDoesNotWrite() async throws {
        let miner = VirtualMiner { method, _, _ in
            XCTAssertEqual(method, "GET")
            return Self.fixture(51)
        }
        let before = try LabSnapshot(Self.fixture(55))
        do {
            _ = try await miner.apply(.cooling(54), reviewing: before)
            XCTFail("Stale review accepted")
        } catch LabError.stale {}
    }

    func testAcknowledgementIsNotReadback() async throws {
        let miner = VirtualMiner { _, _, _ in Self.fixture(55) }
        let before = try await miner.read()
        do {
            _ = try await miner.apply(.pool(.backup), reviewing: before)
            XCTFail("Unchanged readback accepted")
        } catch LabError.unconfirmed {}
    }

    func testReviewedCoolingAndPool() async throws {
        let device = Device()
        let miner = VirtualMiner { method, path, body in try await device.exchange(method, path, body) }
        let initial = try await miner.read()
        let cooled = try await miner.apply(.cooling(54), reviewing: initial)
        let switched = try await miner.apply(.pool(.backup), reviewing: cooled)
        XCTAssertEqual(switched.target, 54)
        XCTAssertEqual(switched.pool, .backup)
        let requests = await device.requests
        XCTAssertEqual(requests, ["GET", "GET", "PATCH", "GET", "GET", "PUT", "GET"])
    }

    private actor Device {
        var requests: [String] = []
        var target = 55
        var host = "primary.invalid"

        func exchange(_ method: String, _ path: String, _ body: Data?) throws -> Data {
            requests.append(method)
            if method == "GET" {
                XCTAssertEqual(path, "/api/system/info")
                return VirtualMinerTests.fixture(target, host)
            }
            let json = try JSONDecoder().decode([String: JSONValue].self, from: XCTUnwrap(body))
            switch method {
            case "PATCH":
                XCTAssertEqual(path, "/api/system")
                XCTAssertEqual(json, ["temptarget": .integer(54), "autofanspeed": .integer(1)])
                target = 54
            case "PUT":
                XCTAssertEqual(path, "/api/system/pools/0")
                XCTAssertEqual(json["stratumURL"], .string("backup.invalid"))
                XCTAssertEqual(json["stratumPassword"], .string("*****"))
                host = "backup.invalid"
            default: XCTFail("Unexpected method")
            }
            return Data()
        }
    }
}
