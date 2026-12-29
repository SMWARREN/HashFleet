#if os(macOS)
import AppKit
import AppKitBackend
import HashFleetCore
import SwiftCrossUI
import Testing
import os
@testable import HashFleetDesktopCompatibility

@MainActor @Suite(.serialized)
struct DesktopMinerCompatibilityRouteTests {
    @Test func openingAndInspectingDoNotProbeThenOneTapRunsOnlyTheTwoOriginalReads() async throws {
        let fixture = Fixture()
        let ui = Workspace(fixture: fixture)
        try ui.open(fixture.first)
        #expect(ui.text("compatibility.title") == "Compatibility check")
        #expect(ui.text("compatibility.status") == "Not checked yet")
        #expect(ui.find("compatibility.results") == nil)
        try ui.press("compatibility.howItWorks")
        #expect(ui.strings.contains { $0.contains("GET /api/system/info and GET /api/system/asic") })
        #expect(CompatibilityEndpointFixture.requests.isEmpty)

        let check = try ui.button("compatibility.check")
        #expect(check.accessibilityPerformPress())
        _ = check.accessibilityPerformPress() // One job even before the disabled state is rendered.
        try await ui.waitUntil { ui.text("compatibility.status") == "Both reads supported" }
        #expect(CompatibilityEndpointFixture.requests.sorted() == expectedReads(fixture.first))
        #expect(ui.text("compatibility.infoStatus") == "Supported")
        #expect(ui.text("compatibility.asicStatus") == "Supported")
        #expect(ui.text("compatibility.identity.asic") == "Synthetic chip")
        #expect(ui.text("compatibility.identity.device") == "Not reported")
        #expect(ui.text("compatibility.checkedAt")?.hasPrefix("Checked ") == true)
        #expect(ui.find("compatibility.rawInfo") == nil)
        #expect(ui.find("compatibility.rawAsic") == nil)

        try ui.press("compatibility.identityMore")
        #expect(ui.text("compatibility.identity.hostname.masked") == "Hidden")
        #expect(!ui.strings.contains { $0.contains("private-compatibility-host") || $0.contains("RAW_PRIVATE") })
        try ui.press("compatibility.identity.hostname.reveal")
        #expect(ui.text("compatibility.identity.hostname.value") == "private-compatibility-host")
        try ui.press("compatibility.identityMore")
        try ui.press("compatibility.identityMore")
        #expect(ui.text("compatibility.identity.hostname.masked") == "Hidden")
        #expect(!ui.strings.contains { $0.contains("private-compatibility-host") || $0.contains("RAW_PRIVATE") })
        #expect(CompatibilityEndpointFixture.requests.sorted() == expectedReads(fixture.first))

        try ui.press("workspace.back")
        try ui.open(fixture.second)
        #expect(ui.text("compatibility.status") == "Not checked yet")
        #expect(ui.find("compatibility.identity") == nil)
        #expect(CompatibilityEndpointFixture.requests.sorted() == expectedReads(fixture.first))
        #expect(!ui.harness.window.isVisible)
    }

    @Test func authorizationAndServerFailuresAreNotUnsupportedAndRetryReplacesTheReport() async throws {
        let fixture = Fixture()
        CompatibilityEndpointFixture.codes(info: 401, asic: 503)
        let ui = Workspace(fixture: fixture)
        try ui.open(fixture.first)
        try ui.press("compatibility.check")
        try await ui.waitUntil { ui.text("compatibility.status") == "Check incomplete" }
        #expect(ui.text("compatibility.infoStatus") == "Could not check")
        #expect(ui.text("compatibility.asicStatus") == "Could not check")
        #expect(ui.text("compatibility.infoStatus.detail")?.hasPrefix("HTTP 401:") == true)
        #expect(ui.text("compatibility.asicStatus.detail")?.hasPrefix("HTTP 503:") == true)
        #expect(!ui.strings.contains { $0.contains("RAW_PRIVATE") })
        #expect(ui.find("compatibility.identity") == nil)

        CompatibilityEndpointFixture.codes(info: 200, asic: 404)
        try ui.press("compatibility.retry")
        try await ui.waitUntil { ui.text("compatibility.status") == "Partly supported" }
        #expect(ui.text("compatibility.infoStatus") == "Supported")
        #expect(ui.text("compatibility.asicStatus") == "Not supported")
        #expect(ui.text("compatibility.asicStatus.detail") == "Firmware returned HTTP 404.")
        #expect(ui.text("compatibility.identity.asic") == "Not reported")
        #expect(CompatibilityEndpointFixture.requests.sorted() == (expectedReads(fixture.first) + expectedReads(fixture.first)).sorted())
    }

