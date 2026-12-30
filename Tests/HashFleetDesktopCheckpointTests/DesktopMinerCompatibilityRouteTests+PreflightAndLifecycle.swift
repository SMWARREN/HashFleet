#if os(macOS)
import AppKit
import AppKitBackend
import HashFleetCore
import SwiftCrossUI
import Testing
import os
@testable import HashFleetDesktopCompatibility

extension DesktopMinerCompatibilityRouteTests {
    @Test func preflightChecksOnlyTheSelectedMinerAndShowsOnlyRecognizedHeaders() async throws {
        let fixture = Fixture()
        let ui = Workspace(fixture: fixture)
        try ui.openEndpointCatalog(fixture.second)
        try ui.enterEndpointSearch("OPTIONS capabilities")
        #expect(ui.text("endpointCatalog.count") == "1 operation")
        try ui.press("endpointCatalog.row.\(MinerEndpoint.options.id)")
        #expect(ui.text("endpoint.preflight.title") == "API preflight capabilities")
        #expect(ui.text("endpoint.preflight.request") == "OPTIONS /api/system/info")
        #expect(ui.text("endpoint.preflight.target.masked") == "Hidden")
        #expect(ui.text("endpoint.preflight.status.title") == "No response yet")
        #expect(CompatibilityEndpointFixture.requests.isEmpty)

        let check = try ui.button("endpoint.preflight.run")
        #expect(check.accessibilityLabel() == "Check capabilities")
        #expect(check.accessibilityPerformPress())
        _ = check.accessibilityPerformPress()
        try await ui.waitUntil(ui.readDiagnostics("preflight", expecting: "recognized capability values")) {
            ui.text("endpoint.preflight.header.methods") == "GET, OPTIONS"
        }
        #expect(try ui.button("endpoint.preflight.run").accessibilityLabel() == "Check again")
        #expect(ui.text("endpoint.preflight.result") == "Preflight response")
        #expect(ui.text("endpoint.preflight.status") == "HTTP 200")
        #expect(ui.text("endpoint.preflight.header.browserMethods") == "GET, PATCH, OPTIONS")
        #expect(ui.text("endpoint.preflight.header.headers") == "Content-Type, Authorization")
        #expect(ui.text("endpoint.preflight.header.origin.masked") == "Hidden")
        #expect(ui.find("endpoint.preflight.responseBody") == nil)
        #expect(!ui.strings.contains { $0.contains("RAW_PRIVATE") || $0.contains("private-origin.invalid") })
        #expect(CompatibilityEndpointFixture.requests == ["OPTIONS \(fixture.second.address)/api/system/info"])

        ui.harness.layout(width: 640, height: 680, textScale: 1.75, probeMinimum: true)
        #expect(ui.text("endpoint.preflight.header.headers") == "Content-Type, Authorization")
        try ui.press("endpoint.preflight.header.origin.reveal")
        #expect(ui.text("endpoint.preflight.header.origin.value") == "https://private-origin.invalid:8443")
        #expect(ui.find("endpoint.preflight.header.origin.copy") == nil)
        try ui.press("endpoint.preflight.header.origin.hide")
        #expect(ui.text("endpoint.preflight.header.origin.masked") == "Hidden")
        #expect(!ui.strings.contains { $0.contains("private-origin.invalid") })
        try ui.press("workspace.back")
        #expect(try ui.endpointSearch().stringValue == "OPTIONS capabilities")
        #expect(CompatibilityEndpointFixture.requests.count == 1)
    }

    @Test func preflightDistinguishesMissingFilteredAndUnsupportedRepliesWithoutFallback() async throws {
        let fixture = Fixture()
        let ui = Workspace(fixture: fixture)
        try ui.openEndpointCatalog(fixture.first)
        try ui.press("endpointCatalog.row.\(MinerEndpoint.options.id)")

        CompatibilityEndpointFixture.preflight(status: 204)
        try ui.press("endpoint.preflight.run")
        try await ui.waitUntil(ui.readDiagnostics("preflight", expecting: "empty capability headers")) {
            ui.text("endpoint.preflight.noHeaders") == "No capability headers reported"
        }
        #expect(ui.text("endpoint.preflight.status") == "HTTP 204")
        #expect(try ui.button("endpoint.preflight.run").accessibilityLabel() == "Check again")

        CompatibilityEndpointFixture.preflight(status: 200, headers: [
            "Allow": "RAW_PRIVATE_METHOD",
            "Access-Control-Allow-Origin": "https://RAW_PRIVATE_USER:RAW_PRIVATE_PASSWORD@origin.invalid"
        ])
        try ui.press("endpoint.preflight.run")
        try await ui.waitUntil(ui.readDiagnostics("preflight", expecting: "filtered capability values")) {
            ui.text("endpoint.preflight.noHeaders") == "No recognized capability values"
        }
        #expect(ui.find("endpoint.preflight.header.origin.reveal") == nil)

        CompatibilityEndpointFixture.preflight(status: 405, headers: ["Allow": "GET"])
        try ui.press("endpoint.preflight.run")
        try await ui.waitUntil(ui.readDiagnostics("preflight", expecting: "unsupported status")) {
            ui.text("endpoint.preflight.status.detail")?.contains("HTTP 405") == true
        }
        #expect(ui.text("endpoint.preflight.status.title") == "Preflight check failed")
        #expect(ui.text("endpoint.preflight.status.detail")?.contains("doesn’t expose this endpoint") == true)
        #expect(ui.find("endpoint.preflight.result") == nil)
        #expect(try ui.button("endpoint.preflight.run").accessibilityLabel() == "Retry check")
        #expect(CompatibilityEndpointFixture.requests.count == 3)

        CompatibilityEndpointFixture.preflight(status: 307, headers: [
            "Location": "http://redirected-preflight.invalid/api/system/info"
        ])
        try ui.press("endpoint.preflight.run")
        try await ui.waitUntil(ui.readDiagnostics("preflight", expecting: "unfollowed redirect")) {
            ui.text("endpoint.preflight.status.detail")?.contains("HTTP 307") == true
        }
        #expect(ui.find("endpoint.preflight.result") == nil)
        #expect(!ui.strings.contains { $0.contains("RAW_PRIVATE") || $0.contains("redirected-preflight.invalid") })
        #expect(CompatibilityEndpointFixture.requests == Array(repeating: "OPTIONS \(fixture.first.address)/api/system/info", count: 4))
    }

