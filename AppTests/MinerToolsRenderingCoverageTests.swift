import Foundation
import SwiftUI
import Testing
import HashFleetCore
@testable import HashFleet

/// Real tool bodies and public probe state. No request, import, clipboard, or write button is tapped.
@Suite(.serialized)
@MainActor
struct MinerToolsRenderingCoverageTests {
    @Test(arguments: MinerEndpoint.catalog.filter { !$0.isWebSocket })
    func endpointFormsDescribeTheirExactOperationWithoutExecuting(_ endpoint: MinerEndpoint) async throws {
        let fixture = try FleetRenderFixture()
        defer { fixture.cleanup() }
        let device = try #require(fixture.store.devices.first)
        let view = MinerEndpointView(device: device, store: fixture.store, endpoint: endpoint,
                                     insights: fixture.insights)
        #expect(!view.canWrite)
        #expect(view.resolvedEndpoint == endpoint)
        #expect(endpoint.id == "\(endpoint.method) \(endpoint.path)")
        let rendered = try await FleetViewRenderHarness.render(NavigationStack { view }, height: 2_400)
        #expect(view.model.response.isEmpty && !view.model.isRunning)
        #expect(view.pending == nil)
        #expect(view.model.capability == "Unverified on this firmware")
        #expect(fixture.store.capabilities.reports.isEmpty, "Rendering an endpoint must not imply or perform a capability check")
        if endpoint == .restart {
            #expect(rendered.visibleText.localizedCaseInsensitiveContains("Restart device"))
            #expect(rendered.visibleText.localizedCaseInsensitiveContains("Restart is locked in demo mode"))
            #expect(rendered.visibleText.localizedCaseInsensitiveContains("Review restart"))
            if view.simpleCommandEffect == nil {
                #expect(rendered.recognizes("POST /api/system/restart", allowingLineWraps: true))
            }
            return
        }
        if endpoint == .info {
            #expect(rendered.visibleText.localizedCaseInsensitiveContains("Read system info"))
            #expect(rendered.visibleText.localizedCaseInsensitiveContains("System info reads are disabled in demo mode"))
            return
        }

        // Specialized endpoint pages intentionally replace the former generic method/path/action
        // form. Each catalog case still proves its exact route through the resolved endpoint model,
        // while these pixel assertions require that its own operation and safety/capability state
        // remain visible. No read or write is invoked by mounting the page.
        let operation: String
        let restriction: String
        switch endpoint {
        case .info, .restart:
            Issue.record("The endpoint-specific contract above must handle info and restart")
            return
        case .asic:
            operation = "Read configuration"
            restriction = "Configuration reads are unavailable in demo mode"
        case .statistics:
            operation = "Read statistics"
            restriction = "Statistics reads are unavailable in demo mode"
        case .dashboardStatistics:
            if MinerFirmwareAdapter(device: device).statisticsReadPath(for: .dashboardStatistics) == nil {
                operation = "Dashboard statistics unavailable"
                restriction = "This miner’s driver provides its readings on Miner Detail"
            } else {
                operation = "Read dashboard statistics"
                restriction = "Statistics reads are unavailable in demo mode"
            }
        case .scoreboard:
            operation = "Read scoreboard"
            restriction = "Scoreboard reads are unavailable in demo mode"
        case .wifiScan:
            operation = "Scan networks"
            restriction = "Scanning is unavailable in demo mode"
        case .logs:
            operation = "Read logs"
            restriction = "Log reads are unavailable in demo mode"
        case .identify:
            operation = "Locate this miner"
            restriction = "Identify requests are locked in demo mode"
        case .pause:
            operation = "Hashing will stop"
            restriction = "Pause requests are locked in demo mode"
        case .resume:
            operation = "Start hashing again"
            restriction = "Resume requests are locked in demo mode"
        case .dismissBlockFound:
            operation = "Clear the miner's alert"
            restriction = "Alert dismissal is locked in demo mode"
        case .settings:
            operation = "Settings JSON"
            restriction = "Settings updates are locked in demo mode"
        case .boot:
            operation = "Firmware partitions"
            restriction = "Boot changes are locked in demo mode"
        case .updatePool:
            operation = "Replacement JSON"
            restriction = "Pool updates are locked in demo mode"
        case .deletePool:
            operation = "Delete request"
            restriction = "Pool deletion is locked in demo mode"
        case .otaFirmware:
            operation = "Firmware OTA update"
            restriction = "upload locked"
        case .otaWWW:
            operation = "Upload web interface"
            restriction = "upload locked"
        case .theme:
            operation = "Read theme"
            restriction = "Theme reads are unavailable in demo mode"
        case .updateTheme:
            operation = "Theme JSON"
            restriction = "Theme updates are unavailable in demo mode"
        case .recovery:
            operation = "Read recovery page"
            restriction = "Recovery reads are unavailable in demo mode"
        case .options:
            operation = "Check capabilities"
            restriction = "Preflight checks are unavailable in demo mode"
        case .logWebSocket, .liveWebSocket:
            Issue.record("WebSocket endpoints are covered by livePanelsRemainDisconnectedInDemo")
            return
        }
        #expect(rendered.visibleText.localizedCaseInsensitiveContains(operation), "Missing operation cue for \(endpoint.id): \(operation)")
        #expect(rendered.visibleText.localizedCaseInsensitiveContains(restriction), "Missing endpoint-specific lock/capability cue for \(endpoint.id): \(restriction)")
        if view.needsJSON, endpoint != .boot {
            #expect(rendered.visibleText.localizedCaseInsensitiveContains("JSON request body")
                    || rendered.visibleText.localizedCaseInsensitiveContains("Settings JSON")
                    || rendered.visibleText.localizedCaseInsensitiveContains("Replacement JSON")
                    || rendered.visibleText.localizedCaseInsensitiveContains("Theme JSON"))
        }
        if view.isPool {
            #expect((0...7).contains(view.poolSlot))
            #expect(view.resolvedEndpoint.path == "/api/system/pools/\(view.poolSlot)")
            if case .deletePool = endpoint {
                #expect(rendered.visibleText.localizedCaseInsensitiveContains("Reassign the Primary or Fallback pool before deleting this slot"))
                #expect(rendered.visibleText.localizedCaseInsensitiveContains("Review slot deletion"))
            } else {
                #expect(rendered.visibleText.localizedCaseInsensitiveContains("This replaces the entire slot. Omitted fields use firmware defaults"))
                #expect(rendered.visibleText.localizedCaseInsensitiveContains("Review slot replacement"))
            }
        }
        if view.isBinary {
            #expect(rendered.visibleText.localizedCaseInsensitiveContains("Check the board and firmware before updating"))
            if endpoint == .otaFirmware {
                #expect(rendered.visibleText.localizedCaseInsensitiveContains("Verify image compatibility"))
            } else {
                #expect(rendered.visibleText.localizedCaseInsensitiveContains("compatible SPIFFS .bin image"))
            }
            #expect(rendered.visibleText.localizedCaseInsensitiveContains("Review the file and type APPLY to start the upload"))
        }
        if endpoint == .statistics {
            #expect(rendered.visibleText.localizedCaseInsensitiveContains("Columns (optional)"))
        }
    }

    @Test func endpointCatalogSeparatesReadsAndWritesAndNeverInventsSupport() async throws {
        let fixture = try FleetRenderFixture()
        defer { fixture.cleanup() }
        let device = try #require(fixture.store.devices.first)
        let view = MinerEndpointCatalogView(device: device, store: fixture.store, insights: fixture.insights)
        let rendered = try await FleetViewRenderHarness.render(NavigationStack { view }, height: 7_800)
        #expect(rendered.visibleText.contains("Endpoint explorer"))
        #expect(rendered.visibleText.contains("Firmware-dependent capabilities"))
        #expect(rendered.visibleText.contains("Demo mode previews operations without sending requests"))
        #expect(rendered.visibleText.contains("Writes always require exact review"))
        #expect(rendered.visibleText.contains("Read endpoints"))
        #expect(rendered.visibleText.contains("Write endpoints"))
        #expect(rendered.visibleText.contains("Support: unverified on this firmware"))
        #expect(!rendered.visibleText.contains("Detected miner-compatible API"))
        #expect(fixture.store.capabilities.reports.isEmpty)
    }

    @Test func compatibilityDistinguishesSampleUncheckedAndFailedRead() async throws {
        let fixture = try FleetRenderFixture()
        defer { fixture.cleanup() }
        let device = try #require(fixture.store.devices.first)
        let sample = try await FleetViewRenderHarness.render(NavigationStack {
            MinerCompatibilityView(device: device, store: fixture.store, insights: fixture.insights)
        }, height: 2_200)
        #expect(sample.visibleText.contains("Demo preview"))
        #expect(sample.visibleText.contains("Checking is disabled in demo mode"))
        #expect(fixture.store.capabilities.reports.isEmpty)

        fixture.store.isDemo = false
        let unchecked = try await FleetViewRenderHarness.render(NavigationStack {
            MinerCompatibilityView(device: device, store: fixture.store, insights: fixture.insights)
        }, height: 2_200)
        #expect(unchecked.visibleText.contains("Not checked yet"))
        #expect(fixture.store.capabilities.reports.isEmpty, "Opening the screen must not probe a miner")

        await fixture.store.capabilities.check(device: device, isDemo: false)
        let report = try #require(fixture.store.capabilities.reports[device.id])
        #expect(report.infoStatus.isFailed)
        #expect(report.asicStatus.isFailed)
        let failed = try await FleetViewRenderHarness.render(NavigationStack {
            MinerCompatibilityView(device: device, store: fixture.store, insights: fixture.insights)
        }, height: 2_200)
        #expect(failed.visibleText.contains("Check incomplete"))
        #expect(failed.visibleText.contains("Support for both is still unknown."))
        #expect(failed.visibleText.contains("Try again"))
        #expect(sample.pngData != failed.pngData)
        fixture.store.capabilities.reset()
        #expect(fixture.store.capabilities.reports.isEmpty)
    }

    @Test(arguments: [false, true])
    func customEditorKeepsDraftLocalAndDisplaysItsActualLock(_ demo: Bool) async throws {
        let fixture = try FleetRenderFixture()
        defer { fixture.cleanup() }
        let device = try #require(fixture.store.devices.first)
        var staged = 0
        let json = "{\"frequency\":550,\"fixture_custom\":{\"enabled\":true}}"
        let view = MinerCustomJSONView(device: device, isDemo: demo, isOffline: !demo, initialJSON: json) { _ in
            staged += 1
        }
        let rendered = try await FleetViewRenderHarness.render(NavigationStack { view }, height: 1_800)
        #expect(rendered.visibleText.contains("Request JSON editor"))
        #expect(rendered.visibleText.contains("JSON payload"))
        #expect(rendered.visibleText.contains("fixture_custom"))
        #expect(rendered.visibleText.contains("type APPLY to send the request"))
        let notice = demo ? "sending locked" : "Miner is offline or stale. Settings are read-only"
        #expect(rendered.visibleText.contains(notice))
        #expect(staged == 0)
    }

    @Test(arguments: [false, true])
    func collapsedDiagnosticsShowMissingReadingsWithoutClaimingExpandedSections(_ reported: Bool) async throws {
        let raw: [String: JSONValue] = reported
            ? ["hashRate": .number(1_250), "temp": .number(53), "fanrpm": .number(2_860)] : [:]
        let model = MinerDiagnosticsModel(info: MinerInfo(raw: raw))
        let rendered = try await FleetViewRenderHarness.render(MinerDiagnosticsView(model: model))
        #expect(rendered.visibleText.contains("Miner Diagnostics"))
        #expect(rendered.visibleText.contains("Telemetry, clocks, cooling, energy & pool state"))
        #expect(!rendered.visibleText.contains("SYSTEM & FIRMWARE"))
        if reported {
            #expect(model.hashrate.currentHashrateGHs == 1_250)
            #expect(model.thermal.primaryChipTempCelsius == 53)
            #expect(!rendered.visibleText.contains("Hashrate was not reported"))
        } else {
            #expect(model.hashrate.currentHashrateGHs == nil)
            #expect(rendered.visibleText.contains("Hashrate was not reported in the latest reading"))
            #expect(rendered.visibleText.contains("Chip temperature was not reported by the firmware"))
        }
    }

    @Test(arguments: [MinerEndpoint.liveWebSocket, .logWebSocket])
    func livePanelsRemainDisconnectedInDemo(_ endpoint: MinerEndpoint) async throws {
        let fixture = try FleetRenderFixture()
        defer { fixture.cleanup() }
        let device = try #require(fixture.store.devices.first)
        let view = MinerLiveView(device: device, isDemo: true, initialEndpoint: endpoint)
        let rendered = try await FleetViewRenderHarness.render(NavigationStack { view }, height: 1_800)
        #expect(rendered.visibleText.contains(endpoint.path))
        #expect(rendered.visibleText.contains("Live connections are off in demo mode"))
        #expect(rendered.visibleText.contains(endpoint == .logWebSocket ? "No logs yet" : "No frames yet"))
        #expect(!rendered.visibleText.contains("Connected"))
    }
}
