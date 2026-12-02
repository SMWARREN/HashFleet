import XCTest

extension FleetPageCaptureUITests {
    func testCurrentMinerDetailInBothViewsAndAppearances() {
        let app = XCUIApplication()
        defer { app.terminate() }
        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--show-launch-splash", "--ui-test-hold-splash",
                                   "--ui-test-offline-demo", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let continueButton = app.buttons["launch.continue"]
            XCTAssertTrue(continueButton.waitForExistence(timeout: 8))
            continueButton.tap()
            let demo = app.buttons["dashboard.exploreDemo"]
            reveal(demo, in: app)
            XCTAssertTrue(demo.isHittable)
            demo.tap()

            let overview = app.staticTexts["dashboard.demoHeading"]
            XCTAssertTrue(overview.waitForExistence(timeout: 8))
            captureCurrentMinerDetail(app, mode: "full", appearance: appearance)

            reveal(overview, in: app, towardTop: true)
            chooseView("Essentials", in: app)
            captureCurrentMinerDetail(app, mode: "essentials", appearance: appearance)
            app.terminate()
        }
    }

    func captureCurrentMinerDetail(_ app: XCUIApplication, mode: String, appearance: String) {
        let miner = minerCard(named: "Little Supra", in: app)
        reveal(miner, in: app)
        XCTAssertTrue(miner.isHittable)
        miner.tap()

        let readings = app.descendants(matching: .any)
        let temperature = readings["detail.hero.temperature"].firstMatch
        let power = readings["detail.hero.power"].firstMatch
        let trend = app.staticTexts["Hashrate trend"].firstMatch
        XCTAssertTrue(temperature.waitForExistence(timeout: 8))
        XCTAssertTrue(temperature.isHittable)
        XCTAssertTrue(power.isHittable)
        XCTAssertTrue(trend.exists)
        let history = mode == "essentials" ? "dashboard.viewHistory" : "dashboard.historyDisplay"
        XCTAssertTrue(app.buttons[history].firstMatch.exists)
        XCTAssertLessThan(temperature.frame.maxY, trend.frame.minY)
        XCTAssertLessThan(power.frame.maxY, trend.frame.minY)
        saveScreenshot("18-iphone-\(mode)-\(appearance)", app: app)

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["dashboard.demoHeading"].waitForExistence(timeout: 6))
    }

    func testCapture06_MinerDetailViewAndSections() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo"]
        app.launch()
        assertNoLegacyModeSelector(in: app)
        defer { app.terminate() }

        XCTAssertTrue(app.navigationBars["Hash Fleet"].waitForExistence(timeout: 8))

        // Tap the first miner card to open Miner Detail
        let miner = firstMinerCard(in: app)
        XCTAssertTrue(miner.waitForExistence(timeout: 5))
        reveal(miner, in: app)
        miner.tap()

        _ = app.navigationBars.buttons.firstMatch.waitForExistence(timeout: 6)
        saveScreenshot("18_miner_detail_top", app: app)

        // Scroll down to Diagnostics section
        let diagSection = app.buttons["detail.diagnosticsDisclosure"]
        if diagSection.waitForExistence(timeout: 4) {
            reveal(diagSection, in: app)
            diagSection.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
            let expandedPredicate = NSPredicate(format: "value == %@", "Expanded")
            let expanded = XCTNSPredicateExpectation(predicate: expandedPredicate, object: diagSection)
            XCTAssertEqual(XCTWaiter.wait(for: [expanded], timeout: 5), .completed)
            let electrical = app.staticTexts["ELECTRICAL & CLOCKS"]
            reveal(electrical, in: app)
            XCTAssertTrue(electrical.isHittable)
            saveScreenshot("19_miner_detail_diagnostics_expanded", app: app)
        }

        // Scroll further down in detail view
        app.swipeUp()
        saveScreenshot("20_miner_detail_middle", app: app)

        app.swipeUp()
        saveScreenshot("21_miner_detail_tools_bottom", app: app)

        // Developer tools are a direct section, not an additional disclosure. The header is a
        // visual grouping label and is not guaranteed to remain a separate accessibility node.
        let endpointExplorer = app.buttons["detail.endpointExplorer"]
        reveal(endpointExplorer, in: app)
        XCTAssertTrue(endpointExplorer.exists && endpointExplorer.isHittable)
        saveScreenshot("22_miner_detail_developer_tools", app: app)
    }
}

