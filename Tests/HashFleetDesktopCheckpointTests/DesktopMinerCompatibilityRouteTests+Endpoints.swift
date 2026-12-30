#if os(macOS)
import AppKit
import AppKitBackend
import HashFleetCore
import SwiftCrossUI
import Testing
import os
@testable import HashFleetDesktopCompatibility

extension DesktopMinerCompatibilityRouteTests {
    @Test func endpointCatalogFiltersOriginalOperationsWithoutStartingTraffic() throws {
        let fixture = Fixture()
        let ui = Workspace(fixture: fixture)
        try ui.openEndpointCatalog(fixture.first)
        ui.harness.layout(width: 640, height: 680, textScale: 1.75, probeMinimum: true)
        #expect(ui.text("endpointCatalog.title") == "Endpoint explorer")
        #expect(try ui.endpointSearch().isEditable)
        #expect(ui.find("endpointCatalog.scope.Writes") != nil)
        ui.harness.layout(width: 1280, height: 912, textScale: 1, probeMinimum: true)
        #expect(ui.text("endpointCatalog.title") == "Endpoint explorer")
        #expect(ui.text("endpointCatalog.count") == "\(MinerEndpoint.catalog.count) operations")
        for endpoint in MinerEndpoint.catalog {
            #expect(ui.text("endpointCatalog.operation.\(endpoint.id)") == endpoint.title)
            if [.info, .asic, .scoreboard, .theme, .options].contains(endpoint) {
                #expect(ui.find("endpointCatalog.row.\(endpoint.id)") != nil)
            } else {
                #expect(ui.find("endpointCatalog.row.\(endpoint.id)") == nil)
                #expect(ui.text("endpointCatalog.unavailable.\(endpoint.id)") == "Not available on Windows")
            }
        }

        try ui.press("endpointCatalog.scope.Writes")
        let writeCount = MinerEndpoint.catalog.filter(\.isDestructive).count
        #expect(ui.text("endpointCatalog.count") == "\(writeCount) operations")
        #expect(ui.find("endpointCatalog.reads.title") == nil)
        #expect(ui.text("endpointCatalog.writes.title") == "Write endpoints")
        try ui.enterEndpointSearch("  pAtCh   /api/system  SETTINGS ")
        #expect(ui.text("endpointCatalog.count") == "1 operation")
        #expect(ui.text("endpointCatalog.operation.\(MinerEndpoint.settings.id)") == "Update settings")
        #expect(ui.find("endpointCatalog.row.\(MinerEndpoint.settings.id)") == nil)
        try ui.press("endpointCatalog.scope.Reads")
        #expect(ui.text("endpointCatalog.empty.title") == "No matching endpoints")
        try ui.press("endpointCatalog.clear")
        #expect(ui.text("endpointCatalog.count") == "\(MinerEndpoint.catalog.count - writeCount) operations")
        #expect(ui.find("endpointCatalog.writes.title") == nil)
        try ui.enterEndpointSearch("GET configuration AsIc")
        #expect(ui.text("endpointCatalog.count") == "1 operation")
        try ui.press("endpointCatalog.row.\(MinerEndpoint.asic.id)")
        #expect(ui.text("endpoint.asic.request") == MinerEndpoint.asic.id)
        try ui.press("workspace.back")
        #expect(try ui.endpointSearch().stringValue == "GET configuration AsIc")
        #expect(ui.text("endpointCatalog.count") == "1 operation")
        #expect(CompatibilityEndpointFixture.requests.isEmpty)
        #expect(!ui.harness.window.isVisible)
    }