    @Test func demoOfflineAndUnseenModeChangesNeverStartARequest() async throws {
        let fixture = Fixture()
        let offline = Workspace(fixture: fixture, allowCheck: false)
        try offline.open(fixture.first)
        #expect(offline.text("compatibility.status") == "Offline workspace")
        _ = try offline.button("compatibility.check").accessibilityPerformPress()

        let ui = Workspace(fixture: fixture)
        try ui.open(fixture.first)
        let staleCheck = try ui.button("compatibility.check")
        fixture.store.loadDemo()
        let sample = try #require(fixture.store.visibleDevices.first)
        _ = staleCheck.accessibilityPerformPress()
        ui.layout()
        #expect(ui.text("workspace.unavailable.title") == "Miner unavailable")
        try ui.open(sample)
        #expect(ui.text("compatibility.status") == "Demo preview")
        #expect(ui.text("compatibility.identity") == "Sample identity")
        #expect(ui.find("compatibility.results") == nil)
        _ = try ui.button("compatibility.check").accessibilityPerformPress()

        fixture.store.clearDemo()
        ui.layout()
        try ui.open(fixture.first)
        let beforeRoundTrip = try ui.button("compatibility.check")
        fixture.store.loadDemo()
        fixture.store.clearDemo()
        _ = beforeRoundTrip.accessibilityPerformPress()
        ui.layout()
        #expect(ui.text("workspace.unavailable.title") == "Miner unavailable")
        try ui.press("workspace.unavailable.back")
        try ui.open(fixture.first)
        _ = staleCheck.accessibilityPerformPress()
        _ = beforeRoundTrip.accessibilityPerformPress()
        await Task.yield()
        ui.layout()
        #expect(CompatibilityEndpointFixture.requests.isEmpty)
        #expect(fixture.store.capabilities.reports.isEmpty)
        #expect(ui.text("compatibility.status") == "Not checked yet")
    }

    @Test func leavingCancelsBothReadsAndChangingAnEndpointCannotReuseAReport() async throws {
        let fixture = Fixture()
        CompatibilityEndpointFixture.codes(info: 200, asic: 200, suspend: true)
        let ui = Workspace(fixture: fixture)
        try ui.open(fixture.first)
        try ui.press("compatibility.check")
        try await ui.waitUntil { CompatibilityEndpointFixture.requests.count == 2 }
        #expect(ui.text("compatibility.status") == "Checking…")
        try ui.press("workspace.back")
        try await ui.waitUntil { CompatibilityEndpointFixture.cancelled == 2 && fixture.store.capabilities.checking.isEmpty }
        #expect(fixture.store.capabilities.report(for: fixture.first) == nil)

        CompatibilityEndpointFixture.codes(info: 200, asic: 200)
        try ui.open(fixture.first)
        try ui.press("compatibility.check")
        try await ui.waitUntil { fixture.store.capabilities.report(for: fixture.first)?.isFullySupported == true }
        let previousCheck = try ui.button("compatibility.check")
        var moved = fixture.first
        moved.address = "replacement-compatibility.invalid"
        fixture.store.devices = [moved, fixture.second]
        _ = previousCheck.accessibilityPerformPress()
        ui.layout()
        #expect(ui.text("workspace.unavailable.title") == "Miner unavailable")
        try ui.press("workspace.unavailable.back")
        try ui.open(moved)
        _ = previousCheck.accessibilityPerformPress()
        await Task.yield()
        ui.layout()
        #expect(ui.text("compatibility.status") == "Not checked yet")
        #expect(ui.find("compatibility.results") == nil)
        #expect(CompatibilityEndpointFixture.requests.sorted() == (expectedReads(fixture.first) + expectedReads(fixture.first)).sorted())
    }

    @Test func generalSettingsUsesCheckedFirmwareValuesButDoesNotStartAReadOrWrite() async throws {
        let fixture = Fixture()
        let ui = Workspace(fixture: fixture)
        CompatibilityEndpointFixture.interval("45")
        try ui.open(fixture.first)
        try ui.press("compatibility.check")
        try await ui.waitUntil { ui.text("compatibility.status") == "Both reads supported" }
        try ui.press("workspace.back")
        try ui.press("detail.generalSettings")
        #expect(ui.text("settings.general.title") == "General")
        #expect(ui.text("settings.general.availability") == "Read only on Windows")
        #expect(ui.text("settings.general.source")?.hasPrefix("Last checked: ") == true)
        #expect(ui.text("settings.general.interval") == "45 seconds")
        #expect(ui.text("settings.general.retention") == "About 9 hours")
        #expect(ui.text("settings.general.hostname.masked") == "Hidden")
        #expect(ui.find("settings.general.saveHostname") == nil)
        #expect(ui.find("settings.general.saveInterval") == nil)
        #expect(!ui.strings.contains { $0.contains("private-compatibility-host") || $0.contains("RAW_PRIVATE") })
        try ui.press("settings.general.hostname.reveal")
        #expect(ui.text("settings.general.hostname.value") == "private-compatibility-host")
        try ui.press("settings.general.historyHelp")
        #expect(ui.strings.contains { $0.contains("Realtime miner readings setting is separate") })
        try ui.press("settings.general.historyHelp")
        #expect(!ui.strings.contains { $0.contains("Realtime miner readings setting is separate") })
        #expect(CompatibilityEndpointFixture.requests.sorted() == expectedReads(fixture.first))

        try ui.press("workspace.back")
        try ui.press("detail.generalSettings")
        #expect(ui.text("settings.general.hostname.masked") == "Hidden")
        var moved = fixture.first
        moved.address = "new-general-fixture.invalid"
        fixture.store.devices = [moved, fixture.second]
        ui.layout()
        #expect(ui.text("workspace.unavailable.title") == "Miner unavailable")
        try ui.press("workspace.unavailable.back")
        try ui.press("detail.generalSettings")
        #expect(ui.text("settings.general.interval") == "Not reported")
        #expect(ui.text("settings.general.hostname") == "Not reported")
        #expect(CompatibilityEndpointFixture.requests.sorted() == expectedReads(fixture.first))
    }

