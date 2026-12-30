#if os(macOS)
import AppKit
import AppKitBackend
import SwiftCrossUI
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor
struct DesktopGuidedTourWorkspaceTests {
    @Test(arguments: [FleetPreferences.DashboardMode.full, .essentials])
    func originalSettingsReplaysEveryLessonAndReturnsWithoutChangingTheWorkspace(mode: FleetPreferences.DashboardMode) async throws {
        let resources = DesktopDemoResources()
        let store = resources.store
        store.preferences.dashboardMode = mode
        store.preferences.appearance = .dark
        store.preferences.dashboardCoins = [.btc]
        let savedDevices = store.devices
        let inventorySession = store.inventorySessionID
        let preferencesBefore = (store.preferences.hasSeenFeatureTour, store.preferences.suppressFeatureTour)
        var selection: FleetSidebarDestination? = .overview
        let mount = DesktopCompatibilityHarness(view: FleetSplitView(store: store, insights: resources.insights,
            sidebarSelection: Binding(get: { selection }, set: { selection = $0 }),
            performance: .init(monitor: .init(processArguments: [], drivesDisplayLink: false))))
        let essentials = mode == .essentials
        let steps = essentials ? FleetGuidedDemoStep.essentials : FleetGuidedDemoStep.all
        var compact = essentials

        func layout() {
            mount.layout(width: compact ? 620 : 1180, height: compact ? 560 : 760,
                         textScale: compact ? 1.75 : 1, probeMinimum: true)
        }
        func press(_ id: String) throws -> NSCustomButton {
            let button = try #require(find(id, in: mount.root) as? NSCustomButton, "Missing mounted control \(id)")
            try #require(button.accessibilityPerformPress())
            layout()
            return button
        }

        layout()
        _ = try press("dashboard.openSettings")
        #expect(selection == .monitoring)
        #expect(find("monitoring.notificationsUnavailable", in: mount.root) != nil)
        #expect(find("preferences.sendTestNotification", in: mount.root) == nil)
        #expect(text("monitoring.featureTour", in: mount.root) == (essentials ? "Essentials walkthrough" : "Feature tour"))
        _ = try press("monitoring.featureTour")
        #expect(find("tour.sampleBanner", in: mount.root) != nil)
        #expect(find("tour.chooser", in: mount.root) != nil)
        #expect(find("dashboard.openSettings", in: mount.root) == nil)
        #expect(find("tour.dontShowAgain", in: mount.root) == nil)

        for (index, step) in steps.enumerated() {
            let titleID = "tour.step.\(step.id)"
            try await waitForMountedState("Progress and coach for \(step.id): \(text("tour.progress", in: mount.root) ?? "missing"), \(text(titleID, in: mount.root) ?? "missing")", layout: layout) {
                text("tour.progress", in: mount.root) == "\(index + 1)/\(steps.count)"
                    && text(titleID, in: mount.root) == step.title
                    && text("tour.instruction", in: mount.root) == step.desktopInstruction
            }
            if index > 0 {
                #expect(find("tour.step.\(steps[index - 1].id)", in: mount.root) == nil)
            }
            // Check the native bounds after both layouts commit, including a Full View
            // session resized to 175% text before selecting DigiByte.
            if step.id == "chooseDGB" {
                let originalHost = try #require(find("tour.spotlight", in: mount.root))
                compact = true
                layout()
                #expect(find("tour.spotlight", in: mount.root) === originalHost)
            } else if step.id == "openPreferences" {
                compact = false
                layout()
            }
            let host = try #require(find("tour.spotlight", in: mount.root))
            let identifier = step.tapTitle == nil ? "tour.highlight" : "tour.tapTarget"
            let target = try await requireOverlay(identifier, in: host, lesson: step.id)
            #expect(host.bounds.contains(target.frame), "Visible spotlight for \(step.id)")

            try verifyLessonContents(step, host: host, mount: mount)

            if let tapTitle = step.tapTitle {
                let action = try #require(target as? NSButton)
                #expect(action.accessibilityLabel() == tapTitle)
                action.performClick(nil)
                action.performClick(nil)
                layout()
            } else if index == steps.count - 1 {
                _ = try press("tour.done")
            } else {
                _ = try press("tour.next")
            }
        }

        #expect(find("tour.view", in: mount.root) == nil)
        #expect(find("monitoring.featureTour", in: mount.root) != nil)
        #expect(selection == .monitoring)
        #expect(store.devices == savedDevices && store.inventorySessionID == inventorySession)
        #expect(store.preferences.dashboardMode == mode && store.preferences.appearance == .dark)
        #expect(store.preferences.dashboardCoins == [.btc])
        #expect((store.preferences.hasSeenFeatureTour, store.preferences.suppressFeatureTour) == preferencesBefore)
        #expect(store.notificationInbox.isEmpty && !mount.window.isVisible)

        _ = try press("monitoring.featureTour")
        _ = try press("tour.back")
        #expect(text("tour.progress", in: mount.root) == "1/\(steps.count)")
        let oldNext = try press("tour.next")
        _ = try press("tour.back")
        #expect(text("tour.progress", in: mount.root) == "1/\(steps.count)")
        _ = try press("tour.close")
        _ = oldNext.accessibilityPerformPress()
        layout()
        #expect(find("tour.view", in: mount.root) == nil)
        #expect(find("monitoring.featureTour", in: mount.root) != nil)
    }