    @Test func leavingPreflightCancelsAndCannotReplayThePreviousControl() async throws {
        let fixture = Fixture()
        let ui = Workspace(fixture: fixture)
        try ui.openEndpointCatalog(fixture.first)
        try ui.press("endpointCatalog.row.\(MinerEndpoint.options.id)")
        CompatibilityEndpointFixture.preflight(status: 200, suspend: true)
        let staleCheck = try ui.button("endpoint.preflight.run")
        try ui.press("endpoint.preflight.run")
        try await ui.waitUntil { CompatibilityEndpointFixture.requests.count == 1 }
        #expect(try ui.button("endpoint.preflight.run").accessibilityLabel() == "Checking…")
        #expect(CompatibilityEndpointFixture.cancelled == 0)
        try ui.press("workspace.back")
        try await ui.waitUntil { CompatibilityEndpointFixture.cancelled == 1 }
        try ui.press("endpointCatalog.row.\(MinerEndpoint.options.id)")
        _ = staleCheck.accessibilityPerformPress()
        await Task.yield()
        #expect(ui.text("endpoint.preflight.status.title") == "No response yet")
        #expect(ui.find("endpoint.preflight.result") == nil)
        #expect(CompatibilityEndpointFixture.requests == ["OPTIONS \(fixture.first.address)/api/system/info"])
    }

    @Test func preflightPresentationBoundsListsAndRejectsInvalidOrigins() {
        typealias Reading = MinerAPIPreflightReading
        #expect(Reading.safeValue("*", for: .origin) == "*")
        #expect(Reading.safeValue("null", for: .origin) == "null")
        #expect(Reading.safeValue("https://[2001:db8::1]:8443", for: .origin) == "https://[2001:db8::1]:8443")
        #expect(Reading.safeValue("*", for: .browserMethods) == "*")
        #expect(Reading.safeValue("*", for: .methods) == nil)
        #expect(Reading.safeValue("GET, get, GET, OPTIONS, RAW_PRIVATE_METHOD", for: .methods) == "GET, OPTIONS")
        #expect(Reading.safeValue("\tContent-Type, CONTENT-TYPE, RAW_PRIVATE_HEADER", for: .headers) == "Content-Type")
        #expect(Reading.safeValue("Content-Type\r\nAuthorization", for: .headers) == nil)
        #expect(Reading.safeValue(String(repeating: "GET,", count: 129), for: .methods) == nil)
        for raw in ["origin.invalid", "https://origin.invalid/", "https://origin.invalid/path", "https://origin.invalid?x=1",
                    "https://origin.invalid#x", "https://user@origin.invalid", "https://origin.invalid:443",
                    "https://origin.invalid\\", "https://%6frigin.invalid", "https://one.invalid, https://two.invalid"] {
            #expect(Reading.safeValue(raw, for: .origin) == nil)
        }
    }