    @Test func generalSettingsDistinguishesDisabledFromInvalidAndMissingFirmwareValues() async throws {
        let fixture = Fixture()
        let ui = Workspace(fixture: fixture)

        try ui.open(fixture.first)
        let values: [String?] = ["0", "1.5", "65536", nil]
        for (index, raw) in values.enumerated() {
            CompatibilityEndpointFixture.interval(raw)
            try ui.press("compatibility.check")
            try await ui.waitUntil {
                fixture.store.capabilities.report(for: fixture.first)?.infoStatus == .supported
                    && CompatibilityEndpointFixture.requests.count == (index + 1) * 2
            }
            try ui.press("workspace.back")
            try ui.press("detail.generalSettings")
            #expect(ui.text("settings.general.interval") == (index == 0 ? "Disabled" : "Not reported"))
            #expect(ui.text("settings.general.retention") == (index == 0 ? "Logging off" : "Not reported"))
            #expect(ui.find("settings.general.saveInterval") == nil)
            try ui.press("workspace.back")
            try ui.press("detail.compatibility")
        }
        let expected = values.flatMap { _ in expectedReads(fixture.first) }
        #expect(CompatibilityEndpointFixture.requests.sorted() == expected.sorted())
    }

    @Test func displayUsesOnlyTheSelectedCompatibilityReadingAndReflowsAtLargeText() async throws {
        let fixture = Fixture()
        let ui = Workspace(fixture: fixture)
        try ui.press("sidebar.destination.miner-\(fixture.first.id)")
        try ui.press("detail.previewControls.settings")
        let obsoleteDisplay = try ui.button("settings.preview.display")
        try ui.press("settings.preview.display")
        #expect(ui.text("settings.display.title") == "Display")
        #expect(ui.text("settings.display.rotation") == "Not reported")
        #expect(ui.text("settings.display.source")?.contains("Use Check compatibility") == true)
        #expect(CompatibilityEndpointFixture.requests.isEmpty)

        try ui.press("workspace.back")
        try ui.press("workspace.back")
        try ui.press("detail.compatibility")
        CompatibilityEndpointFixture.displayDetails()
        try ui.press("compatibility.check")
        try await ui.waitUntil { ui.text("compatibility.status") == "Both reads supported" }
        try ui.press("workspace.back")
        try ui.press("detail.previewControls.settings")
        _ = obsoleteDisplay.accessibilityPerformPress()
        ui.layout()
        #expect(ui.find("settings.hubTitle") != nil && ui.find("settings.display.title") == nil)
        try ui.press("settings.preview.display")
        #expect(ui.text("settings.display.miner") == fixture.first.name)
        #expect(ui.text("settings.display.availability") == "Read only on Windows")
        #expect(ui.text("settings.display.source")?.hasPrefix("Last checked: ") == true)
        #expect(ui.text("settings.display.rotation") == "270°")
        #expect(ui.text("settings.display.inversion") == "Inverted")
        #expect(ui.text("settings.display.timeout") == "Always on")
        let rotation = try #require(ui.find("settings.display.rotation") as? NSTextField)
        let inversion = try #require(ui.find("settings.display.inversion") as? NSTextField)
        let timeout = try #require(ui.find("settings.display.timeout") as? NSTextField)
        #expect(rotation.accessibilityLabel() == "Screen rotation, 270°")
        #expect(inversion.accessibilityLabel() == "Screen colors, Inverted")
        #expect(timeout.accessibilityLabel() == "Display timeout, Always on")
        #expect(!rotation.isEditable && !inversion.isEditable && !timeout.isEditable)
        #expect(!ui.strings.contains { $0.contains("RAW_PRIVATE") || $0.hasPrefix("Save ") || $0.contains("Restart miner") })
        func origin(_ field: NSTextField) -> CGPoint { field.convert(field.bounds, to: ui.harness.root).origin }
        ui.harness.layout(width: 1390, height: 810, textScale: 1)
        #expect(origin(rotation).x < origin(inversion).x && origin(inversion).x < origin(timeout).x)
        #expect(origin(rotation).y == origin(inversion).y && origin(inversion).y == origin(timeout).y)
        ui.layout() // 1000 points at 175% text scale
        #expect(origin(rotation).x == origin(inversion).x && origin(inversion).x == origin(timeout).x)
        #expect(origin(rotation).y != origin(inversion).y && origin(inversion).y != origin(timeout).y)

        try ui.press("sidebar.destination.miner-\(fixture.second.id)")
        try ui.press("detail.previewControls.settings")
        try ui.press("settings.preview.display")
        #expect(ui.text("settings.display.miner") == fixture.second.name)
        #expect(ui.text("settings.display.rotation") == "Not reported")
        #expect(ui.text("settings.display.inversion") == "Not reported")
        #expect(ui.text("settings.display.timeout") == "Not reported")

        try ui.press("sidebar.destination.miner-\(fixture.first.id)")
        try ui.press("detail.previewControls.settings")
        try ui.press("settings.preview.display")
        #expect(ui.text("settings.display.rotation") == "270°")
        var moved = fixture.first
        moved.address = "display-relocated.fixture.invalid"
        fixture.store.devices = [moved, fixture.second]
        ui.layout()
        #expect(ui.text("workspace.unavailable.title") == "Miner unavailable")
        try ui.press("sidebar.destination.overview")
        try ui.press("sidebar.destination.miner-\(moved.id)")
        try ui.press("detail.previewControls.settings")
        try ui.press("settings.preview.display")
        #expect(ui.text("settings.display.source")?.contains("Use Check compatibility") == true)
        #expect(ui.text("settings.display.rotation") == "Not reported")
        #expect(ui.text("settings.display.inversion") == "Not reported")
        #expect(ui.text("settings.display.timeout") == "Not reported")
        #expect(CompatibilityEndpointFixture.requests.sorted() == expectedReads(fixture.first))
    }

