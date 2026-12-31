import Foundation
import XCTest
@testable import ReportCore

final class AnonymousPDFTests: XCTestCase {
    private let capturedAt = Date(timeIntervalSince1970: 1_700_000_000)

    func testMissingAndZeroStayDistinct() throws {
        let content = try AnonymousPDF.Content(capturedAt: capturedAt, isDemo: false, miners: [
            miner(id: 1, hashrate: nil, power: nil, temperature: .nan, fan: -1, uptime: nil),
            miner(id: 2, hashrate: 0, power: 0, temperature: 0, fan: 0, uptime: 0)
        ])
        let data = try AnonymousPDF.encode(content)
        let text = try visibleText(data).joined(separator: "\n")

        XCTAssertEqual(text.components(separatedBy: "Miner 1").count - 1, 1)
        XCTAssertGreaterThanOrEqual(text.components(separatedBy: "Not reported").count - 1, 5)
        XCTAssertTrue(text.contains("Hashrate: Not reported"))
        XCTAssertTrue(text.contains("Power: Not reported"))
        XCTAssertTrue(text.contains("0.0 W"))
        XCTAssertTrue(text.contains("0.0 RPM"))
        XCTAssertTrue(text.contains("0.0 seconds"))
        XCTAssertTrue(text.contains("Hashrate: 0 GH/s"))
        XCTAssertTrue(text.contains("never an assumed zero"))
        XCTAssertTrue(text.contains("1 of 2 fresh online miners"))
    }

    func testCoverageExcludesStaleOfflineAndUnconfirmed() throws {
        let fresh = miner(id: 7, hashrate: 1218, power: 19.2)
        let stale = miner(id: 8, hashrate: 5000, power: 80, freshness: AnonymousPDF.Content.stale, included: false)
        let offline = miner(
            id: 9, hashrate: 900, power: 40, connection: AnonymousPDF.Content.offline,
            freshness: AnonymousPDF.Content.cached, observedAt: nil, included: false
        )
        let unknown = miner(
            id: 10, hashrate: nil, connection: AnonymousPDF.Content.unknown,
            freshness: AnonymousPDF.Content.freshnessUnknown, observedAt: nil, included: false
        )
        let content = try AnonymousPDF.Content(capturedAt: capturedAt, isDemo: true, miners: [fresh, stale, offline, unknown])
        let text = try visibleText(AnonymousPDF.encode(content)).joined(separator: "\n")

        XCTAssertTrue(text.contains("DEMO / SIMULATED READINGS"))
        XCTAssertTrue(text.contains("4 miners. 2 online at last response. 1 offline at last check. 1 unconfirmed."))
        XCTAssertTrue(text.contains("1 fresh online. 3 readings not fresh."))
        XCTAssertTrue(text.contains("1 of 1 fresh online miners"))
        XCTAssertTrue(text.contains("Miner 8"))
        XCTAssertTrue(text.contains("Excluded from subtotals."))
        XCTAssertTrue(text.contains("Observed: Unknown"))
        XCTAssertFalse(text.contains("Hashrate subtotal: 7"))
        XCTAssertTrue(text.contains("Anonymous miner labels. Names, IP addresses, hostnames, wallets, pool details and"))
        XCTAssertTrue(text.contains("credentials are excluded."))
    }

