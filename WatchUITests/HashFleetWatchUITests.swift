import XCTest

@MainActor
final class HashFleetWatchUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testIndependentEmptyLaunchAndManualSetup() {
        let app = launch()
        XCTAssertTrue(element("watch.fleet", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(element("watch.empty", in: app).isHittable)
        capture("87-watch-empty")
        reveal(app.buttons["watch.addMiner"], in: app)
        XCTAssertTrue(app.buttons["watch.addMiner"].isHittable)
        capture("Independent Watch empty state")
        app.buttons["watch.addMiner"].tap()
        let address = element("watch.add.address", in: app)
        XCTAssertTrue(address.waitForExistence(timeout: 5))
        XCTAssertTrue(address.isHittable)
        XCTAssertTrue(element("watch.add.name", in: app).isHittable)
        capture("89-watch-empty")
        let save = app.buttons["watch.add.save"]
        revealForCapture(save, in: app)
        XCTAssertTrue(save.isHittable)
        XCTAssertFalse(save.isEnabled)
    }

    func testDemoFleetAndMinerDetails() {
        let app = launch(demo: true)
        let summary = element("watch.summary", in: app)
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        XCTAssertTrue(summary.label.contains("3 of 3 miners current"), summary.label)
        XCTAssertTrue(element("watch.demoBanner", in: app).exists)
        capture("87-watch-demo")
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "watch.miner."))
        let lastRow = rows.element(boundBy: 2)
        revealForCapture(lastRow, in: app)
        XCTAssertTrue(lastRow.isHittable)
        capture("87-watch-miners")
        let row = rows.firstMatch
        revealForCapture(row, in: app)
        XCTAssertTrue(row.isHittable)
        row.tap()
        XCTAssertTrue(element("watch.detail", in: app).waitForExistence(timeout: 5))
        let status = element("watch.detail.status", in: app)
        XCTAssertTrue(status.label.contains("Current"), status.label)
        let hashrate = element("watch.detail.hashrate", in: app)
        XCTAssertTrue(hashrate.exists)
        XCTAssertTrue(hashrate.label.contains("1.02 TH/s"), hashrate.label)
        capture("88-watch-current")
        let shares = element("watch.detail.shares", in: app)
        revealForCapture(shares, in: app)
        XCTAssertTrue(shares.isHittable)
        capture("88-watch-readings")
        let rejected = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Rejected")).firstMatch
        revealForCapture(rejected, in: app)
        XCTAssertTrue(rejected.isHittable)
        XCTAssertTrue(rejected.label.contains("3"), rejected.label)
        capture("88-watch-shares")
        let address = element("watch.detail.address", in: app)
        reveal(address, in: app)
        XCTAssertTrue(address.label.contains("192.168.0.101"), address.label)
        let time = element("watch.detail.lastRead", in: app)
        reveal(time, in: app)
        XCTAssertTrue(time.isHittable)
        XCTAssertFalse(app.buttons["Restart miner"].exists)
        XCTAssertFalse(app.buttons["Apply settings"].exists)
        XCTAssertFalse(app.buttons["watch.detail.refresh"].exists)
        XCTAssertFalse(app.buttons["watch.detail.remove"].exists)
    }

    func testAccessibilityTextStillAllowsSetup() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let add = app.buttons["watch.addMiner"]
        XCTAssertTrue(element("watch.fleet", in: app).waitForExistence(timeout: 10))
        reveal(add, in: app)
        XCTAssertTrue(add.isHittable)
        capture("Watch accessibility text")
        add.tap()
        let address = element("watch.add.address", in: app)
        reveal(address, in: app)
        XCTAssertTrue(address.isHittable)
        capture("89-watch-large-text")
    }

    func testAutomaticallyFindsMinersWithoutManualSetupAndRescanDoesNotDuplicate() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing-discovery-found"]
        app.launch()
        let summary = element("watch.summary", in: app)
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        let current = NSPredicate(format: "label CONTAINS %@", "2 of 2 miners current")
        expectation(for: current, evaluatedWith: summary)
        waitForExpectations(timeout: 8)
        capture("Miners found and read automatically without a phone")
        let scan = app.buttons["watch.discovery.scan"]
        reveal(scan, in: app)
        XCTAssertTrue(scan.isHittable)
        scan.tap()
        let result = element("watch.discovery.result", in: app)
        reveal(result, in: app)
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertTrue(result.label.contains("No new entries added"), result.label)
        capture("Rescan preserves saved miners without duplicates")
        let viewFleet = app.buttons["watch.discovery.viewFleet"]
        revealForCapture(viewFleet, in: app)
        XCTAssertTrue(viewFleet.isHittable)
        viewFleet.tap()
        reveal(summary, in: app, towardTop: true)
        XCTAssertTrue(summary.label.contains("2 of 2 miners current"), summary.label)
    }

    func testAutomaticSearchCanBeStoppedWithoutSavingAnything() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing-discovery-stalled"]
        app.launch()
        XCTAssertTrue(element("watch.discovery.progress", in: app).waitForExistence(timeout: 10))
        capture("Automatic Watch scan progress")
        let stop = app.buttons["watch.discovery.stop"]
        reveal(stop, in: app)
        XCTAssertTrue(stop.isHittable)
        stop.tap()
        let result = element("watch.discovery.result", in: app)
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertTrue(result.label.contains("Search stopped"), result.label)
        XCTAssertFalse(element("watch.summary", in: app).exists)
        let add = app.buttons["watch.addMiner"]
        reveal(add, in: app)
        XCTAssertTrue(add.isHittable)
        capture("Stopped search keeps manual setup usable")
    }

    func testExplicitStopRemainsStoppedAfterLeavingWatchApp() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing-discovery-stalled"]
        app.launch()
        XCTAssertTrue(element("watch.discovery.progress", in: app).waitForExistence(timeout: 10))
        let stop = app.buttons["watch.discovery.stop"]
        reveal(stop, in: app)
        stop.tap()
        XCUIDevice.shared.press(.home)
        app.activate()
        let result = element("watch.discovery.result", in: app)
        reveal(result, in: app)
        XCTAssertTrue(result.exists)
        XCTAssertTrue(result.label.contains("Search stopped"), result.label)
        XCTAssertFalse(element("watch.discovery.progress", in: app).exists)
        capture("Returning to Watch preserves stopped foreground search")
    }

    func testBackgroundedSearchAutomaticallyRetriesOnReturn() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing-discovery-stalled"]
        app.launch()
        XCTAssertTrue(element("watch.discovery.progress", in: app).waitForExistence(timeout: 10))
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(element("watch.discovery.progress", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertFalse(element("watch.discovery.result", in: app).exists)
        capture("Returning to Watch retries interrupted search automatically")
        let stop = app.buttons["watch.discovery.stop"]
        reveal(stop, in: app)
        stop.tap()
    }

    func testRefreshKeepsSingleLineTextAndStableSizeWhileBusy() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing-discovery-found", "--ui-testing-refresh-slow"]
        app.launch()
        let summary = element("watch.summary", in: app)
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        let current = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "2 of 2 miners current"), object: summary)
        XCTAssertEqual(XCTWaiter.wait(for: [current], timeout: 10), .completed)
        let refresh = app.buttons["watch.refresh"]
        reveal(refresh, in: app)
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: refresh)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        revealForCapture(refresh, in: app)
        let text = refresh.staticTexts["Refresh"]
        XCTAssertTrue(text.exists)
        let before = text.frame
        let buttonBefore = refresh.frame
        capture("Refresh label before reading")
        refresh.tap()
        XCTAssertFalse(refresh.isEnabled)
        XCTAssertEqual(refresh.value as? String, "Refreshing")
        XCTAssertEqual(text.label, "Refresh")
        capture("Refresh busy geometry before unchanged frame assertions")
        print("REFRESH_GEOMETRY beforeText=\(before) beforeButton=\(buttonBefore) busyText=\(text.frame) busyButton=\(refresh.frame)")
        XCTAssertEqual(text.frame.height, before.height, accuracy: 1, "Busy indicator must not wrap Refresh")
        XCTAssertEqual(text.frame.width, before.width, accuracy: 1)
        XCTAssertEqual(refresh.frame.height, buttonBefore.height, accuracy: 1)
        capture("Refresh label remains intact during actual in-flight fixture read")
        let finished = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: refresh)
        XCTAssertEqual(XCTWaiter.wait(for: [finished], timeout: 10), .completed)
        XCTAssertEqual(text.frame.height, before.height, accuracy: 1)
        capture("Refresh label after reading")
    }

    func testNoDirectWiFiExplainsRetryAndKeepsManualFallback() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing-discovery-unavailable"]
        app.launch()
        let result = element("watch.discovery.result", in: app)
        reveal(result, in: app)
        XCTAssertTrue(result.exists)
        XCTAssertTrue(result.label.localizedCaseInsensitiveContains("Wi-Fi"), result.label)
        XCTAssertFalse(result.label.localizedCaseInsensitiveContains("offline"), result.label)
        openScan(in: app)
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        revealForCapture(result, in: app)
        capture("92-watch-scan-wifi")
        let scanAgain = app.buttons["watch.discovery.scanAgain"]
        revealForCapture(scanAgain, in: app)
        XCTAssertTrue(scanAgain.isHittable)
        scanAgain.tap()
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        let add = app.buttons["watch.addMiner"]
        reveal(add, in: app)
        XCTAssertTrue(add.isHittable)
        add.tap()
        XCTAssertTrue(element("watch.add.name", in: app).waitForExistence(timeout: 5))
        capture("Manual setup remains available when discovery cannot use Wi-Fi")
    }

    func testDemoDoesNotAutoImportDiscoveryFixtures() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing-discovery-found", "--demo"]
        app.launch()
        let summary = element("watch.summary", in: app)
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        XCTAssertTrue(summary.label.contains("3 of 3 miners current"), summary.label)
        XCTAssertTrue(element("watch.demoBanner", in: app).exists)
        XCTAssertFalse(element("watch.discovery.progress", in: app).exists)
        capture("Demo stays separate from automatic discovery")
    }

    /// Explicit opt-in: changes only the dedicated simulator's Smart Stack, not a user's Watch.
    func testSmartStackWidgetOpensIndependentWatchApp() throws {
        let environment = ProcessInfo.processInfo.environment
        let useSampleFleet = environment["HASHFLEET_SMART_STACK_CAPTURE"] == "1"
        guard useSampleFleet || environment["HASHFLEET_SMART_STACK_UI"] == "1" else {
            throw XCTSkip("Requires a dedicated simulator authorized for system Smart Stack editing.")
        }
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = useSampleFleet ? ["--ui-testing", "--ui-testing-seeded"] : []
        app.launch()
        // Cleanup only runs after the launch assertions, so it cannot fake a widget-open pass.
        defer { if app.state != .runningForeground { app.activate() } }
        XCTAssertTrue(element("watch.fleet", in: app).waitForExistence(timeout: 10))
        XCTAssertFalse(element("watch.demoBanner", in: app).exists)
        XCUIDevice.shared.press(.home)
        let system = XCUIApplication(bundleIdentifier: "com.apple.clockface")
        print("SMART STACK HOME\n\(system.debugDescription)")
        // System UI persists across tests. Exit any previous gallery and edit mode first.
        let previousBack = system.buttons["BackButton"]
        if previousBack.exists { previousBack.tap() }
        let previousClose = system.buttons["Close"]
        if previousClose.exists { previousClose.tap() }
        let previousDone = system.buttons["Done"]
        if previousDone.exists { previousDone.tap() }
        let editStack = system.buttons["Edit"]
        if !editStack.isHittable { system.swipeUp() }
        print("SMART STACK OPEN\n\(system.debugDescription)")
        let stack = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        stack.name = "Watch Smart Stack before adding Hash Fleet"
        stack.lifetime = .keepAlways
        add(stack)
        for _ in 0..<8 where !editStack.isHittable { system.swipeUp() }
        guard editStack.isHittable else {
            XCTFail("Scroll to the real Smart Stack Edit control.")
            return
        }
        editStack.tap()
        print("SMART STACK EDIT\n\(system.debugDescription)")
        let edit = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        edit.name = "Watch Smart Stack edit controls"
        edit.lifetime = .keepAlways
        add(edit)
        // Use the system cell label because the remote widget may not yet expose its contents.
        let previousLaunchers = system.cells.matching(NSPredicate(format: "label == %@", "Open Hash Fleet"))
        while previousLaunchers.firstMatch.exists {
            let previousLauncher = previousLaunchers.firstMatch
            // Do not drag a card in edit mode: watchOS 26 interprets it as reordering.
            // Native edit controls are siblings of the remote widget subtree on watchOS 26.
            let cardTop = previousLauncher.frame.minY
            let cellID = previousLauncher.identifier
            let removals = system.buttons.matching(identifier: "StackCollectionViewCell-LeadingButton-Remove")
            guard let remove = removals.allElementsBoundByIndex.first(where: {
                abs($0.frame.midY - cardTop) < 20 && $0.isHittable
            }) else {
                XCTFail("An existing test launcher must expose its own adjacent remove control.")
                return
            }
            remove.tap()
            guard system.cells[cellID].waitForNonExistence(timeout: 3) else {
                XCTFail("Removing the test launcher must remove its system cell.")
                return
            }
        }
        let addWidget = system.cells["Add widget"]
        guard addWidget.waitForExistence(timeout: 5) else {
            XCTFail("The real Smart Stack must expose its add-widget control.")
            return
        }
        addWidget.tap()
        print("SMART STACK GALLERY\n\(system.debugDescription)")
        let gallery = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        gallery.name = "Hash Fleet widget in the system gallery"
        gallery.lifetime = .keepAlways
        add(gallery)
        let fleetApp = system.cells["AppGroupCell -- Hash Fleet"]
        for _ in 0..<24 {
            if fleetApp.exists && fleetApp.isHittable { break }
            // A flick can skip the entire H section on a tiny Watch display.
            let from = system.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            let to = system.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
            print("SMART STACK GALLERY ROWS: \(system.cells.allElementsBoundByIndex.map(\.label))")
        }
        print("SMART STACK GALLERY SCROLLED\n\(system.debugDescription)")
        guard fleetApp.exists && fleetApp.isHittable else {
            XCTFail("The installed Watch extension must appear in the real widget gallery.")
            return
        }
        fleetApp.tap()
        print("SMART STACK PICKER\n\(system.debugDescription)")
        let galleryLauncher = system.cells["ComplicationListCell -- Open Hash Fleet"]
        let renderedLauncher = galleryLauncher.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ AND label == %@", "watch.widget.launch", "Open Hash Fleet"))
            .firstMatch
        guard renderedLauncher.waitForExistence(timeout: 8) else {
            XCTFail("The real rectangular launcher must render in the gallery.")
            return
        }
        // The remote SwiftUI view reports local coordinates. Tap its real system cell.
        guard galleryLauncher.isHittable else {
            XCTFail("The system gallery must offer a tappable rendered Hash Fleet card.")
            return
        }
        let preview = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        preview.name = "94-watch-launcher-gallery"
        preview.lifetime = .keepAlways
        add(preview)
        galleryLauncher.tap()
        print("SMART STACK ADDED\n\(system.debugDescription)")
        let done = system.buttons["Done"]
        guard done.waitForExistence(timeout: 5) else {
            XCTFail("Adding the launcher must return to Smart Stack editing.")
            return
        }
        done.tap()
        let launcher = system.cells.containing(.any, identifier: "watch.widget.launch").firstMatch
        revealForCapture(launcher, in: system)
        XCTAssertTrue(launcher.isHittable)
        XCTAssertGreaterThanOrEqual(launcher.frame.minY, system.frame.height * 0.24)
        let installed = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        installed.name = "94-watch-launcher-stack"
        installed.lifetime = .keepAlways
        add(installed)
        XCTAssertNotEqual(app.state, .runningForeground)
        launcher.tap()
        let opened = XCTNSPredicateExpectation(predicate: NSPredicate(format: "state == %d", XCUIApplication.State.runningForeground.rawValue), object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [opened], timeout: 8), .completed, "Tapping the actual widget must foreground Hash Fleet without app.activate().")
        XCTAssertTrue(element("watch.fleet", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(element("watch.demoBanner", in: app).exists)
        if useSampleFleet {
            XCTAssertTrue(element("watch.summary", in: app).waitForExistence(timeout: 5))
            capture("94-watch-launcher-opens")
            return
        }
        capture("Smart Stack tap opens the independent production Watch app")
        app.terminate()
        if !launcher.exists { system.swipeUp() }
        // A card can be technically hittable while its center is covered by the clock header.
        revealForCapture(launcher, in: system)
        guard launcher.isHittable && launcher.frame.minY >= system.frame.height * 0.24 else {
            XCTFail("The retained launcher must be fully clear of the Smart Stack header before a cold tap.")
            return
        }
        let coldCard = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        coldCard.name = "Actual retained Smart Stack card framed before cold launch"
        coldCard.lifetime = .keepAlways
        add(coldCard)
        launcher.tap()
        let coldOpened = XCTNSPredicateExpectation(predicate: NSPredicate(format: "state == %d", XCUIApplication.State.runningForeground.rawValue), object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [coldOpened], timeout: 8), .completed, "The widget must also cold-launch the app without phone or fixture arguments.")
        XCTAssertTrue(element("watch.fleet", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(element("watch.demoBanner", in: app).exists)
        capture("Smart Stack widget cold-launches Hash Fleet")
    }

    /// Explicit opt-in only: this issues real, bounded GET requests on the simulator's local LAN.
    /// Set HASHFLEET_LIVE_EXPECTED_MINERS in the test runner environment, never in ordinary CI runs.
    func testProductionDiscoveryAndReadingsOnLocalNetwork() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let count = environment["HASHFLEET_LIVE_EXPECTED_MINERS"].flatMap(Int.init),
              (1...16).contains(count) else {
            throw XCTSkip("Requires an explicitly authorized real-LAN miner count. Fixture tests do not cover production discovery.")
        }
        let app = XCUIApplication()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(element("watch.fleet", in: app).waitForExistence(timeout: 10))
        XCTAssertFalse(element("watch.demoBanner", in: app).exists)
        capture("Production scanner without demo or fixture arguments")

        // Require a dedicated empty simulator so cached/manual entries cannot masquerade as discovery.
        // On completion, the real summary is inserted above the discovery controls, which may be virtualized.
        let summary = element("watch.summary", in: app)
        XCTAssertFalse(summary.exists, "Run real discovery acceptance on a dedicated empty simulator.")
        XCTAssertTrue(summary.waitForExistence(timeout: 75), "A successful bounded real scan must save actual miners.")
        reveal(summary, in: app, towardTop: true)
        let current = NSPredicate(format: "label CONTAINS %@", "\(count) of \(count) miners current")
        let currentExpectation = XCTNSPredicateExpectation(predicate: current, object: summary)
        XCTAssertEqual(XCTWaiter.wait(for: [currentExpectation], timeout: 15), .completed, summary.label)
        revealForCapture(summary, in: app)
        capture("Production discovery with current real LAN readings")

        // The reported failure concerns the actual Scan button, not only the automatic empty launch.
        let scan = app.buttons["watch.discovery.scan"]
        reveal(scan, in: app)
        XCTAssertTrue(scan.isHittable)
        scan.tap()
        let progress = element("watch.discovery.progress", in: app)
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        revealForCapture(progress, in: app)
        capture("Actual Scan button starts production LAN requests")
        let finished = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: progress)
        XCTAssertEqual(XCTWaiter.wait(for: [finished], timeout: 75), .completed, "Real explicit scan must finish within its bounded budget.")
        let result = element("watch.discovery.result", in: app)
        reveal(result, in: app)
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertTrue(result.label.contains("Found \(count) compatible miners. No new entries added."), result.label)
        revealForCapture(result, in: app)
        capture("Actual LAN rescan finds existing miners without duplicates")
        app.navigationBars["Scan"].buttons.firstMatch.tap()
        reveal(summary, in: app, towardTop: true)
        let afterRescan = XCTNSPredicateExpectation(predicate: current, object: summary)
        XCTAssertEqual(XCTWaiter.wait(for: [afterRescan], timeout: 15), .completed, summary.label)
        revealForCapture(summary, in: app)
        capture("Four current production miners remain after explicit rescan")

        // Freshness is proved by the oldest miner observation advancing repeatedly, not a static current badge.
        for cycle in 1...3 {
            let previous = try XCTUnwrap(summary.value as? String)
            let oldTimestamp = try XCTUnwrap(Double(previous))
            let advanced = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                guard let value = summary.value as? String, let timestamp = Double(value) else { return false }
                return timestamp > oldTimestamp
            }, object: summary)
            XCTAssertEqual(XCTWaiter.wait(for: [advanced], timeout: 20), .completed, "Automatic refresh cycle \(cycle) must advance every miner without a tap")
            XCTAssertTrue(summary.label.contains("\(count) of \(count) miners current"), summary.label)
            XCTAssertEqual(app.state, .runningForeground)
            capture("Real automatic refresh cycle \(cycle) advances every miner")
        }
        let beforeReturn = try XCTUnwrap(summary.value as? String)
        XCUIDevice.shared.press(.home)
        app.activate()
        let returned = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != %@", beforeReturn), object: summary)
        XCTAssertEqual(XCTWaiter.wait(for: [returned], timeout: 8), .completed, "Returning to the app must fetch immediately")
        XCTAssertTrue(summary.label.contains("\(count) of \(count) miners current"), summary.label)
        capture("Returning to production app immediately refreshes every real miner")
    }

    /// A hittable text element can still have most of its frame below the Watch's visible edge.
    /// Keep production evidence inside the content area, clear of the translucent navigation header.
    private func revealForCapture(_ target: XCUIElement, in app: XCUIApplication, scrollView: XCUIElement? = nil) {
        let list = scrollView ?? app.collectionViews.firstMatch
        let bounds = app.frame
        let top = bounds.minY + bounds.height * 0.24
        let bottom = bounds.maxY - 8
        for _ in 0..<12 {
            var towardTop = false
            if target.exists {
                let frame = target.frame
                if frame.height > 0 && frame.minY >= top && frame.maxY <= bottom { return }
                towardTop = frame.minY < top
            }
            let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: towardTop ? 0.45 : 0.8))
            let end = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: towardTop ? 0.75 : 0.55))
            start.press(forDuration: 0.01, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
    }

    private func reveal(_ target: XCUIElement, in app: XCUIApplication, towardTop: Bool = false) {
        let list = app.collectionViews.firstMatch
        for _ in 0..<24 {
            if target.exists && target.isHittable { return }
            let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: towardTop ? 0.45 : 0.8))
            let end = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: towardTop ? 0.75 : 0.55))
            start.press(forDuration: 0.01, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func launch(demo: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"] + (demo ? ["--demo"] : [])
        app.launch()
        return app
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIApplication().screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

extension HashFleetWatchUITests {
    func testWatchDeleteAllConfirmationCanCancel() {
        let app = launchDeleteConfirmation()
        let page = app.scrollViews["watch.deleteAll.page"]
        let review = element("watch.deleteAll.review", in: app)
        XCTAssertTrue(review.label.contains("Delete 3 miners?"), review.label)
        XCTAssertTrue(review.label.contains("This Watch only. Clears saved readings."), review.label)
        let delete = app.buttons["watch.deleteAll.confirm"]
        XCTAssertTrue(delete.isHittable)
        XCTAssertLessThanOrEqual(delete.frame.maxY, app.frame.maxY)
        capture("93-watch-delete-confirmation")

        let cancel = app.buttons["watch.deleteAll.cancel"]
        revealForCapture(cancel, in: app, scrollView: page)
        XCTAssertTrue(cancel.isHittable)
        cancel.tap()
        XCTAssertTrue(page.waitForNonExistence(timeout: 5))
        assertSavedMinerCount(3, in: app)
    }

    func testWatchDeleteAllConfirmationClearsFleet() {
        let app = launchDeleteConfirmation()
        let page = app.scrollViews["watch.deleteAll.page"]
        let delete = app.buttons["watch.deleteAll.confirm"]
        revealForCapture(delete, in: app, scrollView: page)
        XCTAssertTrue(delete.isHittable)
        delete.tap()
        XCTAssertTrue(page.waitForNonExistence(timeout: 5))

        let empty = element("watch.empty", in: app)
        reveal(empty, in: app, towardTop: true)
        XCTAssertTrue(empty.isHittable)
        XCTAssertFalse(element("watch.summary", in: app).exists)
        XCTAssertFalse(app.buttons["watch.deleteAllMiners"].exists)
        revealForCapture(empty, in: app)
        capture("93-watch-delete-empty-fleet")
    }

    func testWatchDeleteAllConfirmationAtLargestText() {
        let app = launchDeleteConfirmation(largeText: true)
        let page = app.scrollViews["watch.deleteAll.page"]
        let review = element("watch.deleteAll.review", in: app)
        XCTAssertTrue(review.isHittable)
        capture("93-watch-delete-large-text")

        let delete = app.buttons["watch.deleteAll.confirm"]
        revealForCapture(delete, in: app, scrollView: page)
        XCTAssertTrue(delete.isHittable)
        capture("93-watch-delete-large-text-actions")
        let cancel = app.buttons["watch.deleteAll.cancel"]
        revealForCapture(cancel, in: app, scrollView: page)
        XCTAssertTrue(cancel.isHittable)
        cancel.tap()
        XCTAssertTrue(page.waitForNonExistence(timeout: 5))
        assertSavedMinerCount(3, in: app)
    }

    private func launchDeleteConfirmation(largeText: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-seeded"]
        if largeText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        let launchConfirmation = app.buttons["watch.deleteAllMiners"]
        reveal(launchConfirmation, in: app)
        revealForCapture(launchConfirmation, in: app)
        XCTAssertTrue(launchConfirmation.isHittable)
        launchConfirmation.tap()
        XCTAssertTrue(app.scrollViews["watch.deleteAll.page"].waitForExistence(timeout: 5))
        return app
    }

    private func assertSavedMinerCount(_ count: Int, in app: XCUIApplication) {
        let summary = element("watch.summary", in: app)
        reveal(summary, in: app, towardTop: true)
        XCTAssertTrue(summary.label.contains("of \(count) miners"), summary.label)
    }

    func testManualWatchScanAddsMinersAndReturnsToFleet() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing-seeded", "--ui-testing-discovery-found"]
        app.launch()
        openScan(in: app)
        let result = element("watch.discovery.result", in: app)
        XCTAssertTrue(result.waitForExistence(timeout: 8))
        XCTAssertTrue(result.label.contains("Added 2 miners"), result.label)
        capture("92-watch-scan-complete")

        let viewFleet = app.buttons["watch.discovery.viewFleet"]
        revealForCapture(viewFleet, in: app)
        XCTAssertTrue(viewFleet.isHittable)
        viewFleet.tap()
        let summary = element("watch.summary", in: app)
        reveal(summary, in: app, towardTop: true)
        XCTAssertTrue(summary.label.contains("of 5 miners"), summary.label)
    }

    func testManualWatchScanCanStopAndTryAgain() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing-seeded", "--ui-testing-discovery-stalled"]
        app.launch()
        openScan(in: app)
        let progress = element("watch.discovery.progress", in: app)
        XCTAssertTrue(progress.waitForExistence(timeout: 8))
        XCTAssertTrue(progress.label.contains("96 of 253 addresses checked"), progress.label)
        capture("92-watch-scan-progress")

        let stop = app.buttons["watch.discovery.stop"]
        revealForCapture(stop, in: app)
        XCTAssertTrue(stop.isHittable)
        stop.tap()
        let result = element("watch.discovery.result", in: app)
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertTrue(result.label.contains("Search stopped"), result.label)
        capture("92-watch-scan-stopped")

        let scanAgain = app.buttons["watch.discovery.scanAgain"]
        revealForCapture(scanAgain, in: app)
        XCTAssertTrue(scanAgain.isHittable)
        scanAgain.tap()
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
    }

    func testWatchScanKeepsManualSetupAtLargestText() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing-discovery-unavailable", "-UIPreferredContentSizeCategoryName",
                               "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let result = element("watch.discovery.result", in: app)
        reveal(result, in: app)
        openScan(in: app)
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        revealForCapture(result, in: app)
        XCTAssertTrue(result.isHittable)
        capture("92-watch-scan-large-text")
        let add = app.buttons["watch.addMiner"]
        revealForCapture(add, in: app)
        XCTAssertTrue(add.isHittable)
        add.tap()
        XCTAssertTrue(element("watch.add.address", in: app).waitForExistence(timeout: 5))
    }

    private func openScan(in app: XCUIApplication) {
        let scan = app.buttons["watch.discovery.scan"]
        reveal(scan, in: app)
        revealForCapture(scan, in: app)
        XCTAssertTrue(scan.isHittable)
        scan.tap()
        XCTAssertTrue(element("watch.discovery.page", in: app).waitForExistence(timeout: 5))
    }

    func testWatchImportMinersReview() {
        let app = launchImport()
        let page = app.scrollViews["watch.setup.page"]
        let summary = element("watch.setup.summary", in: app)
        XCTAssertTrue(summary.waitForExistence(timeout: 8))
        XCTAssertTrue(summary.label.contains("2 miners to review"), summary.label)
        capture("91-watch-import-review")

        let rows = page.descendants(matching: .any).matching(identifier: "watch.setup.miner")
        XCTAssertTrue(rows.element(boundBy: 0).label.contains("Renames Gamma A"))
        let newMiner = rows.element(boundBy: 1)
        revealForCapture(newMiner, in: app, scrollView: page)
        XCTAssertTrue(newMiner.label.contains("New miner"), newMiner.label)
        XCTAssertTrue(newMiner.label.contains("workshop-gamma.local:8080"), newMiner.label)

        let importButton = app.buttons["watch.setup.import"]
        revealForCapture(app.buttons["watch.setup.cancel"], in: app, scrollView: page)
        XCTAssertTrue(importButton.isHittable)
        capture("91-watch-import-actions")
        importButton.tap()
        XCTAssertTrue(page.waitForNonExistence(timeout: 5))
        assertFleetMiner("Garage Gamma", in: app)
        assertFleetMiner("Gamma B", in: app)
        assertFleetMiner("Workshop Bitaxe Gamma", in: app)
    }

    func testWatchImportCapacityErrorKeepsExistingNames() {
        let app = launchImport("--ui-testing-import-full")
        let page = app.scrollViews["watch.setup.page"]
        XCTAssertTrue(page.waitForExistence(timeout: 8))
        let importButton = app.buttons["watch.setup.import"]
        revealForCapture(importButton, in: app, scrollView: page)
        importButton.tap()
        let error = element("watch.setup.error", in: app)
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertTrue(error.label.contains("Remove a miner or send fewer"), error.label)
        revealForCapture(error, in: app, scrollView: page)
        capture("91-watch-import-capacity")

        let cancel = app.buttons["watch.setup.cancel"]
        revealForCapture(cancel, in: app, scrollView: page)
        XCTAssertTrue(cancel.isHittable)
        cancel.tap()
        XCTAssertTrue(page.waitForNonExistence(timeout: 5))
        assertFleetMiner("Gamma A", in: app)
    }

    func testWatchImportReviewAndCancelAtLargestText() {
        let app = launchImport(largeText: true)
        let page = app.scrollViews["watch.setup.page"]
        XCTAssertTrue(page.waitForExistence(timeout: 8))
        let newMiner = page.descendants(matching: .any).matching(identifier: "watch.setup.miner").element(boundBy: 1)
        revealForCapture(newMiner, in: app, scrollView: page)
        XCTAssertTrue(newMiner.isHittable)
        capture("91-watch-import-large-text")
        let cancel = app.buttons["watch.setup.cancel"]
        revealForCapture(cancel, in: app, scrollView: page)
        XCTAssertTrue(cancel.isHittable)
        cancel.tap()
        XCTAssertTrue(page.waitForNonExistence(timeout: 5))
        let summary = element("watch.summary", in: app)
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(summary.label.contains("of 3 miners"), summary.label)
        assertFleetMiner("Gamma A", in: app)
    }

    private func launchImport(_ option: String = "--ui-testing-import", largeText: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", option]
        if largeText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        return app
    }

    private func assertFleetMiner(_ name: String, in app: XCUIApplication) {
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@",
                                                   "watch.miner.", name)).firstMatch
        reveal(row, in: app)
        XCTAssertTrue(row.isHittable, name)
    }

    func testWatchHelpOpensFromFleet() {
        let app = launch()
        openHelp(in: app)
        XCTAssertTrue(element("watch.help.intro", in: app).label.contains("Connect over Wi-Fi"))
        capture("90-watch-help-overview")

        let privacy = app.buttons["Privacy"]
        revealForCapture(privacy, in: app)
        XCTAssertTrue(privacy.isHittable)
        capture("90-watch-help-topics")

        let connection = app.buttons["Connection issues"]
        let connectionDetails = element("watch.help.connectionDetails", in: app)
        XCTAssertFalse(connectionDetails.exists)
        reveal(connection, in: app, towardTop: true)
        XCTAssertTrue(connection.isHittable, app.debugDescription)
        connection.tap()
        XCTAssertTrue(connectionDetails.waitForExistence(timeout: 5), app.debugDescription)
        revealForCapture(connectionDetails, in: app)
        capture("90-watch-help-connection")
        reveal(connection, in: app, towardTop: true)
        connection.tap()
        XCTAssertFalse(connectionDetails.exists)

        let reading = app.buttons["Reading freshness"]
        reveal(reading, in: app)
        XCTAssertTrue(reading.isHittable)
        reading.tap()
        let readingDetails = element("watch.help.readingDetails", in: app)
        revealForCapture(readingDetails, in: app)
        XCTAssertTrue(readingDetails.isHittable)
        capture("90-watch-help-readings")
    }

    func testWatchHelpRemainsReachableAtLargestText() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo", "-UIPreferredContentSizeCategoryName",
                               "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        openHelp(in: app)

        let setup = app.buttons["Find & add miners"]
        revealForCapture(setup, in: app)
        XCTAssertTrue(setup.isHittable)
        setup.tap()
        XCTAssertEqual(setup.value as? String, "Expanded")
        let setupDetails = element("watch.help.setupDetails", in: app)
        reveal(setupDetails, in: app)
        XCTAssertTrue(setupDetails.isHittable)
        reveal(setup, in: app, towardTop: true)
        setup.tap()
        XCTAssertEqual(setup.value as? String, "Collapsed")

        let privacy = app.buttons["Privacy"]
        revealForCapture(privacy, in: app)
        XCTAssertTrue(privacy.isHittable)
        privacy.tap()
        let privacyDetails = element("watch.help.privacyDetails", in: app)
        revealForCapture(privacyDetails, in: app)
        XCTAssertTrue(privacyDetails.isHittable)
        capture("90-watch-help-large-text")
    }

    private func openHelp(in app: XCUIApplication) {
        let help = app.buttons["watch.help"]
        reveal(help, in: app)
        XCTAssertTrue(help.isHittable)
        help.tap()
        XCTAssertTrue(element("watch.help.page", in: app).waitForExistence(timeout: 5))
    }

    func testWatchAddMinerValidatesAndSavesLocalAddress() {
        let app = launch()
        let add = app.buttons["watch.addMiner"]
        reveal(add, in: app)
        XCTAssertTrue(add.isHittable)
        add.tap()
        let address = element("watch.add.address", in: app)
        XCTAssertTrue(address.waitForExistence(timeout: 5))
        address.tap()
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5), app.debugDescription)
        app.typeText("miner.invalid")
        done.tap()

        let save = app.buttons["watch.add.save"]
        reveal(save, in: app)
        XCTAssertTrue(save.isEnabled)
        save.tap()
        let error = element("watch.add.error", in: app)
        revealForCapture(error, in: app)
        XCTAssertTrue(error.label.contains("Use a local IP address"), error.label)
        capture("89-watch-validation")

        reveal(address, in: app, towardTop: true)
        address.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        let correctedAddress = "192.168.1.31"
        app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "miner.invalid".count) + correctedAddress)
        done.tap()
        let form = app.collectionViews.firstMatch
        let navigationBottom = app.navigationBars["Add miner"].frame.maxY
        for _ in 0..<4 {
            if address.exists && address.frame.minY >= navigationBottom { break }
            form.swipeDown()
        }
        XCTAssertTrue(save.isEnabled)
        XCTAssertFalse(error.exists)
        XCTAssertTrue(address.frame.minY >= navigationBottom)
        capture("89-watch-ready")
        reveal(save, in: app)
        save.tap()
        let summary = element("watch.summary", in: app)
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        let newMiner = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", correctedAddress)).firstMatch
        reveal(newMiner, in: app)
        XCTAssertTrue(newMiner.isHittable)
    }

    func testStaleReadingsAreNotCountedAsCurrent() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-stale"]
        app.launch()
        let summary = element("watch.summary", in: app)
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        XCTAssertTrue(summary.label.contains("0 of 3 miners current"), summary.label)
        XCTAssertTrue(summary.label.localizedCaseInsensitiveContains("Hashrate: Not reported"), summary.label)
        capture("87-watch-stale")
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "watch.miner.")).firstMatch
        reveal(row, in: app)
        XCTAssertTrue(row.isHittable)
        row.tap()
        let status = element("watch.detail.status", in: app)
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        let stale = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH %@", "Stale, Saved"), object: status)
        XCTAssertEqual(XCTWaiter.wait(for: [stale], timeout: 5), .completed, status.label)
        let hashrate = element("watch.detail.hashrate", in: app)
        XCTAssertTrue(hashrate.label.contains("1.02 TH/s"), hashrate.label)
        capture("88-watch-stale")
    }

    func testDisconnectedWatchKeepsUsableNavigation() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-seeded", "--ui-testing-offline"]
        app.launch()
        let summary = element("watch.summary", in: app)
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        XCTAssertTrue(summary.label.contains("0 of 3 miners current"), summary.label)
        capture("87-watch-unreachable")
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "watch.miner.")).firstMatch
        reveal(row, in: app)
        capture("Offline fleet after scrolling")
        XCTAssertTrue(row.isHittable)
        row.tap()
        XCTAssertTrue(element("watch.detail", in: app).waitForExistence(timeout: 5))
        let status = element("watch.detail.status", in: app)
        let failed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "Can't reach"), object: status)
        XCTAssertEqual(XCTWaiter.wait(for: [failed], timeout: 5), .completed, status.label)
        XCTAssertTrue(status.label.contains("No reading saved yet"), status.label)
        XCTAssertFalse(element("watch.detail.hashrate", in: app).exists)
        capture("88-watch-unreachable")
        let refresh = app.buttons["watch.detail.refresh"]
        reveal(refresh, in: app)
        XCTAssertTrue(refresh.isHittable)
    }

    func testMinerDetailsStayReadableAtLargestText() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo", "-UIPreferredContentSizeCategoryName",
                               "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "watch.miner.")).firstMatch
        reveal(row, in: app)
        XCTAssertTrue(row.isHittable)
        row.tap()
        let hashrate = element("watch.detail.hashrate", in: app)
        XCTAssertTrue(hashrate.waitForExistence(timeout: 5))
        reveal(hashrate, in: app)
        XCTAssertTrue(hashrate.isHittable)
        XCTAssertTrue(hashrate.label.contains("1.02 TH/s"), hashrate.label)
        capture("88-watch-large-text")
        let shares = element("watch.detail.shares", in: app)
        reveal(shares, in: app)
        XCTAssertTrue(shares.isHittable)
    }
}