    @Test func displayRejectsOldAddressesAndOffersNoTransportInOfflineOrDemoMode() throws {
        let fixture = Fixture()
        let ui = Workspace(fixture: fixture, allowCheck: false)
        try ui.press("sidebar.destination.miner-\(fixture.first.id)")
        try ui.press("detail.previewControls.settings")
        try ui.press("settings.preview.display")
        #expect(ui.text("settings.display.source") == "No display reading is available in this offline workspace.")
        var moved = fixture.first
        moved.address = "changed-display-fixture.invalid"
        fixture.store.devices = [moved, fixture.second]
        ui.layout()
        #expect(ui.text("workspace.unavailable.title") == "Miner unavailable")
        #expect(ui.find("settings.display.rotation") == nil)
        try ui.press("sidebar.destination.overview")

        let readOnly = MinerDevice(name: "Read-only firmware", address: "tcp-display-fixture.invalid", firmwareFamily: "braiins")
        fixture.store.devices.append(readOnly)
        ui.layout()
        try ui.press("sidebar.destination.miner-\(readOnly.id)")
        try ui.press("detail.previewControls.settings")
        #expect(ui.find("settings.preview.display") == nil)
        let savedDevices = fixture.store.devices
        fixture.store.loadDemo()
        let demo = try #require(fixture.store.devices.first)
        fixture.store.snapshots[demo.id] = MinerSnapshot(info: MinerInfo(raw: [
            "rotation": .integer(0), "invertscreen": .bool(false), "displayTimeout": .integer(0)
        ]))
        ui.layout()
        try ui.press("sidebar.destination.miner-\(demo.id)")
        try ui.press("detail.previewControls.settings")
        try ui.press("settings.preview.display")
        #expect(ui.text("settings.display.availability") == "DEMO · READ ONLY")
        #expect(ui.text("settings.display.source") == "This page shows simulated settings.")
        #expect(ui.text("settings.display.rotation") == "0°")
        #expect(ui.text("settings.display.inversion") == "Normal")
        #expect(ui.text("settings.display.timeout") == "Off")
        fixture.store.clearDemo()
        ui.layout()
        #expect(ui.find("settings.display.title") == nil)
        #expect(fixture.store.devices == savedDevices)
        #expect(CompatibilityEndpointFixture.requests.isEmpty)
    }

    @Test func displayReadingsNeverTruncateInvalidAnglesOrReplaceMissingValuesWithZero() {
        let valid = MinerDisplayReadings(raw: [
            "rotation": .string("180"), "invertscreen": .string("1"), "displayTimeout": .integer(65_535)
        ])
        #expect(valid.isComplete && valid.rotation == 180 && valid.inverted == true && valid.timeout == 65_535)
        let invalid = MinerDisplayReadings(raw: [
            "rotation": .number(90.9), "invertscreen": .integer(2), "displayTimeout": .number(-0.5)
        ])
        #expect(invalid.rotation == nil && invalid.inverted == nil && invalid.timeout == nil)
        let outOfBounds = MinerDisplayReadings(raw: ["rotation": .integer(360), "displayTimeout": .integer(65_536)])
        #expect(outOfBounds.rotation == nil && outOfBounds.inverted == nil && outOfBounds.timeout == nil)
        #expect(!MinerDisplayReadings(raw: [:]).isComplete)
    }