    func testLongFleetBreaksPagesWithoutLeakingIdentifiers() throws {
        let secret = "192.168.86.240 wallet-secret pool.example host-name"
        let miners = (1...48).map { index in
            miner(id: index, hashrate: Double(index), power: index == 3 ? nil : Double(index))
        }
        let content = try AnonymousPDF.Content(capturedAt: capturedAt, isDemo: false, miners: miners)
        let data = try AnonymousPDF.encode(content)
        let pages = AnonymousPDF.Document(lines: AnonymousPDF.lines(for: content)).paginate()
        let text = try visibleText(data).joined(separator: "\n")

        XCTAssertGreaterThan(pages.count, 1)
        XCTAssertNotNil(data.range(of: Data("/Count \(pages.count)".utf8)))
        XCTAssertTrue(text.contains("Page 1"))
        XCTAssertTrue(text.contains("Page \(pages.count)"))
        XCTAssertTrue(text.contains("Miner 48"))
        XCTAssertTrue(text.contains("Miner 3"))
        XCTAssertTrue(text.contains("Power: Not reported"))
        for token in secret.split(separator: " ") {
            XCTAssertFalse(text.localizedCaseInsensitiveContains(token), "leaked \(token)")
            XCTAssertNil(data.range(of: Data(token.utf8)))
        }
        XCTAssertNil(data.range(of: Data("password".utf8)))
    }

    func testEmptyFleetAndRejectedLabels() throws {
        let empty = try AnonymousPDF.Content(capturedAt: capturedAt, isDemo: false, miners: [])
        let emptyText = try visibleText(AnonymousPDF.encode(empty)).joined(separator: "\n")
        let wrapped = AnonymousPDF.Document(lines: []).wrap(
            AnonymousPDF.Line("Alpha (beta) \\ gamma_delta enough words to wrap the portable line cleanly", size: 18)
        )
        let named = miner(id: 1, hashrate: 1, connection: "192.168.1.9", freshness: "wallet")

        let stale = miner(id: 1, hashrate: 1, freshness: AnonymousPDF.Content.stale, included: true)
        XCTAssertThrowsError(try AnonymousPDF.Content(capturedAt: capturedAt, isDemo: false, miners: [stale]))
        XCTAssertTrue(empty.miners.isEmpty)
        XCTAssertTrue(emptyText.contains("No miners in this fleet"))
        XCTAssertTrue(emptyText.contains("0 miners. 0 online at last response. 0 offline at last check. 0 unconfirmed."))
        XCTAssertTrue(emptyText.contains("Hashrate subtotal: Not reported"))
        XCTAssertGreaterThan(wrapped.count, 1)
        XCTAssertEqual(AnonymousPDF.Document(lines: []).sanitize("Temp 55\u{00B0}C\nline"), "Temp 55 C line")
        XCTAssertThrowsError(try AnonymousPDF.Content(capturedAt: capturedAt, isDemo: false, miners: [named]))
    }

    private func miner(
        id: Int,
        hashrate: Double?,
        power: Double? = nil,
        temperature: Double? = 53,
        fan: Double? = 4200,
        uptime: Double? = 120,
        connection: String = AnonymousPDF.Content.online,
        freshness: String = AnonymousPDF.Content.fresh,
        observedAt: Date? = Date(timeIntervalSince1970: 1_700_000_000),
        included: Bool = true
    ) -> AnonymousPDF.Content.Miner {
        AnonymousPDF.Content.Miner(
            id: id,
            connection: connection,
            freshness: freshness,
            observedAt: observedAt,
            hashrateGHs: hashrate,
            powerWatts: power,
            temperatureCelsius: temperature,
            fanRPM: fan,
            uptimeSeconds: uptime,
            includedInSubtotals: included
        )
    }

    private func visibleText(_ data: Data) throws -> [String] {
        guard let source = String(bytes: data, encoding: .utf8) else {
            XCTFail("PDF is not UTF-8")
            return []
        }
        var rows: [String] = []
        var index = source.startIndex
        while let marker = source[index...].range(of: " Td (") {
            var cursor = marker.upperBound
            var literal = ""
            while cursor < source.endIndex {
                let character = source[cursor]
                if character == "\\" {
                    let next = source.index(after: cursor)
                    guard next < source.endIndex else { break }
                    literal.append(source[next])
                    cursor = source.index(after: next)
                    continue
                }
                if character == ")" { break }
                literal.append(character)
                cursor = source.index(after: cursor)
            }
            rows.append(literal)
            index = cursor
        }
        return rows
    }
}