    @Test func lessonJumpsCreateFreshTargetsAndDiscardSamplePreferencesOnClose() throws {
        let session = FleetTourLessonSession(showsEssentialsWalkthrough: false)
        let original = session.revision
        let choose = try #require(session.steps.firstIndex { $0.id == "chooseDGB" })
        let result = try #require(session.steps.firstIndex { $0.id == "coinResult" })
        let pdf = try #require(session.steps.firstIndex { $0.id == "pdf" })
        #expect(session.sampleSummary.hasSuffix("Display coins: Automatic."))
        session.goTo(-1, from: original)
        session.goTo(session.steps.count, from: original)
        #expect(session.index == 0 && session.revision == original)
        session.goTo(result, from: original)
        #expect(session.step.id == "coinResult" && session.sandbox.store.preferences.dashboardCoins == [.btc, .bch, .dgb])
        #expect(session.sampleSummary.hasSuffix("Display coins: BCH, BTC, DGB."))
        session.goTo(pdf, from: original)
        #expect(session.step.id == "coinResult" && session.document == nil)
        session.goTo(pdf, from: session.revision)
        let document = try #require(session.document)
        #expect(document.pages.flatMap(\.lines).contains { $0.text == "DEMO / SIMULATED READINGS" })
        session.goTo(choose, from: session.revision)
        #expect(session.document == nil && session.sandbox.store.preferences.dashboardCoins == [.btc, .bch])
        #expect(session.sampleSummary.hasSuffix("Display coins: BCH, BTC."))
        #expect(session.sandbox.blockedRequestCount == 0)
        let defaults = session.sandbox.store.defaults
        let suite = session.sandbox.suiteName
        #expect(defaults.persistentDomain(forName: suite)?.isEmpty == false)
        session.close()
        session.goTo(pdf, from: session.revision)
        #expect(session.isClosed && session.step.id == "chooseDGB" && session.document == nil)
        // Foundation can represent a removed suite as an empty persistent domain.
        #expect(defaults.persistentDomain(forName: suite)?.isEmpty != false)
    }

    private func verifyLessonContents(_ step: FleetGuidedDemoStep, host: NSView, mount: DesktopCompatibilityHarness<FleetSplitView>) throws {
        switch step.id {
        case "chooseDGB":
            let dgb = try #require(find("coinSelection.DGB", in: host) as? NSSwitch)
            #expect(!dgb.isEnabled && !dgb.isAccessibilityElement())
            #expect(find("tour.sampleBanner", in: mount.root)?.accessibilityLabel()?.hasSuffix("Display coins: BCH, BTC.") == true)
        case "coinResult":
            #expect(views(in: host).filter { $0.accessibilityIdentifier() == "dashboard.chain.DGB" }.count == 1)
            #expect(find("tour.sampleBanner", in: mount.root)?.accessibilityLabel()?.hasSuffix("Display coins: BCH, BTC, DGB.") == true)
        case "pools":
            #expect(find("settings.pools.primary", in: host) != nil)
            #expect(find("settings.pools.fallback", in: host) != nil)
        case "previewReport":
            #expect(find("fleetReport.savePDF", in: host) == nil)
            #expect(mount.sheetContent(containing: "fleetReport.pdf.sheet") == nil)
        case "pdf":
            #expect(views(in: host).contains { ($0 as? NSTextField)?.stringValue == "DEMO / SIMULATED READINGS" })
            #expect(find("fleetReport.pdfNextPage", in: host) == nil)
            #expect(mount.sheetContent(containing: "fleetReport.pdf.sheet") == nil)
        case "alerts":
            let row = try #require(find("preferences.sendTestNotification", in: host))
            let contents = views(in: row)
            let label = try #require(contents.compactMap { $0 as? NSTextField }.first)
            #expect(label.stringValue == "Send a local test notification" && !label.isEditable)
            #expect(!row.isAccessibilityElement() && !label.isAccessibilityElement())
            #expect(!contents.contains { $0 is NSButton || $0 is NSCustomButton })
        default: break
        }
    }

    private func requireOverlay(_ id: String, in host: NSView, lesson: String) async throws -> NSView {
        try await waitForMountedState("No visible \(id) for lesson \(lesson), viewport \(host.bounds)",
                                      layout: { host.layoutSubtreeIfNeeded() },
                                      ready: { find(id, in: host).map { !$0.bounds.isEmpty } == true })
        return try #require(find(id, in: host))
    }

    private func waitForMountedState(_ description: @autoclosure () -> String, layout: () -> Void, ready: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        repeat {
            layout()
            if ready() { return }
            try await Task.sleep(for: .milliseconds(20))
        } while ContinuousClock.now < deadline
        try #require(ready(), Comment(rawValue: description()))
    }

    private func views(in node: NSView) -> [NSView] {
        node.isHidden ? [] : [node] + node.subviews.flatMap(views)
    }

    private func find(_ id: String, in node: NSView) -> NSView? {
        views(in: node).first { $0.accessibilityIdentifier() == id }
    }

    private func text(_ id: String, in node: NSView) -> String? {
        find(id, in: node).flatMap { views(in: $0).compactMap { ($0 as? NSTextField)?.stringValue }.first }
    }
}
#endif