    @Test func ordinaryPoolsUsesEndpointBoundSettingsWithoutShowingCredentialsOrEditing() async throws {
        let fixture = Fixture()
        let ui = Workspace(fixture: fixture)
        try ui.press("sidebar.destination.miner-\(fixture.first.id)")
        try ui.press("detail.previewControls.settings")
        let obsoletePools = try ui.button("settings.preview.pools")
        try ui.press("settings.preview.pools")
        #expect(ui.text("settings.pools.title") == "Pools")
        #expect(ui.text("settings.pools.source")?.hasPrefix("No reading from this endpoint.") == true)
        #expect(ui.text("settings.pools.readOnly") == "Pool editing is not available on Windows yet.")
        #expect(ui.find("settings.pools.primary")?.accessibilityLabel()?.contains("Not reported") == true)
        #expect(CompatibilityEndpointFixture.requests.isEmpty)

        try ui.press("workspace.back")
        try ui.press("settings.preview.general")
        #expect(ui.text("settings.general.title") == "General")
        try ui.press("workspace.back")
        try ui.press("workspace.back")
        try ui.press("detail.compatibility")
        CompatibilityEndpointFixture.poolDetails()
        try ui.press("compatibility.check")
        try await ui.waitUntil { fixture.store.capabilities.report(for: fixture.first)?.infoStatus == .supported }
        try ui.press("workspace.back")
        try ui.press("detail.previewControls.settings")
        _ = obsoletePools.accessibilityPerformPress()
        ui.layout()
        #expect(ui.find("settings.hubTitle") != nil && ui.find("settings.pools.title") == nil)
        try ui.press("settings.preview.pools")
        let primary = try #require(ui.find("settings.pools.primary"))
        let fallback = try #require(ui.find("settings.pools.fallback"))
        #expect(primary.accessibilityLabel()?.hasPrefix("Primary pool, pool.fixture.invalid:3333") == true)
        // Preserve the original ConfiguredMiningPool label for an unsafe reported URL.
        #expect(fallback.accessibilityLabel() == "Fallback pool, Unrecognized pool host")
        #expect(!ui.strings.contains { $0.contains("backup.fixture.invalid") })
        #expect(!primary.acceptsFirstResponder && !fallback.acceptsFirstResponder)
        #expect(ui.text("settings.pools.source")?.hasPrefix("Last checked: ") == true)
        #expect(!ui.strings.contains { $0.contains("RAW_PRIVATE_POOL") })
        #expect(ui.find("settings.pool.review") == nil && ui.find("settings.pool.confirm") == nil)
        #expect(CompatibilityEndpointFixture.requests.sorted() == expectedReads(fixture.first))

        var moved = fixture.first
        moved.address = "different-pool-fixture.invalid"
        fixture.store.devices = [moved, fixture.second]
        ui.layout()
        #expect(ui.text("workspace.unavailable.title") == "Miner unavailable")
        try ui.press("workspace.back")
        try ui.press("workspace.back")
        try ui.press("detail.previewControls.settings")
        try ui.press("settings.preview.pools")
        #expect(ui.text("settings.pools.source")?.hasPrefix("No reading from this endpoint.") == true)
        #expect(!ui.strings.contains { $0.contains("pool.fixture.invalid") })
        #expect(CompatibilityEndpointFixture.requests.sorted() == expectedReads(fixture.first))
    }