    @Test func backCancelsTheSelectedGETAndModeOrIdentityChangeInvalidatesCapturedActions() async throws {
        let fixture = Fixture()
        CompatibilityEndpointFixture.codes(info: 200, asic: 200, suspend: true)
        let ui = Workspace(fixture: fixture)
        try ui.openEndpointCatalog(fixture.first)
        let staleRow = try ui.button("endpointCatalog.row.\(MinerEndpoint.info.id)")
        try ui.press("endpointCatalog.row.\(MinerEndpoint.info.id)")
        let staleRead = try ui.button("endpoint.info.run")
        try ui.press("endpoint.info.run")
        try await ui.waitUntil { CompatibilityEndpointFixture.requests.count == 1 }
        #expect(ui.text("endpoint.info.status.title") == "Waiting for the miner")
        try ui.press("workspace.back")
        try await ui.waitUntil { CompatibilityEndpointFixture.cancelled == 1 }
        _ = staleRead.accessibilityPerformPress()
        try ui.press("workspace.back")
        try ui.press("detail.endpointExplorer")
        _ = staleRow.accessibilityPerformPress()
        ui.layout()
        #expect(ui.text("endpointCatalog.title") == "Endpoint explorer")

        try ui.press("endpointCatalog.row.\(MinerEndpoint.info.id)")
        let beforeMode = try ui.button("endpoint.info.run")
        fixture.store.loadDemo()
        fixture.store.clearDemo()
        _ = beforeMode.accessibilityPerformPress() // Before a render or onDisappear can invalidate the control.
        ui.layout()
        #expect(ui.text("workspace.unavailable.title") == "Miner unavailable")

        try ui.openEndpointCatalog(fixture.first)
        try ui.press("endpointCatalog.row.\(MinerEndpoint.info.id)")
        let beforeMove = try ui.button("endpoint.info.run")
        var moved = fixture.first
        moved.address = "replacement-explorer.invalid"
        fixture.store.devices = [moved, fixture.second]
        _ = beforeMove.accessibilityPerformPress()
        ui.layout()
        #expect(ui.text("workspace.unavailable.title") == "Miner unavailable")
        try ui.openEndpointCatalog(moved)
        try ui.press("endpointCatalog.row.\(MinerEndpoint.info.id)")
        _ = beforeMode.accessibilityPerformPress()
        _ = beforeMove.accessibilityPerformPress()
        await Task.yield()
        ui.layout()
        #expect(ui.text("endpoint.info.status.title") == "No response yet")
        #expect(CompatibilityEndpointFixture.requests == ["GET \(fixture.first.address)/api/system/info"])
    }

    @Test func offlineDemoAndTCPInspectWithoutAllowingAnyEndpointRequest() async throws {
        let fixture = Fixture()
        let offline = Workspace(fixture: fixture, allowCheck: false)
        try offline.openEndpointCatalog(fixture.first)
        try offline.press("endpointCatalog.row.\(MinerEndpoint.info.id)")
        #expect(offline.text("endpoint.info.disabled") == "Reads require an active miner workspace.")
        #expect(offline.find("endpoint.info.target.reveal") == nil)
        _ = try offline.button("endpoint.info.run").accessibilityPerformPress()
        try offline.press("workspace.back")
        try offline.press("endpointCatalog.row.\(MinerEndpoint.options.id)")
        #expect(offline.text("endpoint.preflight.disabled") == "Reads require an active miner workspace.")
        #expect(offline.find("endpoint.preflight.target.reveal") == nil)
        _ = try offline.button("endpoint.preflight.run").accessibilityPerformPress()

        let ui = Workspace(fixture: fixture)
        fixture.store.loadDemo()
        ui.layout()
        let sample = try #require(fixture.store.visibleDevices.first { $0.kind == .espMiner })
        try ui.openEndpointCatalog(sample)
        for (endpoint, operation) in [(MinerEndpoint.asic, "asic"), (.scoreboard, "scoreboard"), (.theme, "theme"), (.options, "preflight")] {
            try ui.press("endpointCatalog.row.\(endpoint.id)")
            #expect(ui.text("endpoint.\(operation).disabled") == "Reads are disabled in demo mode.")
            _ = try ui.button("endpoint.\(operation).run").accessibilityPerformPress()
            try ui.press("workspace.back")
        }

        fixture.store.clearDemo()
        let known = MinerDevice(name: "Known TCP fixture", address: "known-tcp.invalid", firmwareFamily: "canaan")
        let portOnly = MinerDevice(name: "Port TCP fixture", address: "port-tcp.invalid:4028")
        let conflicting = MinerDevice(name: "Conflicting driver fixture", address: "conflicting-tcp.invalid", firmwareFamily: "bitaxe")
        fixture.store.devices = [known, portOnly, conflicting]
        fixture.store.snapshots[conflicting.id] = MinerSnapshot(info: MinerInfo(raw: ["firmwareFamily": .string(" LuxOS ")]),
                                                               updatedAt: .now)
        ui.layout()
        for device in [known, portOnly, conflicting] {
            try ui.openEndpointCatalog(device)
            #expect(ui.text("endpointCatalog.count") == "1 operation")
            #expect(ui.find("endpointCatalog.scope.All") == nil)
            #expect(ui.find("endpointCatalog.row.\(MinerEndpoint.info.id)") == nil)
            #expect(ui.find("endpointCatalog.row.\(MinerEndpoint.options.id)") == nil)
            #expect(ui.strings.contains("TCP"))
        }
        await Task.yield()
        #expect(CompatibilityEndpointFixture.requests.isEmpty)
    }
}
#endif
