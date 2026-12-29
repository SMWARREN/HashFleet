import Testing
@testable import HashFleetDesktopCompatibility
#if os(macOS)
import AppKit
import AppKitBackend
#endif

@MainActor
struct DesktopFleetPreviewTests {
    @Test func offlineOwnerUsesTheOriginalFullFleetDemo() {
        let resources = DesktopDemoResources()
        let store = resources.store
        #expect(store.isDemo)
        #expect(store.devices.map(\.name) == ["Workshop Gamma", "Office Gamma", "Little Supra"])
        #expect(store.totalHashrate == 3_020)
        #expect(store.preferences.dashboardMode == .full)
        #expect(!store.preferences.externalDataEnabled && !store.preferences.realtimeMonitoring)
        #expect(!store.preferences.telemetryStorageEnabled && store.savedDevices.isEmpty)
        #expect(resources.insights.isDemo)

        store.clearDemo()
        #expect(!store.isDemo && store.devices.isEmpty)
        #expect(!store.preferences.externalDataEnabled && !store.preferences.realtimeMonitoring)
        #expect(!store.preferences.telemetryStorageEnabled)
    }

    #if os(macOS)
    @Test func wideOverviewKeepsArtworkAndHistoryControlsTogetherAtLargeText() throws {
        let harness = DesktopCompatibilityHarness(view: DesktopFleetPreview())
        func frame(_ id: String) throws -> NSRect {
            let view = try #require(find(id, in: harness.root))
            return view.convert(view.bounds, to: harness.root)
        }
        for scale in [1.0, 1.75] {
            harness.layout(width: 1280, height: 912, textScale: scale)
            let heading = try frame("dashboard.demoHeading")
            let exit = try frame("dashboard.exitDemo")
            #expect(exit.minX > heading.minX)
            #expect(exit.maxY >= heading.minY && exit.minY <= heading.maxY)
            let rate = try frame("dashboard.fleetHashrate")
            let art = try frame("dashboard.fleetArtwork")
            #expect(art.minX > rate.maxX && art.maxX <= harness.root.bounds.maxX)
            let miners = try frame("dashboard.minerSectionTitle")
            let sort = try frame("dashboard.minerDisplay")
            #expect(sort.minX > miners.maxX && sort.maxY >= miners.minY && sort.minY <= miners.maxY)
            let badge = try frame("sidebar.overviewRate")
            #expect(badge.maxX < heading.minX && badge.width > 0)
            let rail = try frame("dashboard.historyRanges")
            #expect(rail.height >= 44 && rail.height < 88)
            #expect((find("workspace.wordmark", in: harness.root) != nil) == (scale == 1))
        }
        #expect(!harness.window.isVisible)
    }

    @Test func originalOverviewUsesEqualWidthMinerColumnsAndReflows() throws {
        let harness = DesktopCompatibilityHarness(view: DesktopFleetPreview())
        func column(_ index: Int) -> NSRect? {
            find("dashboard.minerColumn.\(index)", in: harness.root).map { $0.convert($0.bounds, to: harness.root) }
        }

        harness.layout(width: 1280, height: 912)
        let first = try #require(column(0))
        let second = try #require(column(1))
        #expect(abs(first.width - second.width) <= 1)
        #expect(first.width > 320)
        #expect(abs((second.minX - first.maxX) - 15) <= 1)
        #expect(first.maxY == second.maxY)
        #expect(column(2) == nil)

        harness.layout(width: 1024, height: 768)
        #expect(try #require(column(0)).width > first.width)
        #expect(column(1) == nil)

        harness.layout(width: 1280, height: 912, textScale: 1.75)
        #expect(try #require(column(0)).width > first.width)
        #expect(column(1) == nil)
        #expect(!harness.window.isVisible)
    }