    @Test func generalSettingsOfflineAndDemoDoNotOfferOrReplayEditorActions() throws {
        let fixture = Fixture()
        let ui = Workspace(fixture: fixture, allowCheck: false)
        try ui.press("sidebar.destination.miner-\(fixture.first.id)")
        let staleOpen = try ui.button("detail.generalSettings")
        try ui.press("detail.generalSettings")
        #expect(ui.text("settings.general.availability") == "Read only on Windows")
        #expect(ui.text("settings.general.source") == "No settings reading is available in this offline workspace.")
        #expect(ui.text("settings.general.retention") == "Not reported")
        fixture.store.loadDemo()
        ui.layout()
        #expect(ui.text("workspace.unavailable.title") == "Miner unavailable")
        _ = staleOpen.accessibilityPerformPress()
        ui.layout()
        #expect(ui.find("settings.general.title") == nil)

        let sample = try #require(fixture.store.visibleDevices.first { $0.kind == .espMiner })
        try ui.press("sidebar.destination.miner-\(sample.id)")
        try ui.press("detail.generalSettings")
        #expect(ui.text("settings.general.source") == "This page shows simulated settings.")
        #expect(ui.text("settings.general.interval") == "30 seconds")
        #expect(ui.text("settings.general.retention") == "About 6 hours")
        #expect(ui.find("settings.general.saveInterval") == nil)
        fixture.store.clearDemo()
        let readOnly = MinerDevice(name: "TCP fixture", address: "read-only-general.invalid", firmwareFamily: "braiins")
        let xmrig = MinerDevice(name: "XMRig fixture", address: "xmrig-general.invalid", kind: .xmrig)
        fixture.store.devices = [readOnly, xmrig]
        ui.layout()
        try ui.press("sidebar.destination.miner-\(readOnly.id)")
        #expect(ui.find("detail.generalSettings") == nil)
        let xmrigDetail = DesktopCompatibilityHarness(view: MinerDetailView(
            device: xmrig, store: fixture.store, insights: fixture.insights,
            onOpenGeneralSettings: { Issue.record("XMRig must not open ESP-Miner settings") }
        ))
        xmrigDetail.layout(width: 1000, height: 810, textScale: 1.75)
        #expect(ui.find("detail.readings", in: xmrigDetail.root) != nil)
        #expect(ui.find("detail.generalSettings", in: xmrigDetail.root) == nil)
        #expect(CompatibilityEndpointFixture.requests.isEmpty)
    }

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

    private func expectedReads(_ device: MinerDevice) -> [String] {
        ["GET \(device.address)/api/system/asic", "GET \(device.address)/api/system/info"]
    }

    private struct Host: View {
        let fixture: Fixture
        let allowCheck: Bool
        @State private var selection: FleetSidebarDestination? = .overview
        @State private var performance = DesktopPerformanceSession.Holder(session: .init(monitor: .init()))

        var body: some View {
            FleetSplitView(store: fixture.store, insights: fixture.insights, sidebarSelection: $selection,
                           allowsCompatibilityChecks: allowCheck, performance: performance.session)
        }
    }

    @MainActor private struct Workspace {
        let harness: DesktopCompatibilityHarness<Host>
        init(fixture: Fixture, allowCheck: Bool = true) {
            harness = DesktopCompatibilityHarness(
                view: Host(fixture: fixture, allowCheck: allowCheck), followsContentResize: true
            )
            layout()
        }
        func layout() { harness.layout(width: 1000, height: 810, textScale: 1.75) }
        func open(_ device: MinerDevice) throws {
            try press("sidebar.destination.miner-\(device.id)")
            try press("detail.compatibility")
        }
        func openEndpointCatalog(_ device: MinerDevice) throws {
            try press("sidebar.destination.miner-\(device.id)")
            try press("detail.endpointExplorer")
        }
        func endpointSearch() throws -> NSTextField {
            let field = try #require(find("endpointCatalog.search"))
            return try #require(views(in: field).compactMap { $0 as? NSTextField }.first { $0.isEditable })
        }
        func enterEndpointSearch(_ search: String) throws {
            let field = try endpointSearch()
            field.stringValue = search
            field.textDidChange(Notification(name: NSText.didChangeNotification, object: field))
            layout()
        }
        func press(_ id: String) throws {
            #expect(try button(id).accessibilityPerformPress())
            layout()
        }
        func button(_ id: String) throws -> NSCustomButton {
            try #require(find(id) as? NSCustomButton, "Missing native button \(id)")
        }
        func find(_ id: String, in root: NSView? = nil) -> NSView? {
            firstVisibleView(in: root ?? harness.root) { $0.accessibilityIdentifier() == id }
        }
        func text(_ id: String) -> String? {
            guard let view = find(id) else { return nil }
            return (firstVisibleView(in: view) { $0 is NSTextField } as? NSTextField)?.stringValue
        }
        private func firstVisibleView(in node: NSView, matching predicate: (NSView) -> Bool) -> NSView? {
            // Match the existing visible depth-first order without materializing the tree at every poll.
            guard !node.isHidden else { return nil }
            if predicate(node) { return node }
            for child in node.subviews {
                if let match = firstVisibleView(in: child, matching: predicate) { return match }
            }
            return nil
        }
        var strings: [String] {
            views(in: harness.root).flatMap { node in [(node as? NSTextField)?.stringValue, node.accessibilityLabel()].compactMap { $0 } }
        }
        private func views(in node: NSView) -> [NSView] { node.isHidden ? [] : [node] + node.subviews.flatMap(views) }
        func readDiagnostics(_ endpoint: String, expecting expected: String) -> String {
            let control = find("endpoint.\(endpoint).run")?.accessibilityLabel() ?? "absent"
            let status = text("endpoint.\(endpoint).status.title") ?? "absent"
            return "Expected \(expected): \(CompatibilityEndpointFixture.requests.count) requests, "
                + "\(CompatibilityEndpointFixture.cancelled) URLProtocol stops, control=\(control), title=\(status)"
        }
        func waitUntil(_ description: @autoclosure () -> String = "The expected offscreen state did not appear",
                       _ test: () -> Bool) async throws {
            let deadline = ContinuousClock.now + .seconds(3)
            repeat {
                // Observe the mounted controls without competing with the request and the renderer.
                if test() { return }
                try await Task.sleep(for: .milliseconds(15))
            } while ContinuousClock.now < deadline
            try #require(test(), Comment(rawValue: description()))
        }
    }

