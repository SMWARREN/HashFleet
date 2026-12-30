#if os(macOS)
import AppKit
import AppKitBackend
import Foundation
import HashFleetCore
import os
import SwiftCrossUI
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor
@Suite(.serialized)
struct DesktopSettingsReadingsRouteTests {
    @Test func showsStoredCoolingTuningAndFirmwareWithoutReadingOrEditingTheMiner() throws {
        let workspace = Workspace()
        let store = workspace.fixture.store
        let miner = workspace.fixture.bitaxe
        store.snapshots[miner.id] = MinerSnapshot(info: MinerInfo(raw: [
            "firmwareFamily": .string("bitaxe"), "version": .string("v2.15.2-fix+1"),
            "temperatureUnit": .string("RAW_PRIVATE_FIXTURE"), "temp": .integer(58),
            "fanspeed": .integer(57), "fanrpm": .integer(3400), "autofanspeed": .bool(true),
            "temptarget": .integer(63), "manualFanSpeed": .integer(44), "minFanSpeed": .integer(28),
            "frequency": .integer(500), "actualFrequency": .integer(492),
            "coreVoltage": .integer(1050), "coreVoltageActual": .integer(1037),
            "overclockEnabled": .bool(false)
        ]), updatedAt: .now)

        try workspace.openSettings(for: miner)
        try workspace.expectNativeLabel("settings.hubTitle", text: "Miner settings")
        try workspace.expectNativeLabel("settings.preview.controls", text: "Controls")
        try workspace.expectNativeLabel("settings.preview.tools", text: "Tools & firmware")
        let staleCooling = try workspace.button("settings.preview.cooling")
        try workspace.press("settings.preview.cooling")
        try workspace.expectNativeLabel("settings.cooling.title", text: "Cooling")
        try workspace.expectNativeLabel("settings.cooling.temperatureReading", text: "58 °C", spoken: "Chip temperature, 58 °C")
        try workspace.expectNativeLabel("settings.cooling.fanSpeedReading", text: "57 %", spoken: "Fan speed, 57 %")
        #expect(workspace.text("settings.cooling.reported.mode") == "Automatic")
        #expect(workspace.text("settings.cooling.reported.target") == "63 °C")
        let manual = try #require(workspace.find("settings.cooling.reported.manual") as? NSTextField)
        #expect(manual.stringValue == "44 %" && !manual.isEditable)
        try workspace.press("workspace.back")
        try workspace.press("settings.preview.tuning")
        try workspace.expectNativeLabel("tuningSession.screen", text: "Frequency & voltage")
        #expect(workspace.text("tuningSession.reported.configured.frequency") == "500 MHz")
        #expect(workspace.text("tuningSession.reported.measured.frequency") == "492 MHz")
        #expect(workspace.text("tuningSession.reported.configured.voltage") == "1050 mV")
        #expect(workspace.text("tuningSession.reported.measured.voltage") == "1037 mV")
        #expect(workspace.find("tuningSession.reset") == nil)
        #expect(workspace.find("tuningSession.review") == nil)
        try workspace.press("workspace.back")
        try workspace.press("settings.preview.extras")
        try workspace.expectNativeLabel("extras.title", text: "Firmware settings")
        #expect(workspace.text("extras.reported.overclockEnabled") == "Off")
        #expect(workspace.text("extras.reported.useNTP") == "Not reported")
        #expect(workspace.find("extras.review.apply") == nil)
        try workspace.press("workspace.back")
        try workspace.press("settings.preview.firmware")
        try workspace.expectNativeLabel("settings.firmwareUpdate.title", text: "Firmware updates")
        try workspace.expectNativeLabel("settings.firmwareUpdate.installed", text: "v2.15.2-fix+1", spoken: "Installed version, v2.15.2-fix+1")
        try workspace.expectNativeLabel("settings.firmwareUpdate.available", text: "Not checked", spoken: "Available release, Not checked")
        #expect(workspace.find("settings.firmwareUpdate.releaseLink") == nil)
        #expect(!workspace.visibleText.contains { $0.contains("RAW_PRIVATE_FIXTURE") })

        var relocated = miner
        relocated.address = "moved-readback.fixture.invalid"
        store.devices = [relocated, workspace.fixture.avalon]
        _ = staleCooling.accessibilityPerformPress()
        workspace.layout()
        #expect(workspace.text("workspace.unavailable.title") == "Miner unavailable")
        #expect(workspace.find("settings.firmwareUpdate.installed") == nil)
        try workspace.press("sidebar.destination.overview")
        try workspace.openSettings(for: relocated)
        try workspace.press("settings.preview.firmware")
        #expect(workspace.text("settings.firmwareUpdate.installed") == "Not reported")
        #expect(workspace.fixture.requests.withLock { $0 }.isEmpty)
        #expect(!workspace.harness.window.isVisible)
    }

    @Test func avalonShowsItsDriverWorkModeButNoCommands() throws {
        let workspace = Workspace()
        let miner = workspace.fixture.avalon
        workspace.fixture.store.snapshots[miner.id] = MinerSnapshot(info: MinerInfo(raw: [
            "firmwareFamily": .string("canaannano3"), "workmode": .integer(1)
        ]), updatedAt: .now)
        try workspace.openSettings(for: miner)
        #expect(workspace.find("settings.preview.extras") == nil)
        try workspace.press("settings.preview.avalon")
        try workspace.expectNativeLabel("avalon.title", text: "Avalon controls")
        #expect(workspace.text("avalon.reported.workmode") == "Mid")
        for id in ["avalon.workmode", "avalon.hashpowerOff", "avalon.review.send"] {
            #expect(workspace.find(id) == nil)
        }
        #expect(workspace.fixture.requests.withLock { $0 }.isEmpty)
    }