    @Test func mountedWorkspaceShowsTheOriginalSidebarOverviewHistoryAndSoloOdds() async throws {
        let harness = DesktopCompatibilityHarness(view: DesktopFleetPreview())
        harness.layout(width: 1280, height: 912)

        #expect(find("dashboard.demoHeading", in: harness.root) != nil)
        #expect(find("dashboard.historyChart", in: harness.root) != nil)
        #expect(find("dashboard.minerSectionTitle", in: harness.root) != nil)
        #expect(find("dashboard.chains", in: harness.root) != nil)
        #expect(find("dashboard.chain.BTC", in: harness.root) != nil)
        #expect(find("dashboard.soloOddsWindow.month", in: harness.root) != nil)
        #expect(find("dashboard.chainUnavailable", in: harness.root) == nil)
        #expect(find("sidebar.destination.overview", in: harness.root) != nil)

        // Let the original card's mounted refresh supply the readings without preloading insights.
        let deadline = ContinuousClock.now + .seconds(2)
        func reading() -> String {
            find("dashboard.chain.BTC", in: harness.root)?.accessibilityLabel() ?? ""
        }
        while !reading().contains("3.125 BTC"), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
            harness.layout(width: 1280, height: 912)
        }
        #expect(reading().contains("3.125 BTC"))
        let expectedOdds = ChainObservation.chance(hashrateHPS: 3.02e12, difficulty: 140e12, fresh: true,
                                                   duration: SoloOddsWindow.month.duration)
        #expect(reading().contains("Chance \(expectedOdds)."))

        let findButton = try #require(find("sidebar.findMiner", in: harness.root) as? NSCustomButton)
        #expect(findButton.accessibilityPerformPress())
        harness.layout(width: 1280, height: 912)
        #expect(find("sidebar.search", in: harness.root) != nil)