    @MainActor private final class Fixture {
        let first = MinerDevice(name: "First fixture", address: "first-compatibility.invalid")
        let second = MinerDevice(name: "Second fixture", address: "second-compatibility.invalid")
        let store: FleetStore
        let insights: MiningInsightsStore
        private let suite = "app.hashfleet.tests.desktop.compatibility.\(UUID())"
        private let session: URLSession

        init() {
            CompatibilityEndpointFixture.reset()
            let defaults = UserDefaults(suiteName: suite)!
            defaults.set(FleetPreferences.DashboardMode.full.rawValue, forKey: FleetPreferences.Keys.dashboardMode)
            defaults.set(false, forKey: FleetPreferences.Keys.externalData)
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [CompatibilityEndpointFixture.self]
            let session = URLSession(configuration: configuration)
            self.session = session
            store = FleetStore(defaults: defaults, session: session, achievementMerger: { _, _ in }, achievementDeletion: { _ in })
            store.preferences.telemetryStorageEnabled = false
            store.preferences.realtimeMonitoring = false
            store.devices = [first, second]
            store.persist()
            insights = MiningInsightsStore(session: session)
        }
        isolated deinit {
            session.invalidateAndCancel()
            store.defaults.removePersistentDomain(forName: suite)
        }
    }
}

/// Every request is intercepted. Only the named fixture and explicit read paths can succeed.
private final class CompatibilityEndpointFixture: URLProtocol {
    private struct PreflightReply: Sendable {
        let status: Int
        let headers: [String: String]
        let suspend: Bool
    }

    private struct State: Sendable {
        var requests: [String] = []
        var cancelled = 0
        var info = 200
        var asic = 200
        var suspend = false
        var interval: String?
        var endpointDetails = false
        var includesPoolDetails = false
        var includesDisplayDetails = false
        var malformedInfo = false
        var scoreboardStatus = 200
        var scoreboard = """
            [{"difficulty":50000,"job_id":"RAW_PRIVATE_LOW_JOB","extranonce2":"RAW_PRIVATE_NONCE",
              "ntime":1699999999,"nonce":"a1","version_bits":"b1","coin":"RAW_PRIVATE_COIN"},
             {"difficulty":2000000,"job_id":"RAW_PRIVATE_HIGH_JOB","extranonce2":"RAW_PRIVATE_NONCE",
              "ntime":1700000000,"nonce":"a2","version_bits":"b2","coin":" bch ","poolIndex":1}]
            """
        var themeStatus = 200
        var theme = """
            {"colorScheme":" DARK ", "primaryColor":" #FED ", "token":"RAW_PRIVATE_THEME_TOKEN",
             "accentColors":{"--primary-color":"#111","--primary-color-text":"#1234",
             "--highlight-bg":"#abcdef80","--highlight-text-color":"RAW_PRIVATE_THEME_VALUE"}}
            """
        var preflight = PreflightReply(status: 200, headers: [
            "allow": "GET, RAW_PRIVATE_METHOD, OPTIONS",
            "Access-Control-Allow-Methods": "GET, PATCH, OPTIONS",
            "Access-Control-Allow-Origin": "https://private-origin.invalid:8443",
            "ACCESS-CONTROL-ALLOW-HEADERS": "content-type, authorization, RAW_PRIVATE_HEADER",
            "X-Private-Response": "RAW_PRIVATE_UNRELATED_HEADER"
        ], suspend: false)
    }
    private static let state = OSAllocatedUnfairLock(initialState: State())
    static var requests: [String] { state.withLock { $0.requests } }
    static var cancelled: Int { state.withLock { $0.cancelled } }
    static func reset() { state.withLock { $0 = State() } }
    static func interval(_ value: String?) { state.withLock { $0.interval = value } }
    static func poolDetails() { state.withLock { $0.includesPoolDetails = true } }
    static func displayDetails() { state.withLock { $0.includesDisplayDetails = true } }
    static func endpointDetails(malformedInfo: Bool = false) {
        state.withLock {
            $0.endpointDetails = true
            $0.malformedInfo = malformedInfo
        }
    }
    static func codes(info: Int, asic: Int, suspend: Bool = false) {
        state.withLock {
            $0.info = info
            $0.asic = asic
            $0.suspend = suspend
        }
    }