extension FleetPageCaptureUITests {
    func testCurrentEssentialsWalkthroughInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }
        let lessons = [
            ("overview", "Start with your fleet", false),
            ("history", "See the trend", false),
            ("openMiner", "Open a miner", true),
            ("minerSettings", "Find miner settings", true),
            ("pools", "Primary and fallback pools", false),
            ("dashboardView", "Switch views anytime", false)
        ]

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-dashboard-fresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let entry = app.buttons["dashboard.chooseView.walkthrough"]
            XCTAssertTrue(entry.waitForExistence(timeout: 8))
            entry.tap()
            let tour = app.descendants(matching: .any)["tour.view"].firstMatch
            let tourTitle = app.staticTexts["tour.essentialsTitle"]
            XCTAssertTrue(tour.waitForExistence(timeout: 5))
            XCTAssertEqual(tourTitle.label, "Essentials walkthrough")

            for (index, lesson) in lessons.enumerated() {
                let (id, title, needsTap) = lesson
                let heading = app.staticTexts["tour.step.\(id)"]
                let progress = app.staticTexts["tour.progress"]
                let instruction = app.staticTexts["tour.instruction"]
                let next = app.buttons[index == lessons.count - 1 ? "tour.done" : "tour.next"]
                let target = app.descendants(matching: .any)[needsTap ? "tour.tapTarget" : "tour.highlight"].firstMatch
                XCTAssertTrue(heading.waitForExistence(timeout: 8), id)
                XCTAssertTrue(target.waitForExistence(timeout: 8), id)
                XCTAssertEqual(heading.label, title)
                XCTAssertEqual(progress.label, "\(index + 1)/\(lessons.count)")
                XCTAssertEqual(app.buttons["tour.back"].isEnabled, index != 0)
                XCTAssertFalse(app.switches["tour.dontShowAgain"].exists)
                XCTAssertFalse(app.buttons["monitoring.settings.done"].isHittable)
                XCTAssertGreaterThan(target.frame.height, 10)
                XCTAssertTrue(app.frame.contains(target.frame))
                for control in [tourTitle, heading, progress, instruction, next,
                                app.buttons["tour.chooser"], app.buttons["tour.close"]] {
                    XCTAssertTrue(control.isHittable && app.frame.contains(control.frame), control.identifier)
                }
                XCTAssertGreaterThanOrEqual(next.frame.height.rounded(), 44)
                saveScreenshot("230-iphone-essentials-\(index + 1)-\(id)-\(appearance)", app: app)

                if needsTap { target.tap() } else { next.tap() }
            }

            XCTAssertTrue(tour.waitForNonExistence(timeout: 5))
            XCTAssertTrue(entry.isHittable)
            app.buttons["dashboard.chooseView.skip"].tap()
            XCTAssertTrue(entry.waitForNonExistence(timeout: 5))
            openFleetSettings(in: app)
            let replay = app.buttons["monitoring.featureTour"]
            reveal(replay, in: app)
            XCTAssertTrue(replay.label.contains("Essentials walkthrough"))
            replay.tap()
            XCTAssertTrue(app.staticTexts["tour.step.overview"].waitForExistence(timeout: 8))
            app.buttons["tour.chooser"].tap()
            XCTAssertTrue(app.buttons["tour.jump.pools"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["tour.jump.openCoins"].exists)
            app.buttons["tour.jump.pools"].tap()
            XCTAssertTrue(app.staticTexts["tour.step.pools"].waitForExistence(timeout: 8))
            app.buttons["tour.close"].tap()
            XCTAssertTrue(tour.waitForNonExistence(timeout: 5))
            XCTAssertTrue(replay.isHittable)
            app.terminate()
        }
    }

    func testEssentialsWalkthroughKeepsNavigationVisibleAtLargestTextSize() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }
        app.launchArguments = [
            "--ui-testing", "--ui-test-dashboard-fresh", "--ui-test-reduce-motion",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        app.launch()

        let entry = app.buttons["dashboard.chooseView.walkthrough"]
        reveal(entry, in: app)
        entry.tap()
        XCTAssertTrue(app.staticTexts["tour.step.overview"].waitForExistence(timeout: 8))
        let choices = app.buttons["tour.chooser"]
        XCTAssertTrue(choices.isHittable)
        choices.tap()
        app.buttons["tour.jump.dashboardView"].tap()
        XCTAssertTrue(app.staticTexts["tour.step.dashboardView"].waitForExistence(timeout: 8))

        let tour = app.descendants(matching: .any)["tour.view"].firstMatch
        let done = app.buttons["tour.done"]
        XCTAssertTrue(app.buttons["tour.close"].isHittable)
        for control in [app.buttons["tour.back"], done] {
            XCTAssertTrue(control.isHittable && app.frame.contains(control.frame), control.identifier)
            XCTAssertGreaterThanOrEqual(control.frame.height.rounded(), 44, control.identifier)
        }
        done.tap()
        XCTAssertTrue(tour.waitForNonExistence(timeout: 5))
        XCTAssertTrue(entry.exists)
    }

    func testCurrentGuidedDemoInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openFleetSettings(in: app)
            let entry = app.buttons["monitoring.featureTour"]
            reveal(entry, in: app)
            entry.tap()

            let progress = app.staticTexts["tour.progress"]
            let highlight = app.descendants(matching: .any)["tour.highlight"].firstMatch
            XCTAssertTrue(app.staticTexts["tour.step.overview"].waitForExistence(timeout: 5))
            XCTAssertTrue(highlight.waitForExistence(timeout: 5))
            XCTAssertEqual(progress.label, "1/17")
            XCTAssertFalse(app.buttons["tour.back"].isEnabled)
            saveScreenshot("80-iphone-\(appearance)", app: app)

            app.buttons["tour.chooser"].tap()
            app.buttons["tour.jump.chooseDGB"].tap()
            let spotlight = app.buttons["tour.tapTarget"]
            XCTAssertTrue(spotlight.waitForExistence(timeout: 8))
            XCTAssertEqual(spotlight.label, "Turn on DigiByte in the demo")
            XCTAssertEqual(progress.label, "6/17")
            saveScreenshot("80-iphone-\(appearance)-lesson", app: app)
            spotlight.tap()
            XCTAssertTrue(app.staticTexts["tour.step.coinResult"].waitForExistence(timeout: 5))
            XCTAssertTrue(highlight.waitForExistence(timeout: 8))
            XCTAssertEqual(progress.label, "7/17")

            app.buttons["tour.close"].tap()
            XCTAssertTrue(app.navigationBars["App settings"].waitForExistence(timeout: 5))
            app.terminate()
        }
    }
}