        let toggle = try #require(find("workspace.sidebarToggle", in: harness.root) as? NSCustomButton)
        #expect(toggle.accessibilityPerformPress())
        harness.layout(width: 1280, height: 912)
        #expect(find("sidebar.search", in: harness.root) == nil)
        #expect(find("dashboard.historyChart", in: harness.root) != nil)
        #expect(!harness.window.isVisible)
    }

    @Test func settingsColumnsWrapWithoutOverlappingDestinations() throws {
        let runtime = DesktopFleetRuntime(offline: DesktopDemoResources())
        let harness = DesktopCompatibilityHarness(view: DesktopFleetWorkspace(runtime: runtime))
        harness.layout(width: 1280, height: 912)
        let settings = try #require(find("dashboard.openSettings", in: harness.root) as? NSCustomButton)
        #expect(settings.accessibilityPerformPress())
        for width in [1280.0, 1024, 900, 1280] {
            harness.layout(width: width, height: 912)
            let frames = try ["fleet", "fleetActivity", "temperatureAlerts", "powerAlerts", "achievements"].map { key in
                let row = try #require(find("monitoring.\(key)", in: harness.root))
                return row.convert(row.bounds, to: harness.root)
            }
            for (index, rect) in frames.enumerated() {
                #expect(rect.width > 0 && rect.height > 0)
                for other in frames.dropFirst(index + 1) {
                    #expect(!rect.intersects(other))
                }
            }
            if width == 1280 {
                #expect(frames[0].maxX < frames[1].minX)
            }
        }
    }

    @Test func originalPreferencesAboutAndSupportOpenFromTheWorkspace() throws {
        let resources = DesktopDemoResources()
        let runtime = DesktopFleetRuntime(offline: resources)
        let harness = DesktopCompatibilityHarness(view: DesktopFleetWorkspace(runtime: runtime))
        func layOut() { harness.layout(width: 1280, height: 912) }
        func press(_ id: String) throws {
            let button = try #require(find(id, in: harness.root) as? NSCustomButton)
            #expect(button.accessibilityPerformPress())
            layOut()
        }

        layOut()
        try press("dashboard.openSettings")
        #expect(find("monitoring.hero", in: harness.root) != nil)
        #expect(find("preferences.hero", in: harness.root) == nil)
        #expect(find("monitoring.notificationsUnavailable", in: harness.root) != nil)
        #expect(find("monitoring.notifications", in: harness.root) == nil)
        #expect(find("settings.dashboardView.full", in: harness.root)?.accessibilityValue() as? String == "Selected")
        try press("settings.dashboardView.essentials")
        #expect(resources.store.preferences.dashboardMode == .essentials)
        #expect(find("settings.dashboardView.essentials", in: harness.root)?.accessibilityValue() as? String == "Selected")
        try press("settings.dashboardView.full")
        #expect(resources.store.preferences.dashboardMode == .full)
        try press("monitoring.fleet")
        #expect(find("preferences.hero", in: harness.root) != nil)
        #expect(find("workspace.unavailable.title", in: harness.root) == nil)
        try press("workspace.back")
        #expect(find("monitoring.hero", in: harness.root) != nil)
        #expect(find("workspace.back", in: harness.root) == nil)
        try press("monitoring.energy")
        #expect(find("energy.introSection", in: harness.root) != nil)
        try press("workspace.back")
        try press("monitoring.backup")
        #expect(find("fleetBackup.introduction", in: harness.root) != nil)
        try press("dashboard.openSettings")
        #expect(find("monitoring.hero", in: harness.root) != nil)
        #expect(find("workspace.back", in: harness.root) == nil)
        try press("sidebar.destination.about")
        #expect(find("about.hero", in: harness.root) != nil)
        #expect(find("about.provider.mempool.space", in: harness.root) == nil)
        try press("about.dataProviders")
        #expect(find("about.provider.mempool.space", in: harness.root) != nil)
        try press("about.dataProviders")
        #expect(find("about.provider.mempool.space", in: harness.root) == nil)
        try press("about.support.link")
        #expect(find("support.introduction", in: harness.root) != nil)
        #expect(find("support.source", in: harness.root) != nil)
        #expect(find("about.support.paypal", in: harness.root) == nil)
        try press("workspace.back")
        #expect(find("about.hero", in: harness.root) != nil)
        try press("sidebar.destination.overview")
        #expect(find("dashboard.demoHeading", in: harness.root) != nil)
        #expect(resources.store.isDemo && !resources.store.preferences.externalDataEnabled)
        try press("dashboard.openSettings")
        try press("monitoring.poolIconDemo")
        #expect(resources.store.isPoolIconDemo && resources.store.isDemo)
        #expect(find("monitoring.hero", in: harness.root) == nil)
        try press("dashboard.exitDemo")
        #expect(!resources.store.isPoolIconDemo && !resources.store.isDemo)
        #expect(resources.store.devices.isEmpty)
        #expect(!harness.window.isVisible)
    }

    @Test func originalEnergyAndAchievementsOpenWithoutLeavingTheOfflineFixture() throws {
        let resources = DesktopDemoResources()
        let runtime = DesktopFleetRuntime(offline: resources)
        let harness = DesktopCompatibilityHarness(view: DesktopFleetWorkspace(runtime: runtime))
        func layOut() { harness.layout(width: 1280, height: 912) }
        func press(_ id: String) throws {
            let button = try #require(find(id, in: harness.root) as? NSCustomButton)
            #expect(button.accessibilityPerformPress())
            layOut()
        }

        layOut()
        try press("sidebar.destination.energy")
        #expect(find("energy.introSection", in: harness.root) != nil)
        #expect(find("energy.save", in: harness.root) != nil)
        #expect(find("energy.historySection", in: harness.root) != nil)
        #expect(find("workspace.unavailable.title", in: harness.root) == nil)
        try press("sidebar.destination.achievements")
        #expect(find("achievements.introduction", in: harness.root) != nil)
        #expect(find("achievements.emptyTitle", in: harness.root) != nil)
        #expect(find("achievements.blocksCount", in: harness.root) != nil)
        #expect(find("workspace.unavailable.title", in: harness.root) == nil)
        try press("sidebar.destination.overview")
        #expect(find("dashboard.demoHeading", in: harness.root) != nil)
        #expect(resources.store.isDemo && !resources.store.preferences.telemetryStorageEnabled)
        #expect(!harness.window.isVisible)
    }

    @Test func overviewControlsOpenReadOnlySettingsAndReturnToOverview() throws {
        let resources = DesktopDemoResources()
        let runtime = DesktopFleetRuntime(offline: resources)
        let harness = DesktopCompatibilityHarness(view: DesktopFleetWorkspace(runtime: runtime))
        func layout() { harness.layout(width: 1280, height: 912) }
        func press(_ id: String) throws {
            let button = try #require(find(id, in: harness.root) as? NSCustomButton)
            #expect(button.accessibilityPerformPress())
            layout()
        }
        layout()
        for device in resources.store.devices {
            let id = "dashboard.card.settings.\(device.id.uuidString)"
            let control = try #require(find(id, in: harness.root))
            // AppKit exposes composed button names through AXTitle, not AXDescription.
            #expect(control.accessibilityTitle() == "Controls for \(device.name)")
            try press(id)
            #expect(find("settings.hubTitle", in: harness.root) != nil)
            #expect(find("settings.preview.cooling", in: harness.root) != nil)
            #expect(find("dashboard.demoHeading", in: harness.root) == nil)
            try press("workspace.back")
            #expect(find("dashboard.demoHeading", in: harness.root) != nil)
        }
        #expect(resources.store.isDemo && resources.store.savedDevices.isEmpty)
    }

    @Test func sidebarOpensOriginalReadingsAndHistoryForTheSelectedMiner() throws {
        let resources = DesktopDemoResources()
        let runtime = DesktopFleetRuntime(offline: resources)
        let harness = DesktopCompatibilityHarness(view: DesktopFleetWorkspace(runtime: runtime))
        func layout() { harness.layout(width: 1280, height: 912) }
        func press(_ id: String) throws {
            let button = try #require(find(id, in: harness.root) as? NSCustomButton)
            #expect(button.accessibilityPerformPress())
            layout()
        }

        layout()
        let device = try #require(resources.store.devices.first)
        try press("sidebar.destination.miner-\(device.id.uuidString)")
        #expect(find("detail.readings", in: harness.root) != nil)
        #expect(find("detail.history", in: harness.root) != nil)
        #expect(find("detail.firmwareTelemetry", in: harness.root) != nil)
        #expect(find("detail.identityDisclosure", in: harness.root) != nil)
        #expect(find("minerPools.card", in: harness.root) == nil)
        try press("detail.poolsDisclosure")
        #expect(find("minerPools.card", in: harness.root) != nil)
        #expect(find("detail.controlsUnavailable", in: harness.root) != nil)
        #expect(find("workspace.unavailable.title", in: harness.root) == nil)
        #expect(find("dashboard.demoHeading", in: harness.root) == nil)
        try press("sidebar.destination.overview")
        #expect(find("detail.readings", in: harness.root) == nil)
        #expect(find("dashboard.demoHeading", in: harness.root) != nil)
        #expect(resources.store.isDemo && resources.store.savedDevices.isEmpty)
        #expect(!harness.window.isVisible)
    }

    @Test func originalNetworkAndReportRoutesRemainOffline() async throws {
        let resources = DesktopDemoResources()
        let runtime = DesktopFleetRuntime(offline: resources)
        let harness = DesktopCompatibilityHarness(view: DesktopFleetWorkspace(runtime: runtime))
        func layout() { harness.layout(width: 1280, height: 912) }
        func press(_ id: String, in root: NSView? = nil) throws {
            let button = try #require(find(id, in: root ?? harness.root) as? NSCustomButton)
            #expect(button.accessibilityPerformPress())
            layout()
        }
        layout()
        try press("dashboard.networkDetails")
        let deadline = ContinuousClock.now + .seconds(5)
        while find("insights.price", in: harness.root) == nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(25))
            layout()
        }
        #expect(find("insights.title", in: harness.root) != nil)
        #expect(find("insights.price", in: harness.root) != nil)
        #expect(find("workspace.unavailable.title", in: harness.root) == nil)
        try press("insights.poolNetworks")
        let poolNetwork = try #require(harness.sheetContent(containing: "insights.poolNetwork.sheet"))
        #expect(find("network.pool.title", in: poolNetwork) != nil)
        #expect(find("insights.poolNetwork.refresh", in: poolNetwork) != nil)
        try press("insights.poolNetwork.done", in: poolNetwork)
        #expect(harness.sheetContent(containing: "insights.poolNetwork.sheet") == nil)

        try press("sidebar.destination.reports")
        #expect(find("fleetReport.summarySection", in: harness.root) != nil)
        #expect(find("fleetReport.demo", in: harness.root) != nil)
        #expect(find("fleetReport.saveCSV", in: harness.root) == nil)
        #expect(find("workspace.unavailable.title", in: harness.root) == nil)
        #expect(resources.store.isDemo && resources.store.savedDevices.isEmpty)
        #expect(!resources.store.preferences.externalDataEnabled)
        #expect(!harness.window.isVisible)
    }

    private func find(_ identifier: String, in view: NSView) -> NSView? {
        guard !view.isHidden else { return nil }
        if view.accessibilityIdentifier() == identifier { return view }
        for child in view.subviews {
            if let result = find(identifier, in: child) { return result }
        }
        return nil
    }
    #endif
}
