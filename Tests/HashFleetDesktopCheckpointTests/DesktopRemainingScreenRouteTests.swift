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
struct DesktopRemainingScreenRouteTests {
    @Test func remainingFixtureFlagsAndFilePathsFailClosed() {
        let prefix = "--acceptance-remaining-screens"
        #expect(DesktopWorkspaceLaunch.resolve(["\(prefix)=welcome"], supportsFixture: true) == .welcomeFixture)
        #expect(DesktopWorkspaceLaunch.resolve(["\(prefix)=readings"], supportsFixture: true) == .readingsFixture)
        #expect(DesktopWorkspaceLaunch.resolve(["\(prefix)=files"], supportsFixture: true) == .fileWorkflowsFixture)
        #expect(DesktopWorkspaceLaunch.resolve(["\(prefix)=files"], supportsFixture: false) == .preview)
        for args in [[prefix, "--workspace"], ["\(prefix)=files", "--workspace"],
                     ["\(prefix)=files", "\(prefix)=welcome"], ["\(prefix)=files=extra"], ["\(prefix)=Files"]] {
            #expect(DesktopWorkspaceLaunch.resolve(args, supportsFixture: true) == .preview)
        }
        #expect(DesktopFileAcceptanceScope.isFixtureDirectory(#"C:\src\hf-screen-files-012a4bc9"#))
        for invalid in [#"C:\src\hf-screen-files-012a4BC9"#, #"C:\src\hf-screen-files-012a4bc9\.."#,
                        #"\\localhost\C$\src\hf-screen-files-012a4bc9"#, #"C:\Users\hf-screen-files-012a4bc9"#] {
            #expect(!DesktopFileAcceptanceScope.isFixtureDirectory(invalid))
        }
        #expect(DesktopFileAcceptanceScope.isFixtureLeaf("initial-backup.json", fileExtension: "json"))
        #expect(DesktopFileAcceptanceScope.isFixtureLeaf("fleet-report.pdf", fileExtension: "pdf"))
        for invalid in ["../backup.json", "COM1.json", "NUL.json", "backup.json:private", "backup.data.json", "backup.json "] {
            #expect(!DesktopFileAcceptanceScope.isFixtureLeaf(invalid, fileExtension: "json"))
        }
    }