    static func scoreboard(_ payload: String, status: Int = 200) {
        state.withLock {
            $0.scoreboard = payload
            $0.scoreboardStatus = status
        }
    }

    static func theme(_ payload: String, status: Int = 200) {
        state.withLock {
            $0.theme = payload
            $0.themeStatus = status
        }
    }

    static func preflight(status: Int, headers: [String: String] = [:], suspend: Bool = false) {
        state.withLock { $0.preflight = .init(status: status, headers: headers, suspend: suspend) }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let request = self.request
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let (status, suspend, interval, endpointDetails, malformedInfo, payloadOverride, preflight) = Self.state.withLock { state in
            state.requests.append("\(request.httpMethod ?? "") \(url.host ?? "")\(url.path)")
            let (status, payload): (Int, String?) = switch url.path {
            case "/api/system/info": (state.info, state.includesPoolDetails ? Self.poolInfo : (state.includesDisplayDetails ? Self.displayInfo : nil))
            case "/api/system/asic": (state.asic, nil)
            case "/api/system/scoreboard": (state.scoreboardStatus, state.scoreboard)
            case "/api/theme": (state.themeStatus, state.theme)
            default: (404, nil)
            }
            return (status, state.suspend, state.interval, state.endpointDetails, state.malformedInfo, payload, state.preflight)
        }
        let isPreflight = request.httpMethod == "OPTIONS" && url.path == "/api/system/info"
            && ["first-compatibility.invalid", "second-compatibility.invalid"].contains(url.host)
        let isExistingRead = request.httpMethod == "GET" && url.host == "first-compatibility.invalid"
            && ["/api/system/info", "/api/system/asic", "/api/system/scoreboard", "/api/theme"].contains(url.path)
        guard isPreflight || isExistingRead, url.scheme == "http", url.query == nil,
              request.httpBody == nil, request.httpBodyStream == nil,
              request.value(forHTTPHeaderField: "Authorization") == nil else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        if isPreflight {
            guard url.fragment == nil, url.user == nil, url.password == nil,
                  !request.httpShouldHandleCookies,
                  ["Cookie", "Content-Type", "Origin", "Access-Control-Request-Method", "Access-Control-Request-Headers"]
                    .allSatisfy({ request.value(forHTTPHeaderField: $0) == nil }) else {
                client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
                return
            }
            if preflight.suspend { return }
            let response = HTTPURLResponse(url: url, statusCode: preflight.status, httpVersion: "HTTP/1.1",
                headerFields: preflight.headers)!
            if let location = preflight.headers["Location"], let destination = URL(string: location) {
                var redirect = request
                redirect.url = destination
                client?.urlProtocol(self, wasRedirectedTo: redirect, redirectResponse: response)
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            if preflight.status != 204 { client?.urlProtocol(self, didLoad: Data("RAW_PRIVATE_PREFLIGHT_BODY".utf8)) }
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        if suspend { return }
        let payload: String = if status != 200 {
            "RAW_PRIVATE_FAILURE"
        } else if let payloadOverride {
            payloadOverride
        } else if url.path == "/api/system/info" {
            malformedInfo ? #"{"unexpected":"RAW_PRIVATE_SHAPE"}"# :
                #"{"version":"fixture-1.0","hostname":"private-compatibility-host","poolPassword":"RAW_PRIVATE_PASSWORD","token":"RAW_PRIVATE_TOKEN""#
                + (interval.map { ",\"statsFrequency\":\($0)" } ?? "")
                + (endpointDetails ? #", "hashRate":1250, "temp":47, "power":11.5"# : "") + "}"
        } else if endpointDetails {
            #"{"asicModel":"Synthetic chip","asicCount":2,"defaultFrequency":500,"frequencyOptions":[400,500],"unknown":"RAW_PRIVATE_ASIC"}"#
        } else {
            #"{"asicModel":"Synthetic chip","unknown":{"opaque":"RAW_PRIVATE_ASIC"}}"#
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(payload.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() { Self.state.withLock { $0.cancelled += 1 } }

    private static let poolInfo = """
        {"version":"fixture-1.0","hostname":"pool-route-fixture","hashRate":1250,
         "stratumURL":"pool.fixture.invalid","stratumPort":3333,"stratumUser":"RAW_PRIVATE_POOL_WALLET",
         "stratumPassword":"RAW_PRIVATE_POOL_PASSWORD","fallbackStratumURL":"stratum+tcp://RAW_PRIVATE_POOL_USER:RAW_PRIVATE_POOL_PASSWORD@backup.fixture.invalid",
         "fallbackStratumPort":4444,"isUsingFallbackStratum":false}
        """
    private static let displayInfo = """
        {"version":"fixture-1.0","hashRate":1250,"rotation":270,"invertscreen":true,"displayTimeout":-1,
         "token":"RAW_PRIVATE_DISPLAY","hostname":"RAW_PRIVATE_DISPLAY_HOST"}
        """
}
#endif
