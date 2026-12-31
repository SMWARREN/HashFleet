import Foundation
import XCTest
@testable import ReportCore

final class LocalRosterTests: XCTestCase {
    private let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("roster.json")

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.removeItem(at: file.deletingLastPathComponent())
        }
        try super.tearDownWithError()
    }

    private func reading(_ host: String = "10.23.4.255", mac: String = "02:11:22:33:44:55",
                         pin: LocalRoster.Entry? = nil, extra: String = "") throws -> LocalReading {
        let bytes = Data("""
        {"boardVersion":"602","macAddr":"\(mac)","version":"lab-1","hashrate":0,"temp":"45.5","fanRpm":1200,
        "stratumUser":"secret-fixture","ssid":"secret-fixture","stratumPassword":"secret-fixture","pools":[{}]\(extra)}
        """.utf8)
        return try LocalReading(bytes, baseURL: RosterScope.privateLAN.baseURL(host), expected: pin)
    }

    func testLocalRecoveryIsReviewedAddOnlyAndKeepsNames() throws {
        var roster = try LocalRoster(file: file, scope: .privateLAN)
        XCTAssertThrowsError(try roster.createBackup(replacing: []))
        let first = try roster.add(reading(), name: "First")
        let last = try roster.add(reading("10.23.5.0", mac: "02:11:22:33:44:56"), name: "Other")
        try roster.createBackup(replacing: [])
        let review = try roster.backupEntries()
        XCTAssertEqual(review, [first, last])
        let stored = try Data(contentsOf: file.appendingPathExtension("backup"))
        XCTAssertFalse(try XCTUnwrap(String(data: stored, encoding: .utf8)).contains("secret-fixture"))
        try roster.remove(last.id)
        try roster.rename(first.id, to: "Current")
        XCTAssertThrowsError(try roster.createBackup(replacing: []))
        XCTAssertThrowsError(try roster.restoreMissing(from: [first]))
        XCTAssertEqual(roster.entries.map(\.name), ["Current"])
        try roster.restoreMissing(from: review)
        let reopened = try LocalRoster(file: file, scope: .privateLAN)
        XCTAssertEqual(reopened.entries.map(\.name), ["Current", "Other"])
        XCTAssertEqual(reopened.entries.last, last)
        try reopened.createBackup(replacing: review)
        XCTAssertThrowsError(try roster.restoreMissing(from: review))
    }

    func testLocalRecoveryRejectsConflictAndMalformedBackup() throws {
        var roster = try LocalRoster(file: file, scope: .privateLAN)
        let first = try roster.add(reading(), name: "First")
        try roster.createBackup(replacing: [])
        let review = try roster.backupEntries()
        try roster.remove(first.id)
        let other = try roster.add(reading(mac: "02:11:22:33:44:56"), name: "Other")
        XCTAssertThrowsError(try roster.restoreMissing(from: review))
        try Data("corrupt".utf8).write(to: file.appendingPathExtension("backup"))
        XCTAssertThrowsError(try roster.backupEntries())
        XCTAssertThrowsError(try roster.createBackup(replacing: review))
        XCTAssertEqual(try LocalRoster(file: file, scope: .privateLAN).entries, [other])
    }

    func testManualPrivateAddressesDoNotAssumePrefixOrResolveDNS() throws {
        let lan = RosterScope.privateLAN
        for valid in ["10.23.4.255", "10.23.5.0", "172.16.0.1:8080", "172.31.0.1", "https://192.168.0.1/"] {
            XCTAssertNoThrow(try lan.baseURL(valid), valid)
        }
        for bad in ["", "example.test", "10.1", "010.0.0.1", "0x0a000001", "167772161", "8.8.8.8", "172.32.0.1", "169.254.1.1",
                    "http://10.0.0.1:0", "10.0.0.1:65536", "127.0.0.1:18388", "[::1]", "ftp://10.0.0.1", "10.0.0.1/path",
                    "user@10.0.0.1", "http://10.1.1.1?token=x", "10.1.1.1#x", "10.1.1.1%2f"] {
            XCTAssertThrowsError(try lan.baseURL(bad), bad)
        }
        let fixture = RosterScope.loopbackFixture
        XCTAssertNoThrow(try fixture.baseURL("127.0.0.1:18388"))
        XCTAssertThrowsError(try fixture.baseURL("127.0.0.1:8080"))
        XCTAssertThrowsError(try fixture.baseURL("10.1.1.1"))
    }

    func testReadingsRejectIdentityChangesAndPrivateFields() throws {
        let first = try reading()
        XCTAssertEqual(first.info.hashRate, 0)
        XCTAssertEqual(first.info["hashRate"], .integer(0))
        XCTAssertEqual(first.info.temp, 45.5)
        XCTAssertEqual(first.info.fanRpm, 1200)
        XCTAssertNil(first.info["power"])
        XCTAssertEqual(Set(first.info.raw.keys), ["boardVersion", "version", "hashRate", "hashrate", "temp", "fanRpm", "fanrpm"])
        var roster = try LocalRoster(file: file, scope: .privateLAN)
        let entry = try roster.add(first, name: "Fixture")
        XCTAssertNoThrow(try reading(mac: "021122334455", pin: entry))
        XCTAssertThrowsError(try reading("10.23.5.0", pin: entry))
        XCTAssertThrowsError(try reading(mac: "021122334456", pin: entry))
        XCTAssertThrowsError(try reading(mac: "garbage"))
        XCTAssertThrowsError(try reading(extra: ",\"mac\":\"021122334456\""))
        XCTAssertThrowsError(try reading(extra: ",\"macAddress\":null"))
        for bytes in [Data(), Data("{}".utf8), Data(repeating: 0, count: LocalReading.maximumBytes + 1)] {
            XCTAssertThrowsError(try LocalReading(bytes, baseURL: first.baseURL, expected: nil))
        }
    }

    func testSavedRosterRelaunchRenameDuplicateAndRemoval() throws {
        var roster = try LocalRoster(file: file, scope: .privateLAN)
        let first = try roster.add(reading(), name: " Office ")
        XCTAssertEqual(first.name, "Office")
        XCTAssertThrowsError(try roster.add(reading("10.23.5.0"), name: "Duplicate hardware"))
        XCTAssertThrowsError(try roster.add(reading(mac: "021122334456"), name: "Duplicate URL"))
        let second = try roster.add(reading("10.23.5.0", mac: "021122334456"), name: "Office")
        XCTAssertThrowsError(try roster.rename(first.id, to: "\n \t"))
        try roster.rename(first.id, to: "Renamed")
        XCTAssertThrowsError(try LocalRoster(file: file, scope: .loopbackFixture))
        let bytes = try Data(contentsOf: file)
        let encoded = try XCTUnwrap(String(data: bytes, encoding: .utf8))
        for field in ["secret-fixture", "hashRate", "wifi", "stratum", "boardVersion", "temp"] {
            XCTAssertFalse(encoded.contains(field))
        }
        var reopened = try LocalRoster(file: file, scope: .privateLAN)
        XCTAssertEqual(reopened.entries.map(\.name), ["Renamed", "Office"])
        XCTAssertEqual(reopened.entries.first?.id, first.id)
        try reopened.remove(first.id)
        XCTAssertThrowsError(try roster.remove(second.id))
        XCTAssertEqual(try LocalRoster(file: file, scope: .privateLAN).entries, [second])
        try reopened.remove(second.id)
        XCTAssertTrue(try LocalRoster(file: file, scope: .privateLAN).entries.isEmpty)
    }

    func testInvalidStoreFailsClosedWithoutOverwrite() throws {
        var roster = try LocalRoster(file: file, scope: .privateLAN)
        let entry = try roster.add(reading(), name: "Example")
        let damaged = Data("not a roster".utf8)
        try damaged.write(to: file)
        XCTAssertThrowsError(try LocalRoster(file: file, scope: .privateLAN))
        XCTAssertThrowsError(try roster.remove(entry.id))
        XCTAssertEqual(try Data(contentsOf: file), damaged)
        XCTAssertEqual(roster.entries, [entry])
    }
}