    @Test func harloToolsRouteShowsOnlyTypedReadbackAndReturnsToSettingsHub() throws {
        let workspace = Workspace()
        let device = workspace.fixture.harlo
        let capturedAt = Date(timeIntervalSince1970: 1_765_000_000)
        let snapshot = try #require(DesktopHarloToolsSnapshot(
            device: device, capturedAt: capturedAt, updateAvailable: false,
            scheduleCount: 0, nearbyMinerCount: 0
        ))
        workspace.fixture.remainingScreenReadings.harloTools[device.id] = snapshot

        try workspace.openSettings(for: device)
        try workspace.press("settings.preview.harloTools")
        try workspace.expectNativeLabel("harlo.title", text: "Harlo OS tools")
        try workspace.expectNativeLabel("harlo.updates.available", text: "No", spoken: "Update available, No")
        try workspace.expectNativeLabel("harlo.schedules.count", text: "0", spoken: "Schedules, 0")
        try workspace.expectNativeLabel("harlo.fleet.count", text: "0", spoken: "Nearby miners, 0")
        try workspace.expectNativeLabel("harlo.updates.version", text: "Unknown")
        #expect(workspace.find("harlo.updateCheck") == nil)
        #expect(workspace.find("harlo.updateInstall") == nil)
        #expect(workspace.find("harlo.updateIgnore") == nil)
        #expect(workspace.find("harlo.schedules.add") == nil)
        #expect(workspace.find("harlo.network.name") == nil)
        #expect(workspace.find("harlo.wifi.password") == nil)
        #expect(workspace.find("harlo.maintenance.factoryReset") == nil)
        #expect(workspace.fixture.requests.withLock { $0 }.isEmpty)

        try workspace.press("workspace.back")
        try workspace.expectNativeLabel("settings.hubTitle", text: "Miner settings")
        #expect(workspace.find("harlo.title") == nil)
        #expect(!workspace.visibleText.contains { $0.contains("RAW_PRIVATE_HARLO") })
        #expect(!workspace.harness.window.isVisible)
    }

    @Test func harloToolsWithoutTypedTransportOrMatchingFamilyShowsUnknownAndNoNativeControls() throws {
        let workspace = Workspace()
        let device = workspace.fixture.harlo
        try workspace.openSettings(for: device)
        try workspace.press("settings.preview.harloTools")

        try workspace.expectNativeLabel("harlo.title", text: "Harlo OS tools")
        try workspace.expectNativeLabel("harlo.updates.available", text: "Unknown")
        try workspace.expectNativeLabel("harlo.schedules.count", text: "Unknown")
        try workspace.expectNativeLabel("harlo.fleet.count", text: "Unknown")
        #expect(workspace.find("harlo.updateCheck") == nil)
        #expect(workspace.find("harlo.updateInstall") == nil)
        #expect(workspace.find("harlo.updateIgnore") == nil)
        #expect(workspace.find("harlo.schedules.add") == nil)
        #expect(workspace.find("harlo.wifi.password") == nil)
        #expect(workspace.fixture.requests.withLock { $0 }.isEmpty)

        var otherFamily = device
        otherFamily.firmwareFamily = "bitaxe"
        workspace.fixture.store.devices = [otherFamily]
        workspace.layout()
        #expect(workspace.text("workspace.unavailable.title") == "Miner unavailable")
        #expect(workspace.find("harlo.title") == nil)
        try workspace.press("workspace.unavailable.back")
        #expect(workspace.fixture.requests.withLock { $0 }.isEmpty)
        #expect(!workspace.harness.window.isVisible)
    }

    @Test func dashboardStatisticsCatalogRouteShowsTypedReceiptWithoutStartingTransport() throws {
        let workspace = Workspace()
        let device = workspace.fixture.harlo
        let capturedAt = Date(timeIntervalSince1970: 1_765_000_000)
        let receipt = try #require(DesktopDashboardStatisticsReceipt(
            device: device, capturedAt: capturedAt, byteCount: 0
        ))
        workspace.fixture.remainingScreenReadings.statistics[device.id] = receipt

        try workspace.openEndpointCatalog(for: device)
        let rowID = "endpointCatalog.row.GET /api/system/statistics/dashboard"
        try workspace.press(rowID)
        try workspace.expectNativeLabel("endpoint.dashboardStats.title", text: "Dashboard statistics")
        try workspace.expectNativeLabel("endpoint.dashboardStats.request", text: "GET /api/history")
        try workspace.expectNativeLabel("endpoint.dashboardStats.result", text: "No content")
        try workspace.expectNativeLabel("endpoint.dashboardStats.byteCount", text: "0 bytes")
        #expect(workspace.find("endpoint.dashboardStats.run") == nil)
        #expect(workspace.find("endpoint.dashboardStats.rawResponse") == nil)
        #expect(workspace.find("endpoint.dashboardStats.raw") == nil)
        #expect(workspace.fixture.requests.withLock { $0 }.isEmpty)

        try workspace.press("workspace.back")
        #expect(workspace.text("endpointCatalog.title") == "Endpoint explorer")
        #expect(workspace.find("endpoint.dashboardStats.title") == nil)
        #expect(!workspace.harness.window.isVisible)
    }

    @Test func dashboardStatisticsWithoutTransportIsUnavailableAndRejectsFamilyMismatch() throws {
        let workspace = Workspace()
        let device = workspace.fixture.harlo
        try workspace.openEndpointCatalog(for: device)
        try workspace.press("endpointCatalog.row.GET /api/system/statistics/dashboard")
        try workspace.expectNativeLabel("endpoint.dashboardStats.title", text: "Dashboard statistics")
        try workspace.expectNativeLabel("endpoint.dashboardStats.result", text: "No saved dashboard statistics response")
        #expect(workspace.find("endpoint.dashboardStats.run") == nil)
        #expect(workspace.fixture.requests.withLock { $0 }.isEmpty)

        try workspace.press("workspace.back")
        var otherFamily = device
        otherFamily.firmwareFamily = "bitaxe"
        workspace.fixture.store.devices = [otherFamily]
        workspace.layout()
        #expect(workspace.text("workspace.unavailable.title") == "Miner unavailable")
        #expect(workspace.find("endpointCatalog.title") == nil)
        try workspace.press("workspace.unavailable.back")
        #expect(workspace.fixture.requests.withLock { $0 }.isEmpty)
        #expect(!workspace.harness.window.isVisible)
    }

    #if DEBUG
    @Test(.enabled(if: ProcessInfo.processInfo.environment["HASHFLEET_RUN_ORIGINAL_VIRTUAL_SCREENS"] == "1"))
    func originalAxeOSAndHarloFirmwareReadbacksReachTheMountedScreens() async throws {
        let axe = try virtualMiner("AXE", family: "bitaxe")
        let harlo = try virtualMiner("HARLO", family: "harloOS")
        #expect(axe.address != harlo.address)
        let session = Self.virtualSession()
        defer { session.invalidateAndCancel() }
        let axeInfo = try await MinerAPIClient(device: axe, session: session).info()
        let harloInfo = try await MinerFirmwareAdapter(device: harlo, session: session).info()
        #expect(axeInfo.version == "v2.15.4")
        #expect(harloInfo.version == "0.2.101")
        let temperature = try #require(axeInfo.raw["temp"]?.doubleValue)
        let frequency = try #require(axeInfo.raw["frequency"]?.doubleValue)
        #expect(temperature.isFinite && frequency.isFinite && frequency > 0)

        let fixture = Fixture(devices: [axe, harlo])
        // Exercise the real app projections using only approved readings, never the raw device reply.
        for (device, info) in [(axe, axeInfo), (harlo, harloInfo)] {
            let readings = info.raw.filter { ["firmwareFamily", "version", "temp", "frequency"].contains($0.key) }
            fixture.store.snapshots[device.id] = MinerSnapshot(info: MinerInfo(raw: readings), updatedAt: .now)
        }
        let workspace = Workspace(fixture: fixture)
        try workspace.openSettings(for: axe)
        try workspace.press("settings.preview.cooling")
        try workspace.expectNativeLabel("settings.cooling.temperatureReading", text: FleetFormat.measurement(temperature, unit: "°C"))
        try workspace.press("workspace.back")
        try workspace.press("settings.preview.tuning")
        try workspace.expectNativeLabel("tuningSession.reported.configured.frequency", text: FleetFormat.measurement(frequency, unit: "MHz"))
        try workspace.press("workspace.back")
        try workspace.press("settings.preview.firmware")
        try workspace.expectNativeLabel("settings.firmwareUpdate.installed", text: "v2.15.4")
        try workspace.expectNativeLabel("settings.firmwareUpdate.available", text: "Not checked")

        try workspace.openSettings(for: harlo)
        try workspace.press("settings.preview.harloTools")
        try workspace.expectNativeLabel("harlo.firmware.installed", text: "0.2.101")
        try workspace.expectNativeLabel("harlo.fleet.count", text: "Unknown")
        try workspace.expectNativeLabel("harlo.schedules.count", text: "Unknown")
        #expect(workspace.find("harlo.updateInstall") == nil)
        #expect(fixture.requests.withLock { $0 }.isEmpty)
        #expect(!workspace.harness.window.isVisible)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["HASHFLEET_RUN_ORIGINAL_VIRTUAL_SCREENS"] == "1"))
    func dashboardStatisticsReadsExactLoopbackRouteAndShowsTheResponseOrGateDenial() async throws {
        let axe = try virtualMiner("AXE", family: "bitaxe")
        let thor = try virtualMiner("THOR", family: "thoros") // Documented API fixture, not original firmware.
        #expect(axe.address != thor.address)
        let session = Self.virtualSession()
        defer { session.invalidateAndCancel() }
        let reader = DesktopDashboardStatisticsRead(devices: [axe, thor], session: session)
        let workspace = Workspace(fixture: Fixture(devices: [axe, thor], labStatisticsRead: reader))
        for (device, path, status) in [
            (thor, "/v2/miner/hashrate", "Response received"),
            (axe, "/api/system/statistics/dashboard", "Dashboard statistics endpoint unavailable")
        ] {
            try workspace.openEndpointCatalog(for: device)
            try workspace.press("endpointCatalog.row.GET /api/system/statistics/dashboard")
            try workspace.expectNativeLabel("endpoint.dashboardStats.request", text: "GET \(path)")
            try workspace.expectNativeLabel("endpoint.dashboardStats.result", text: "No response yet")
            try workspace.press("endpoint.dashboardStats.run")
            let deadline = ContinuousClock.now + .seconds(6)
            while workspace.text("endpoint.dashboardStats.result") != status && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(50))
                workspace.layout()
            }
            try workspace.expectNativeLabel("endpoint.dashboardStats.result", text: status)
            if device == thor {
                let bytes = try #require(workspace.text("endpoint.dashboardStats.byteCount"))
                #expect(bytes.hasSuffix(" bytes") && bytes != "0 bytes")
            } else {
                #expect(workspace.find("endpoint.dashboardStats.byteCount") == nil)
            }
            #expect(workspace.find("endpoint.dashboardStats.rawResponse") == nil)
            try workspace.press("workspace.back")
        }
        #expect(workspace.fixture.requests.withLock { $0 }.isEmpty)
        #expect(!workspace.harness.window.isVisible)
    }

    private func virtualMiner(_ profile: String, family: String) throws -> MinerDevice {
        let port = try #require(ProcessInfo.processInfo.environment["HASHFLEET_VIRTUAL_\(profile)_PORT"].flatMap(UInt16.init))
        let device = MinerDevice(name: "Loopback \(profile)", address: "http://127.0.0.1:\(port)", firmwareFamily: family)
        try #require(DesktopDashboardStatisticsRead.isLabDevice(device))
        return device
    }

    private static func virtualSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.connectionProxyDictionary = ["HTTPEnable": 0, "HTTPSEnable": 0, "SOCKSEnable": 0]
        configuration.timeoutIntervalForResource = 8
        return URLSession(configuration: configuration)
    }
    #endif

    private struct Host: View {
        let fixture: Fixture
        @State private var selection: FleetSidebarDestination? = .overview
        @State private var performance = DesktopPerformanceSession.Holder(session: .init(monitor: .init()))

        var body: some View {
            FleetSplitView(store: fixture.store, insights: fixture.insights, sidebarSelection: $selection,
                           allowsCompatibilityChecks: false, performance: performance.session,
                           remainingScreenReadings: fixture.remainingScreenReadings,
                           labStatisticsRead: fixture.labStatisticsRead)
        }
    }

    @MainActor private struct Workspace {
        let fixture: Fixture
        let harness: DesktopCompatibilityHarness<Host>

        init(fixture: Fixture = Fixture()) {
            self.fixture = fixture
            harness = DesktopCompatibilityHarness(view: Host(fixture: fixture), followsContentResize: true)
            layout()
        }

        func layout() { harness.layout(width: 1000, height: 810, textScale: 1.75) }
        func openSettings(for device: MinerDevice) throws {
            try press("sidebar.destination.miner-\(device.id)")
            try press("detail.previewControls.settings")
        }
        func openEndpointCatalog(for device: MinerDevice) throws {
            try press("sidebar.destination.miner-\(device.id)")
            try press("detail.endpointExplorer")
        }
        func press(_ id: String) throws {
            #expect(try button(id).accessibilityPerformPress())
            layout()
        }
        func button(_ id: String) throws -> NSCustomButton {
            try #require(find(id) as? NSCustomButton, "Missing native button: \(id)")
        }
        func find(_ id: String) -> NSView? {
            visibleViews(harness.root).first { $0.accessibilityIdentifier() == id }
        }
        func text(_ id: String) -> String? {
            find(id).flatMap { visibleViews($0).compactMap { ($0 as? NSTextField)?.stringValue }.first }
        }
        func expectNativeLabel(_ id: String, text: String, spoken: String? = nil) throws {
            let matches = visibleViews(harness.root).filter { $0.accessibilityIdentifier() == id }
            #expect(matches.count == 1)
            let node = try #require(matches.first as? NSTextField,
                                    "Identifier must belong to a native text field: \(id)")
            #expect(node.stringValue == text && !node.isEditable)
            if let spoken { #expect(node.accessibilityLabel() == spoken) }
        }
        var visibleText: [String] {
            visibleViews(harness.root).compactMap { ($0 as? NSTextField)?.stringValue }
        }
        private func visibleViews(_ view: NSView) -> [NSView] {
            guard !view.isHidden else { return [] }
            return [view] + view.subviews.flatMap(visibleViews)
        }
    }

    @MainActor private final class Fixture {
        let harlo = MinerDevice(name: "Harlo Readback Fixture", address: "harlo-readback.fixture.invalid",
                                firmwareFamily: "harloOS")
        let store: FleetStore
        let insights: MiningInsightsStore
        let labStatisticsRead: DesktopDashboardStatisticsRead?
        var remainingScreenReadings = DesktopRemainingScreenReadings()
        let requests = NoReadProtocol.requests
        private let suite = "app.hashfleet.tests.desktop.remaining-readings.\(UUID())"
        private let session: URLSession

        init(devices: [MinerDevice]? = nil, labStatisticsRead: DesktopDashboardStatisticsRead? = nil) {
            self.labStatisticsRead = labStatisticsRead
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
            store.devices = devices ?? [harlo]
            if devices == nil {
                store.snapshots[harlo.id] = MinerSnapshot(info: MinerInfo(raw: [
                    "firmwareFamily": .string("harloOS"),
                    "version": .string("RAW_PRIVATE_HARLO_VERSION")
                ]), updatedAt: .now)
            }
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