    @Test func endpointPagesReadOnlyTheSelectedGETAndShowOriginalTypedFields() async throws {
        let fixture = Fixture()
        CompatibilityEndpointFixture.endpointDetails()
        let ui = Workspace(fixture: fixture)
        try ui.openEndpointCatalog(fixture.first)
        try ui.press("endpointCatalog.row.\(MinerEndpoint.info.id)")
        #expect(ui.text("endpoint.info.title") == "System info")
        #expect(ui.text("endpoint.info.request") == MinerEndpoint.info.id)
        #expect(ui.text("endpoint.info.target.masked") == "Hidden")
        #expect(ui.text("endpoint.info.status.title") == "No response yet")
        #expect(CompatibilityEndpointFixture.requests.isEmpty)
        let read = try ui.button("endpoint.info.run")
        #expect(read.accessibilityPerformPress())
        _ = read.accessibilityPerformPress() // A second activation before native disable must not start another task.
        try await ui.waitUntil(ui.readDiagnostics("info", expecting: "typed firmware version")) {
            ui.text("endpoint.info.firmware") == "fixture-1.0"
        }
        #expect(CompatibilityEndpointFixture.requests == ["GET \(fixture.first.address)/api/system/info"])
        #expect(ui.text("endpoint.info.hashrate") == "1.25 TH/s")
        #expect(ui.text("endpoint.info.temperature") == "47 °C")
        #expect(ui.text("endpoint.info.board") == "Not reported")
        #expect(ui.text("endpoint.info.receivedAt")?.hasPrefix("Read at ") == true)
        #expect(ui.text("endpoint.info.hostname.masked") == "Hidden")
        #expect(!ui.strings.contains { $0.contains("RAW_PRIVATE") || $0.contains("private-compatibility-host") })
        try ui.press("endpoint.info.hostname.reveal")
        #expect(ui.text("endpoint.info.hostname.value") == "private-compatibility-host")

        try ui.press("workspace.back")
        try ui.press("endpointCatalog.row.\(MinerEndpoint.asic.id)")
        #expect(CompatibilityEndpointFixture.requests.count == 1)
        try ui.press("endpoint.asic.run")
        try await ui.waitUntil(ui.readDiagnostics("asic", expecting: "typed ASIC model")) {
            ui.text("endpoint.asic.model") == "Synthetic chip"
        }
        #expect(CompatibilityEndpointFixture.requests == ["GET \(fixture.first.address)/api/system/info",
                                                            "GET \(fixture.first.address)/api/system/asic"])
        #expect(ui.text("endpoint.asic.count") == "2")
        #expect(ui.text("endpoint.asic.frequency.default") == "500 MHz")
        #expect(ui.text("endpoint.asic.frequency.options") == "400, 500")
        #expect(ui.text("endpoint.asic.voltage.default") == "Not reported")
        #expect(!ui.strings.contains { $0.contains("RAW_PRIVATE") || $0.contains("private-compatibility-host") })
        #expect(fixture.store.capabilities.reports.isEmpty)
        #expect(fixture.store.snapshots.isEmpty)

        try ui.press("workspace.back")
        try ui.press("endpointCatalog.row.\(MinerEndpoint.info.id)")
        #expect(ui.text("endpoint.info.status.title") == "No response yet")
        #expect(ui.find("endpoint.info.hostname.value") == nil)
        _ = read.accessibilityPerformPress()
        await Task.yield()
        #expect(CompatibilityEndpointFixture.requests.count == 2)
    }

    @Test func endpointFailuresNeverRenderPrivateRepliesAndNeedExplicitRetry() async throws {
        let fixture = Fixture()
        let ui = Workspace(fixture: fixture)
        try ui.openEndpointCatalog(fixture.first)
        try ui.press("endpointCatalog.row.\(MinerEndpoint.info.id)")
        CompatibilityEndpointFixture.codes(info: 401, asic: 404)
        try ui.press("endpoint.info.run")
        try await ui.waitUntil(ui.readDiagnostics("info", expecting: "safe HTTP 401 message")) {
            ui.text("endpoint.info.status.detail")?.contains("HTTP 401") == true
        }
        #expect(ui.text("endpoint.info.status.detail")?.hasPrefix("The miner returned HTTP 401") == true)
        #expect(ui.find("endpoint.info.snapshot") == nil)
        #expect(!ui.strings.contains { $0.contains("RAW_PRIVATE") })
        #expect(CompatibilityEndpointFixture.requests.count == 1)

        CompatibilityEndpointFixture.codes(info: 200, asic: 404)
        CompatibilityEndpointFixture.endpointDetails(malformedInfo: true)
        try ui.press("endpoint.info.run")
        try await ui.waitUntil(ui.readDiagnostics("info", expecting: "unrecognized System info")) {
            ui.text("endpoint.info.status.detail")?.contains("couldn’t summarize") == true
        }
        #expect(ui.find("endpoint.info.rawResponse") == nil)
        #expect(!ui.strings.contains { $0.contains("RAW_PRIVATE") })
        #expect(CompatibilityEndpointFixture.requests.count == 2)

        try ui.press("workspace.back")
        try ui.press("endpointCatalog.row.\(MinerEndpoint.asic.id)")
        try ui.press("endpoint.asic.run")
        try await ui.waitUntil(ui.readDiagnostics("asic", expecting: "unsupported ASIC configuration")) {
            ui.text("endpoint.asic.status.detail")?.contains("HTTP 404") == true
        }
        #expect(ui.text("endpoint.asic.status.detail")?.contains("doesn’t expose this endpoint") == true)
        #expect(ui.find("endpoint.asic.model") == nil)
        #expect(CompatibilityEndpointFixture.requests == ["GET \(fixture.first.address)/api/system/info",
                                                            "GET \(fixture.first.address)/api/system/info",
                                                            "GET \(fixture.first.address)/api/system/asic"])
    }

    @Test func scoreboardShowsOnlyRankedDifficultyAndShareTimeAfterAnExplicitRead() async throws {
        let fixture = Fixture()
        let ui = Workspace(fixture: fixture)
        try ui.openEndpointCatalog(fixture.first)
        try ui.enterEndpointSearch("best-share")
        #expect(ui.text("endpointCatalog.count") == "1 operation")
        try ui.press("endpointCatalog.row.\(MinerEndpoint.scoreboard.id)")
        #expect(ui.text("endpoint.scoreboard.title") == "Best-share scoreboard")
        #expect(ui.text("endpoint.scoreboard.request") == MinerEndpoint.scoreboard.id)
        #expect(ui.text("endpoint.scoreboard.target.masked") == "Hidden")
        #expect(ui.text("endpoint.scoreboard.status.title") == "No response yet")
        #expect(CompatibilityEndpointFixture.requests.isEmpty)

        let read = try ui.button("endpoint.scoreboard.run")
        #expect(read.accessibilityLabel() == "Read scoreboard")
        #expect(read.accessibilityPerformPress())
        _ = read.accessibilityPerformPress()
        try await ui.waitUntil(ui.readDiagnostics("scoreboard", expecting: "recorded shares")) {
            ui.text("endpoint.scoreboard.results") == "Recorded best shares"
        }
        #expect(ui.find("endpoint.scoreboard.share.1.rank")?.accessibilityLabel() == "Rank 1")
        #expect(ui.text("endpoint.scoreboard.share.1.difficulty") == "2.00M")
        #expect(ui.text("endpoint.scoreboard.share.1.coin") == "BCH")
        #expect(ui.text("endpoint.scoreboard.share.1.shareTime") == Date(timeIntervalSince1970: 1_700_000_000)
            .formatted(date: .abbreviated, time: .shortened))
        #expect(ui.text("endpoint.scoreboard.share.2.difficulty") == "50.00K")
        #expect(try ui.button("endpoint.scoreboard.run").accessibilityLabel() == "Read again")
        #expect(ui.find("endpoint.scoreboard.share.2.coin") == nil)
        #expect(ui.find("endpoint.scoreboard.rawResponse") == nil)
        #expect(!ui.strings.contains { $0.contains("RAW_PRIVATE") })
        #expect(CompatibilityEndpointFixture.requests == ["GET \(fixture.first.address)/api/system/scoreboard"])
        #expect(fixture.store.capabilities.reports.isEmpty && fixture.store.snapshots.isEmpty)

        ui.harness.layout(width: 640, height: 680, textScale: 1.75, probeMinimum: true)
        #expect(ui.text("endpoint.scoreboard.share.1.coin") == "BCH")
        #expect(ui.find("endpoint.scoreboard.share.2.shareTime") != nil)
        try ui.press("workspace.back")
        _ = read.accessibilityPerformPress()
        await Task.yield()
        #expect(try ui.endpointSearch().stringValue == "best-share")
        #expect(CompatibilityEndpointFixture.requests.count == 1)
    }

    @Test func scoreboardDistinguishesEmptyFromUnrecognizedAndUnsupportedWithoutFallback() async throws {
        let fixture = Fixture()
        let ui = Workspace(fixture: fixture)
        try ui.openEndpointCatalog(fixture.first)
        try ui.press("endpointCatalog.row.\(MinerEndpoint.scoreboard.id)")

        CompatibilityEndpointFixture.scoreboard("[]")
        try ui.press("endpoint.scoreboard.run")
        try await ui.waitUntil(ui.readDiagnostics("scoreboard", expecting: "empty scoreboard")) {
            ui.text("endpoint.scoreboard.status.title") == "No best shares yet"
        }
        #expect(ui.find("endpoint.scoreboard.results") == nil)
        #expect(CompatibilityEndpointFixture.requests.count == 1)

        CompatibilityEndpointFixture.scoreboard(#"[{"difficulty":"RAW_PRIVATE_INVALID"}]"#)
        try ui.press("endpoint.scoreboard.run")
        try await ui.waitUntil(ui.readDiagnostics("scoreboard", expecting: "unrecognized scoreboard")) {
            ui.text("endpoint.scoreboard.status.detail")?.contains("couldn’t summarize") == true
        }
        #expect(ui.find("endpoint.scoreboard.results") == nil)
        #expect(!ui.strings.contains { $0.contains("RAW_PRIVATE") })
        #expect(CompatibilityEndpointFixture.requests.count == 2)

        CompatibilityEndpointFixture.scoreboard("RAW_PRIVATE_NO_ROUTE", status: 404)
        try ui.press("endpoint.scoreboard.run")
        try await ui.waitUntil(ui.readDiagnostics("scoreboard", expecting: "unsupported scoreboard")) {
            ui.text("endpoint.scoreboard.status.detail")?.contains("HTTP 404") == true
        }
        #expect(ui.text("endpoint.scoreboard.status.detail")?.contains("doesn’t expose this endpoint") == true)
        #expect(!ui.strings.contains { $0.contains("RAW_PRIVATE") })
        #expect(CompatibilityEndpointFixture.requests == Array(repeating: "GET \(fixture.first.address)/api/system/scoreboard", count: 3))
    }

    @Test func scoreboardRejectsOversizedAndInvalidRepliesWithoutTruncating() {
        func payload(count: Int, difficulty: String = "0") -> Data {
            let share = #"{"difficulty":\#(difficulty),"job_id":"fixture","extranonce2":"fixture","ntime":1700000000,"nonce":"fixture","version_bits":"fixture"}"#
            return Data(("[" + Array(repeating: share, count: count).joined(separator: ",") + "]").utf8)
        }
        let maximumRows = MinerScoreboardResponse.desktopRows(in: payload(count: 128))
        #expect(maximumRows?.count == 128)
        #expect(maximumRows?.first?.difficulty == 0)
        #expect(MinerScoreboardResponse.desktopRows(in: payload(count: 129)) == nil)
        for difficulty in ["-1", "1e300", "1e-300"] {
            #expect(MinerScoreboardResponse.desktopRows(in: payload(count: 1, difficulty: difficulty)) == nil)
        }

        var maximumBytes = payload(count: 1)
        maximumBytes.append(Data(repeating: 0x20, count: 1_048_576 - maximumBytes.count))
        #expect(MinerScoreboardResponse.desktopRows(in: maximumBytes)?.count == 1)
        maximumBytes.append(0x20)
        #expect(MinerScoreboardResponse.desktopRows(in: maximumBytes) == nil)
    }

    @Test func themeReadsOnlyTheSelectedAppearanceAndNeverOffersTheThemeWrite() async throws {
        let fixture = Fixture()
        let ui = Workspace(fixture: fixture)
        try ui.openEndpointCatalog(fixture.first)
        try ui.enterEndpointSearch("/api/theme")
        #expect(ui.text("endpointCatalog.count") == "2 operations")
        #expect(ui.text("endpointCatalog.operation.\(MinerEndpoint.updateTheme.id)") == "Update theme")
        #expect(ui.find("endpointCatalog.row.\(MinerEndpoint.updateTheme.id)") == nil)
        try ui.press("endpointCatalog.row.\(MinerEndpoint.theme.id)")
        #expect(ui.text("endpoint.theme.title") == "Miner web theme")
        #expect(ui.text("endpoint.theme.request") == "GET /api/theme")
        #expect(ui.text("endpoint.theme.target.masked") == "Hidden")
        #expect(ui.text("endpoint.theme.status.title") == "No response yet")
        #expect(CompatibilityEndpointFixture.requests.isEmpty)

        ui.harness.layout(width: 1280, height: 912, textScale: 1, probeMinimum: true)
        let read = try ui.button("endpoint.theme.run")
        #expect(read.accessibilityLabel() == "Read theme")
        #expect(read.accessibilityPerformPress())
        _ = read.accessibilityPerformPress()
        try await ui.waitUntil { ui.text("endpoint.theme.summary") == "Reported appearance" }
        #expect(ui.text("endpoint.theme.scheme.value") == "Dark")
        #expect(ui.text("endpoint.theme.primary.value") == "#FED")
        #expect(ui.text("endpoint.theme.primaryText.value") == "#1234")
        #expect(ui.text("endpoint.theme.highlight.value") == "#abcdef80")
        #expect(ui.find("endpoint.theme.highlightText.value") == nil)
        #expect(ui.find("endpoint.theme.rawResponse") == nil)
        #expect(!ui.strings.contains { $0.contains("RAW_PRIVATE") })
        #expect(CompatibilityEndpointFixture.requests == ["GET \(fixture.first.address)/api/theme"])
        #expect(fixture.store.capabilities.reports.isEmpty && fixture.store.snapshots.isEmpty)

        ui.harness.layout(width: 640, height: 680, textScale: 1.75, probeMinimum: true)
        #expect(ui.text("endpoint.theme.primary.value") == "#FED")
        #expect(ui.text("endpoint.theme.highlight.value") == "#abcdef80")
        try ui.press("workspace.back")
        _ = read.accessibilityPerformPress()
        await Task.yield()
        #expect(try ui.endpointSearch().stringValue == "/api/theme")
        #expect(CompatibilityEndpointFixture.requests.count == 1)
    }

    @Test func themeFailureHidesPreviousSwatchesAndNeverRetriesAutomatically() async throws {
        let fixture = Fixture()
        let ui = Workspace(fixture: fixture)
        try ui.openEndpointCatalog(fixture.first)
        try ui.press("endpointCatalog.row.\(MinerEndpoint.theme.id)")
        try ui.press("endpoint.theme.run")
        try await ui.waitUntil(ui.readDiagnostics("theme", expecting: "initial appearance")) {
            ui.text("endpoint.theme.scheme.value") == "Dark"
        }
        #expect(try ui.button("endpoint.theme.run").accessibilityLabel() == "Read again")

        CompatibilityEndpointFixture.theme(#"{"colorScheme":"RAW_PRIVATE_SCHEME","primaryColor":"https://RAW_PRIVATE"}"#)
        try ui.press("endpoint.theme.run")
        try await ui.waitUntil(ui.readDiagnostics("theme", expecting: "malformed response")) {
            ui.text("endpoint.theme.status.detail")?.contains("recognized color scheme or hex swatch") == true
        }
        #expect(ui.find("endpoint.theme.summary") == nil)
        #expect(ui.find("endpoint.theme.primary.value") == nil)
        #expect(!ui.strings.contains { $0.contains("RAW_PRIVATE") })
        #expect(try ui.button("endpoint.theme.run").accessibilityLabel() == "Retry read")
        #expect(CompatibilityEndpointFixture.requests.count == 2)

        CompatibilityEndpointFixture.theme("RAW_PRIVATE_REPLY", status: 404)
        try ui.press("endpoint.theme.run")
        try await ui.waitUntil(ui.readDiagnostics("theme", expecting: "unsupported response")) {
            ui.text("endpoint.theme.status.detail")?.contains("HTTP 404") == true
        }
        #expect(ui.text("endpoint.theme.status.detail")?.contains("doesn’t expose this endpoint") == true)
        #expect(!ui.strings.contains { $0.contains("RAW_PRIVATE") })
        #expect(CompatibilityEndpointFixture.requests == Array(repeating: "GET \(fixture.first.address)/api/theme", count: 3))
    }

    @Test func themeSwatchesPreserveExplicitAlphaAndRejectNonHexOrOversizedReplies() {
        #expect(MinerThemeReading.swatchRGBA("#f0a") == 0xff00aaff)
        #expect(MinerThemeReading.swatchRGBA("#1234") == 0x11223344)
        #expect(MinerThemeReading.swatchRGBA("#112233") == 0x112233ff)
        #expect(MinerThemeReading.swatchRGBA("#ABCDEF00") == 0xabcdef00)
        for invalid in ["#", "#12345", "#123456789", "#fff none", "#１２３", "rgba(0,0,0,1)"] {
            #expect(MinerThemeReading.swatchRGBA(invalid) == nil)
        }
        let nested = Data(##"{"colorScheme":"WHITE","accentColors":{"--primary-color":"#dc1","--highlight-text-color":"#0000"}}"##.utf8)
        #expect(MinerThemeReading(data: nested)?.scheme == "white")
        #expect(MinerThemeReading(data: nested)?.primary == "#dc1")
        #expect(MinerThemeReading(data: nested)?.highlightText == "#0000")
        #expect(MinerThemeReading(data: Data("[]".utf8)) == nil)
        #expect(MinerThemeReading(data: Data("{}".utf8)) == nil)
        var maximumBytes = nested
        maximumBytes.append(Data(repeating: 0x20, count: 65_536 - maximumBytes.count))
        #expect(MinerThemeReading(data: maximumBytes)?.scheme == "white")
        maximumBytes.append(0x20)
        #expect(MinerThemeReading(data: maximumBytes) == nil)
    }
}
#endif