    @Test func rejectsInvalidValuesAndUnrelatedFirmwareSources() throws {
        #expect(MinerAvalonControlsPage.reportedMode(in: .init(raw: ["workmode": .integer(3)])) == nil)
        #expect(MinerAvalonControlsPage.reportedMode(in: .init(raw: ["workmode": .bool(true)])) == nil)
        #expect(MinerFirmwareUpdatesPage.displayVersion("redacted/credential") == nil)
        #expect(MinerFirmwareUpdatesPage.displayVersion(String(repeating: "a", count: 81)) == nil)
        let bitaxeURL = try #require(URL(string: "https://github.com/bitaxeorg/ESP-Miner/releases/tag/v2.15.2"))
        let otherURL = try #require(URL(string: "https://github.com/fake-source/ESP-Miner/releases/tag/v2.15.2"))
        #expect(MinerFirmwareUpdatesPage.matchesReleaseSource(bitaxeURL, family: .bitaxe))
        #expect(!MinerFirmwareUpdatesPage.matchesReleaseSource(otherURL, family: .bitaxe))
        let extra = try #require(MinerFirmwareExtrasPage.reportedControls(family: "bitaxe").first)
        #expect(MinerFirmwareExtrasPage.reportedValue(for: extra, in: .init(raw: [extra.key: .unsignedInteger(.max)])) == nil)
        #expect(MinerFirmwareExtrasPage.reportedControls(family: "axeforge").isEmpty)
        #expect(MinerFirmwareExtrasPage.reportedControls(family: "harloos").allSatisfy { $0.readPath == nil })
    }

    private struct Host: View {
        let fixture: Fixture
        @State private var selection: FleetSidebarDestination? = .overview
        @State private var performance = DesktopPerformanceSession.Holder(session: .init(monitor: .init()))

        var body: some View {
            FleetSplitView(store: fixture.store, insights: fixture.insights, sidebarSelection: $selection,
                           allowsCompatibilityChecks: false, performance: performance.session)
        }
    }

    @MainActor private struct Workspace {
        let fixture: Fixture
        let harness: DesktopCompatibilityHarness<Host>

        init() {
            let fixture = Fixture()
            self.fixture = fixture
            harness = DesktopCompatibilityHarness(view: Host(fixture: fixture), followsContentResize: true)
            layout()
        }

        func layout() { harness.layout(width: 1000, height: 810, textScale: 1.75) }
        func openSettings(for miner: MinerDevice) throws {
            try press("sidebar.destination.miner-\(miner.id)")
            try press("detail.previewControls.settings")
        }
        func press(_ id: String) throws {
            #expect(try button(id).accessibilityPerformPress())
            layout()
        }
        func button(_ id: String) throws -> NSCustomButton {
            try #require(find(id) as? NSCustomButton, "Missing native button: \(id)")
        }
        func find(_ id: String) -> NSView? { visibleViews(harness.root).first { $0.accessibilityIdentifier() == id } }
        func expectNativeLabel(_ id: String, text: String, spoken: String? = nil) throws {
            let matches = visibleViews(harness.root).filter { $0.accessibilityIdentifier() == id }
            #expect(matches.count == 1)
            let node = try #require(matches.first as? NSTextField, "Identifier must belong to a native text field: \(id)")
            #expect(node.stringValue == text && !node.isEditable)
            if let spoken { #expect(node.accessibilityLabel() == spoken) }
        }
        func text(_ id: String) -> String? {
            find(id).flatMap { visibleViews($0).compactMap { ($0 as? NSTextField)?.stringValue }.first }
        }
        var visibleText: [String] { visibleViews(harness.root).compactMap { ($0 as? NSTextField)?.stringValue } }
        private func visibleViews(_ view: NSView) -> [NSView] {
            guard !view.isHidden else { return [] }
            return [view] + view.subviews.flatMap(visibleViews)
        }
    }

    @MainActor private final class Fixture {
        let bitaxe = MinerDevice(name: "Bitaxe Readback Fixture", address: "bitaxe-readback.fixture.invalid", firmwareFamily: "bitaxe")
        let avalon = MinerDevice(name: "Avalon Work Mode Fixture", address: "avalon-mode.fixture.invalid", firmwareFamily: "canaannano3")
        let store: FleetStore
        let insights: MiningInsightsStore
        let requests = NoReadProtocol.requests
        private let suite = "app.hashfleet.tests.desktop.readbacks.\(UUID())"
        private let session: URLSession

        init() {
            requests.withLock { $0.removeAll() }
            let defaults = UserDefaults(suiteName: suite)!
            defaults.set(FleetPreferences.DashboardMode.full.rawValue, forKey: FleetPreferences.Keys.dashboardMode)
            defaults.set(false, forKey: FleetPreferences.Keys.externalData)
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [NoReadProtocol.self]
            session = URLSession(configuration: configuration)
            store = FleetStore(defaults: defaults, session: session,
                               achievementMerger: { _, _ in }, achievementDeletion: { _ in })
            store.preferences.telemetryStorageEnabled = false
            store.preferences.realtimeMonitoring = false
            store.devices = [bitaxe, avalon]
            insights = MiningInsightsStore(session: session)
        }

        isolated deinit {
            session.invalidateAndCancel()
            store.defaults.removePersistentDomain(forName: suite)
        }
    }
}

private final class NoReadProtocol: URLProtocol {
    static let requests = OSAllocatedUnfairLock(initialState: [String]())
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let method = request.httpMethod ?? "Unknown"
        Self.requests.withLock { $0.append(method) }
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }
    override func stopLoading() {}
}
#endif
