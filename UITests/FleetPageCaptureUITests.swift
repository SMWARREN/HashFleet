import XCTest

/// Accepts and captures screenshots of all navigable app screens and modal sheet flows
/// in Hash Fleet, saving PNG files directly to the designated scratch directory.
@MainActor
final class FleetPageCaptureUITests: XCTestCase {
    private var outputDir: URL {
        if let path = ProcessInfo.processInfo.environment["HASHFLEET_SCREENSHOT_DIR"], !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return FileManager.default.temporaryDirectory
            .appendingPathComponent("HashFleetScreenshots", isDirectory: true)
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
    }

    func saveScreenshot(_ name: String, app: XCUIApplication) {
        let screenshot = app.screenshot()
        let fileURL = outputDir.appendingPathComponent("\(name).png")
        do {
            try screenshot.pngRepresentation.write(to: fileURL)
            print("[FLEET_PAGE_CAPTURE] Wrote \(fileURL.path)")
        } catch {
            XCTFail("[FLEET_PAGE_CAPTURE] Failed to write \(fileURL.path): \(error)")
        }
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func reveal(_ element: XCUIElement, in app: XCUIApplication, towardTop: Bool = false) {
        for _ in 0..<16 {
            if element.exists && element.isHittable { return }
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: towardTop ? 0.25 : 0.58))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: towardTop ? 0.58 : 0.22))
            start.press(forDuration: 0.01, thenDragTo: end)
        }
    }

    func firstMinerCard(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'dashboard.miner.'")).firstMatch
    }

    func minerCard(named name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'dashboard.miner.' AND label CONTAINS %@", name)
        ).firstMatch
    }

    func testCurrentMiningAchievementsInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            for sampleHistory in [false, true] {
                app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion"]
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                if sampleHistory { app.launchArguments.append("--ui-test-achievement-history") }
                app.launch()
                openFleetSettings(in: app)
                let route = app.buttons["monitoring.achievements"]
                reveal(route, in: app)
                route.tap()

                XCTAssertTrue(app.navigationBars["Mining Achievements"].waitForExistence(timeout: 5))
                let blocks = app.descendants(matching: .any)["achievements.blocksCount"].firstMatch
                let shares = app.descendants(matching: .any)["achievements.sharesCount"].firstMatch
                if sampleHistory {
                    let block = app.descendants(matching: .any)["achievements.event.1"].firstMatch
                    let share = app.descendants(matching: .any)["achievements.event.2"].firstMatch
                    XCTAssertTrue(block.waitForExistence(timeout: 5))
                    XCTAssertTrue(block.label.contains("890123"), block.debugDescription)
                    XCTAssertTrue(share.label.contains("18.40G"), share.debugDescription)
                    XCTAssertTrue(app.staticTexts["Sample history"].exists)
                    XCTAssertTrue(blocks.label.contains("1"))
                    XCTAssertTrue(shares.label.contains("2"))
                    saveScreenshot("78-iphone-\(appearance)", app: app)

                    app.buttons["achievements.filter"].tap()
                    app.buttons["Best Shares"].tap()
                    XCTAssertTrue(block.waitForNonExistence(timeout: 5))
                    XCTAssertTrue(share.exists)
                    XCTAssertTrue(blocks.label.contains("1"))
                } else {
                    XCTAssertTrue(app.staticTexts["No achievements yet"].waitForExistence(timeout: 5))
                    XCTAssertTrue(app.descendants(matching: .any)["achievements.bitsy"].firstMatch.exists)
                    XCTAssertTrue(blocks.label.contains("0"))
                    XCTAssertTrue(shares.label.contains("0"))
                    saveScreenshot("78-iphone-\(appearance)-empty", app: app)
                }
                app.terminate()
            }
        }
    }

    func testCurrentMinerSortAndDisplayInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }
        let sortIDs = ["name", "address", "hashrate", "power", "temperature", "acceptedShares", "uptime", "firmware"]

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            if appearance == "dark" { app.launchArguments.append("--ui-test-dashboard-essentials") }
            app.launch()

            let display = app.buttons["dashboard.minerDisplay"]
            reveal(display, in: app)
            display.tap()
            let sheet = app.scrollViews["minerDisplay.sheet"]
            XCTAssertTrue(sheet.waitForExistence(timeout: 5))
            let title = sheet.staticTexts["minerDisplay.title"]
            let sortButtons = sortIDs.map { sheet.buttons["minerDisplay.sort.\($0)"] }
            let hash = sheet.buttons["minerDisplay.sort.hashrate"]
            let ascending = sheet.buttons["minerDisplay.ascending"]
            let descending = sheet.buttons["minerDisplay.descending"]
            let compact = sheet.switches["minerDisplay.compact"]
            let done = sheet.buttons["minerDisplay.done"]
            XCTAssertEqual(title.label, "Sort and display miners")
            XCTAssertTrue(sheet.buttons["minerDisplay.sort.name"].isSelected)
            XCTAssertTrue(ascending.isSelected)
            XCTAssertEqual(compact.value as? String, "1")
            for element in [title, ascending, descending, compact, done] + sortButtons {
                XCTAssertTrue(element.isHittable && sheet.frame.contains(element.frame), element.identifier)
            }
            for element in sortButtons + [ascending, descending, done] {
                XCTAssertGreaterThanOrEqual(element.frame.height.rounded(), 44, element.identifier)
            }

            hash.tap()
            descending.tap()
            XCTAssertTrue(hash.isSelected)
            XCTAssertTrue(descending.isSelected)
            saveScreenshot("192-iphone-miner-sort-display-\(appearance)", app: app)

            compact.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
            XCTAssertEqual(compact.value as? String, "0")
            done.tap()
            XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
            let expanded = app.buttons["Collapse Workshop Gamma card"]
            reveal(expanded, in: app)
            XCTAssertTrue(expanded.exists)
            let workshop = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
                "dashboard.miner.", "Workshop Gamma")).firstMatch
            let office = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
                "dashboard.miner.", "Office Gamma")).firstMatch
            XCTAssertTrue(workshop.exists && office.exists)
            XCTAssertLessThan(workshop.frame.minY, office.frame.minY)

            reveal(display, in: app, towardTop: true)
            display.tap()
            XCTAssertTrue(sheet.waitForExistence(timeout: 5))
            XCTAssertTrue(hash.isSelected)
            XCTAssertTrue(descending.isSelected)
            XCTAssertEqual(compact.value as? String, "0")
            compact.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
            done.tap()
            XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
            let collapsed = app.buttons["Expand Workshop Gamma card"]
            reveal(collapsed, in: app)
            XCTAssertTrue(collapsed.exists)
            app.terminate()
        }
    }

    func testCurrentSoloOddsAssumptionsInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let year = app.buttons["dashboard.soloOddsWindow.year"]
            reveal(year, in: app)
            year.tap()
            XCTAssertTrue(year.isSelected)

            let assumptions = app.buttons["dashboard.soloAssumptions"]
            reveal(assumptions, in: app)
            assumptions.tap()

            let sheet = app.scrollViews["soloAssumptions.sheet"]
            let title = app.staticTexts["soloAssumptions.title"]
            let period = app.staticTexts["soloAssumptions.period"]
            let demo = app.staticTexts["soloAssumptions.demo"]
            let chance = app.staticTexts["soloAssumptions.chance"]
            let rate = app.staticTexts["soloAssumptions.hashrate"]
            let reward = app.staticTexts["soloAssumptions.reward"]
            let done = app.buttons["soloAssumptions.done"]
            XCTAssertTrue(sheet.waitForExistence(timeout: 5))
            XCTAssertEqual(title.label, "Solo odds assumptions")
            XCTAssertEqual(period.label, "1-year scenario")
            XCTAssertEqual(demo.label, "Sample fleet readings and prices")
            XCTAssertTrue(chance.label.contains("steady hashrate and difficulty"))
            XCTAssertTrue(rate.label.contains("Pool rotation"))
            XCTAssertTrue(reward.label.contains("excluding transaction fees"))
            XCTAssertGreaterThanOrEqual(done.frame.height.rounded(), 44)
            for element in [title, period, demo, chance, rate, reward, done] {
                XCTAssertTrue(element.isHittable && sheet.frame.contains(element.frame), element.identifier)
            }
            saveScreenshot("191-iphone-solo-odds-assumptions-\(appearance)", app: app)
            done.tap()
            XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
            XCTAssertTrue(year.isSelected)

            if appearance == "light" {
                let day = app.buttons["dashboard.soloOddsWindow.day"]
                reveal(day, in: app, towardTop: true)
                day.tap()
                XCTAssertTrue(day.isSelected)
                reveal(assumptions, in: app)
                assumptions.tap()
                XCTAssertTrue(period.waitForExistence(timeout: 5))
                XCTAssertEqual(period.label, "1-day scenario")
                done.tap()
                XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
            }
            app.terminate()
        }
    }

    func testSoloOddsAssumptionsFromBothDashboardModes() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for essentials in [true, false] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion"]
            if essentials {
                app.launchArguments += ["--ui-test-dashboard-essentials", "--ui-test-light-appearance"]
            } else {
                app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            }
            app.launch()

            let day = app.buttons["dashboard.soloOddsWindow.day"]
            reveal(day, in: app)
            day.tap()
            XCTAssertTrue(day.isSelected)
            let action = app.buttons["dashboard.soloAssumptions"]
            reveal(action, in: app)
            XCTAssertTrue(action.isHittable)
            action.tap()

            let period = app.staticTexts["soloAssumptions.period"]
            XCTAssertTrue(period.waitForExistence(timeout: 5))
            XCTAssertEqual(period.label, "1-day scenario")
            let reward = app.staticTexts["soloAssumptions.reward"]
            reveal(reward, in: app)
            XCTAssertTrue(reward.label.contains("excluding transaction fees"))
            let done = app.buttons["soloAssumptions.done"]
            reveal(done, in: app)
            done.tap()
            XCTAssertTrue(period.waitForNonExistence(timeout: 5))
            XCTAssertTrue(day.isSelected)
            app.terminate()
        }
    }

    func testCurrentCoinSelectionInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            let route = app.buttons["dashboard.coinSelection"]
            reveal(route, in: app)
            route.tap()

            let bar = app.navigationBars["Coins to show"]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            let automatic = app.switches["coinSelection.automatic"]
            XCTAssertEqual(automatic.value as? String, "1")
            let summary = app.descendants(matching: .any)["coinSelection.summary"].firstMatch
            XCTAssertTrue(summary.label.contains("1 coin shown"), summary.debugDescription)
            XCTAssertTrue(app.staticTexts["Bitcoin"].exists)
            XCTAssertFalse(app.switches["coinSelection.BTC"].exists)
            saveScreenshot("79-iphone-\(appearance)-automatic", app: app)

            automatic.switches.firstMatch.tap()
            XCTAssertEqual(automatic.value as? String, "0")
            let dgb = app.switches["coinSelection.DGB"]
            XCTAssertEqual(dgb.value as? String, "0")
            XCTAssertEqual(app.switches["coinSelection.BTC"].value as? String, "1")
            saveScreenshot("79-iphone-\(appearance)", app: app)

            app.buttons["coinSelection.none"].tap()
            XCTAssertTrue(summary.label.contains("0 coins shown"))
            dgb.switches.firstMatch.tap()
            XCTAssertTrue(summary.label.contains("1 coin shown"))
            app.buttons["coinSelection.all"].tap()
            XCTAssertTrue(summary.label.contains("6 coins shown"))
            automatic.switches.firstMatch.tap()
            XCTAssertTrue(summary.label.contains("1 coin shown"))
            XCTAssertFalse(dgb.exists)
            app.terminate()
        }
    }

    // MARK: - 1. Empty State & Onboarding & Add Miner Sheet

    func testCapture01_EmptyStateAndAddMinerSheet() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        defer { app.terminate() }

        // Dashboard empty state (no miners)
        XCTAssertTrue(app.buttons["dashboard.connectFirstMiner"].waitForExistence(timeout: 8))
        saveScreenshot("01_dashboard_empty_state", app: app)

        // Open Add Miner sheet
        app.buttons["dashboard.addMiner"].tap()
        XCTAssertTrue(app.textFields["addMiner.address"].waitForExistence(timeout: 5))
        saveScreenshot("02_add_miner_sheet_empty", app: app)

        // Fill Add Miner form
        let addressField = app.textFields["addMiner.address"]
        addressField.tap()
        addressField.typeText("192.168.1.150")
        saveScreenshot("03_add_miner_sheet_filled", app: app)

        // Tap cancel to dismiss
        if app.buttons["Cancel"].exists {
            app.buttons["Cancel"].tap()
        }
    }

    // MARK: - 2. Launch Splash

    func testCapture02_LaunchSplash() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--show-launch-splash", "--ui-test-hold-splash"]
        app.launch()
        defer { app.terminate() }

        let splash = app.descendants(matching: .any)["launch.splash"]
        XCTAssertTrue(splash.waitForExistence(timeout: 5))
        saveScreenshot("04_launch_splash", app: app)

        if app.buttons["launch.continue"].exists {
            app.buttons["launch.continue"].tap()
        }
    }

    // MARK: - 3. Demo Fleet Dashboard & Cards

    func testCapture03_DashboardDemoFleet() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo"]
        app.launch()
        defer { app.terminate() }

        XCTAssertTrue(app.navigationBars["Hash Fleet"].waitForExistence(timeout: 8))
        saveScreenshot("05_dashboard_demo_top", app: app)

        // Scroll down to view miner cards and middle sections
        app.swipeUp()
        saveScreenshot("06_dashboard_demo_miners", app: app)

        // History is now prominent, not hidden behind a disclosure.
        let chart = app.descendants(matching: .any)["dashboard.historyChart"].firstMatch
        XCTAssertTrue(chart.waitForExistence(timeout: 5))
        reveal(chart, in: app, towardTop: true)
        saveScreenshot("07_dashboard_history_visible", app: app)
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["dashboard.historySelection.timestamp"].waitForExistence(timeout: 5))
        saveScreenshot("08_dashboard_history_point_selected", app: app)

        // Scroll to Pools card
        let poolsCard = app.descendants(matching: .any)["fleetPools.card"].firstMatch
        if poolsCard.waitForExistence(timeout: 5) {
            reveal(poolsCard, in: app)
            saveScreenshot("09_dashboard_pools_card", app: app)
        }

        // Scroll to Chain / Network summary card
        let chainCard = app.descendants(matching: .any)["dashboard.chains"].firstMatch
        if chainCard.waitForExistence(timeout: 5) {
            reveal(chainCard, in: app)
            saveScreenshot("10_dashboard_chain_card", app: app)
        }

        // Expand first miner card details / settings menu from dashboard
        let settingsPrefix = "identifier BEGINSWITH 'dashboard.card.settings.'"
        let firstSettingsBtn = app.buttons.matching(NSPredicate(format: settingsPrefix)).firstMatch
        if firstSettingsBtn.waitForExistence(timeout: 5) {
            reveal(firstSettingsBtn, in: app)
            firstSettingsBtn.tap()
            saveScreenshot("11_dashboard_card_settings_menu_opened", app: app)
            // Tap outside or dismiss menu
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.1)).tap()
        }
    }

    func testCurrentHashratePointInspectionInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let chart = app.descendants(matching: .any)["dashboard.historyChart"].firstMatch
            XCTAssertTrue(chart.waitForExistence(timeout: 8))
            reveal(chart, in: app)
            let heading = app.staticTexts["Hashrate trend"].firstMatch
            XCTAssertTrue(heading.exists)
            let unselectedOffset = chart.frame.minY - heading.frame.minY
            chart.coordinate(withNormalizedOffset: CGVector(dx: 0.43, dy: 0.5)).tap()

            let timestamp = app.staticTexts["dashboard.historySelection.timestamp"]
            let rate = app.staticTexts["dashboard.historySelection.rate"]
            let clear = app.buttons["dashboard.historySelection.clear"]
            XCTAssertTrue(timestamp.waitForExistence(timeout: 5))
            XCTAssertTrue(rate.label.contains("TH/s"))
            XCTAssertEqual(chart.frame.minY - heading.frame.minY, unselectedOffset, accuracy: 2,
                           "Inspecting a point should keep the plot in place within the trend card")
            XCTAssertGreaterThan(timestamp.frame.minY, chart.frame.maxY)
            XCTAssertTrue(clear.isHittable)
            XCTAssertGreaterThanOrEqual(clear.frame.height, 44)
            saveScreenshot("196-iphone-hashrate-reading-\(appearance)", app: app)

            let initialTime = timestamp.label
            let start = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.43, dy: 0.5))
            let end = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
            start.press(forDuration: 0.15, thenDragTo: end)
            XCTAssertNotEqual(timestamp.label, initialTime)
            clear.tap()
            XCTAssertFalse(clear.exists)
            app.terminate()
        }
    }

    func testCurrentPopulatedSavedFleetInBothViewsAndAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let servers = try (0..<3).map { _ in try LoopbackMinerServer() }
        defer { servers.forEach { $0.stop() } }
        let ports = try servers.enumerated().map { index, server in
            server.setInfoResponse(status: 200, json: """
            {"hostname":"bench-\(index + 1)","version":"v2.13.0","macAddr":"02:00:00:00:00:0\(index + 1)",
             "ASICModel":"BM1370","hashRate":\(980 + index * 255),"power":\(16 + index * 4),
             "temp":\(49 + index * 3),"fanspeed":65,"fanrpm":4200,"uptimeSeconds":1200}
            """)
            return try XCTUnwrap(try server.start().split(separator: ":").last)
        }
        let app = XCUIApplication()
        defer { app.terminate() }
        for mode in ["full", "essentials"] {
            for appearance in ["light", "dark"] {
                app.launchArguments = ["--ui-testing", "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
                    + ports.map { "--ui-test-loopback-review-port=\($0)" }
                if mode == "essentials" { app.launchArguments.append("--ui-test-dashboard-essentials") }
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                app.launch()

                let heading = app.staticTexts["dashboard.minerSectionTitle"]
                XCTAssertTrue(heading.waitForExistence(timeout: 8))
                XCTAssertEqual(heading.label, "Your miners")
                XCTAssertFalse(app.buttons["dashboard.connectFirstMiner"].exists)
                XCTAssertFalse(app.staticTexts["dashboard.demoHeading"].exists)
                let cards = (1...3).map { minerCard(named: "Bench Miner \($0)", in: app) }
                XCTAssertTrue(app.staticTexts["3 of 3 online"].firstMatch.waitForExistence(timeout: 8))
                let capture = "108-iphone-saved-fleet-\(mode)-\(appearance)"
                saveScreenshot(capture, app: app)

                let last = try XCTUnwrap(cards.last)
                reveal(last, in: app)
                XCTAssertTrue(last.isHittable)
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.78))
                let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.60))
                if last.frame.maxY > app.frame.maxY - 40 {
                    start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
                }
                for card in cards {
                    XCTAssertTrue(card.isHittable)
                    XCTAssertTrue(card.label.localizedCaseInsensitiveContains("online"))
                }
                saveScreenshot("\(capture)-miners", app: app)
                app.terminate()
            }
        }
    }

    func testCurrentDemoDashboardThroughLaunchInBothAppearances() {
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
            XCTAssertTrue(app.buttons["dashboard.connectFirstMiner"].waitForExistence(timeout: 8))

            let demo = app.buttons["dashboard.exploreDemo"]
            reveal(demo, in: app)
            XCTAssertTrue(demo.isHittable)
            demo.tap()

            let heading = app.staticTexts["dashboard.demoHeading"]
            XCTAssertTrue(heading.waitForExistence(timeout: 8))
            XCTAssertTrue(heading.isHittable)
            captureCurrentDemoOverview(app, appearance: appearance, mode: "full")

            app.buttons["dashboard.addMiner"].tap()
            XCTAssertTrue(app.staticTexts["Connect a miner"].waitForExistence(timeout: 5))
            app.buttons["addMiner.dismiss"].tap()
            XCTAssertTrue(heading.waitForExistence(timeout: 5))

            chooseView("Essentials", in: app)
            captureCurrentDemoOverview(app, appearance: appearance, mode: "essentials")

            let exit = app.buttons["dashboard.exitDemo"]
            reveal(exit, in: app, towardTop: true)
            exit.tap()
            XCTAssertTrue(app.buttons["dashboard.connectFirstMiner"].waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    private func captureCurrentDemoOverview(_ app: XCUIApplication, appearance: String, mode: String) {
        let chart = app.descendants(matching: .any)["dashboard.historyChart"].firstMatch
        let heading = app.staticTexts["dashboard.demoHeading"]
        reveal(heading, in: app, towardTop: true)
        XCTAssertTrue(heading.isHittable)
        XCTAssertGreaterThanOrEqual(heading.frame.minY, app.navigationBars["Hash Fleet"].frame.maxY)
        let miners = app.staticTexts["dashboard.minerSectionTitle"]
        let share = app.descendants(matching: .any)["dashboard.hashrateShare"].firstMatch
        XCTAssertTrue(chart.waitForExistence(timeout: 5))
        XCTAssertTrue(chart.isHittable)
        XCTAssertEqual(miners.label, "Sample miners")
        XCTAssertEqual(share.exists, mode == "full")
        XCTAssertEqual(app.descendants(matching: .any)["dashboard.fleetDetails"].firstMatch.exists, mode == "essentials")
        XCTAssertTrue(app.descendants(matching: .any)["dashboard.chains"].firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any)["dashboard.historyRanges"].firstMatch.exists)
        if mode == "essentials" {
            XCTAssertTrue(app.buttons["dashboard.historyRangeMenu"].exists)
            XCTAssertTrue(app.buttons["dashboard.viewHistory"].exists)
        } else {
            XCTAssertTrue(app.buttons["dashboard.historyRange.oneMinute"].exists)
            XCTAssertTrue(app.buttons["dashboard.historyDisplay"].exists)
        }
        saveScreenshot("05-iphone-\(mode)-\(appearance)", app: app)
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.5)).tap()
        let selection = app.staticTexts["dashboard.historySelection.timestamp"]
        XCTAssertTrue(selection.waitForExistence(timeout: 5))
        if mode == "full" { saveScreenshot("08-iphone-\(mode)-\(appearance)", app: app) }
        app.buttons["dashboard.historySelection.clear"].tap()
        if mode == "full" {
            let moveStart = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.86))
            let moveEnd = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42))
            moveStart.press(forDuration: 0.12, thenDragTo: moveEnd)
            XCTAssertTrue(miners.isHittable)
            XCTAssertTrue(firstMinerCard(in: app).isHittable)
            saveScreenshot("06-iphone-\(mode)-\(appearance)", app: app)
            reveal(heading, in: app, towardTop: true)
        }
    }

    private func chooseView(_ title: String, in app: XCUIApplication) {
        let settings = app.buttons["dashboard.settingsMenu"]
        XCTAssertTrue(settings.isHittable)
        settings.tap()
        let viewMenu = app.buttons["dashboard.viewMode"].firstMatch
        let menu = viewMenu.exists ? viewMenu : app.buttons["View"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        let item = app.buttons[title].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.tap()
    }

    // MARK: - 4. Pool Icon Demo Gallery

    func testCapture04_PoolIconDemoGallery() throws {
        let app = XCUIApplication()
        defer { app.terminate() }
        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--show-launch-splash", "--ui-test-hold-splash",
                                   "--ui-test-offline-demo", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let splash = app.buttons["launch.continue"]
            XCTAssertTrue(splash.waitForExistence(timeout: 8))
            splash.tap()
            let settings = app.buttons["dashboard.settingsMenu"]
            XCTAssertTrue(settings.waitForExistence(timeout: 8))
            settings.tap()
            app.buttons["dashboard.openSettings"].tap()
            let entry = app.buttons["monitoring.poolIconDemo"]
            reveal(entry, in: app)
            XCTAssertTrue(entry.isHittable)
            entry.tap()

            let gallery = app.staticTexts["demo.pool.heading"]
            XCTAssertTrue(gallery.waitForExistence(timeout: 8))
            XCTAssertTrue(gallery.isHittable)
            XCTAssertEqual(app.buttons.matching(
                NSPredicate(format: "identifier BEGINSWITH 'demo.pool.miner.'")
            ).count, 7)
            saveScreenshot("12-iphone-\(appearance)", app: app)

            let scrollStart = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.79))
            let scrollEnd = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.40))
            scrollStart.press(forDuration: 0.10, thenDragTo: scrollEnd)
            let digibyte = app.buttons["demo.pool.miner.6"]
            reveal(digibyte, in: app)
            XCTAssertTrue(digibyte.isHittable)
            XCTAssertTrue(digibyte.label.contains("DGB · SoloPool"))
            saveScreenshot("13-iphone-\(appearance)", app: app)

            digibyte.tap()
            let changePool = app.buttons["demo.pool.change"]
            XCTAssertTrue(changePool.waitForExistence(timeout: 6))
            changePool.tap()
            let ckpool = app.buttons["demo.pool.select.0"]
            XCTAssertTrue(ckpool.waitForExistence(timeout: 5))
            ckpool.tap()
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(gallery.waitForExistence(timeout: 6))
            XCTAssertTrue(digibyte.label.contains("BTC · CKPool"))
            app.terminate()
        }
    }

    // MARK: - 5. Network Insights & CKPool Lookup

    func testCapture05_NetworkInsightsAndCKPoolLookup() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo"]
        app.launch()
        defer { app.terminate() }

        XCTAssertTrue(app.navigationBars["Hash Fleet"].waitForExistence(timeout: 8))
        // Scroll down to Network card
        let networkBtn = app.buttons["dashboard.networkDetails"]
        reveal(networkBtn, in: app)
        if networkBtn.waitForExistence(timeout: 5) {
            networkBtn.tap()
        } else {
            let netLink = app.staticTexts["Network"].firstMatch
            reveal(netLink, in: app)
            netLink.tap()
        }

        XCTAssertTrue(app.navigationBars["Network insights"].waitForExistence(timeout: 6))
        saveScreenshot("14_network_insights_top", app: app)

        app.swipeUp()
        saveScreenshot("15_network_insights_scrolled", app: app)

        // Tap CKPool lookup link
        let lookupBtn = app.buttons["insights.lookup"]
        if lookupBtn.waitForExistence(timeout: 5) {
            reveal(lookupBtn, in: app)
            lookupBtn.tap()
            XCTAssertTrue(app.navigationBars["CKPool lookup"].waitForExistence(timeout: 5))
            saveScreenshot("16_ckpool_lookup_empty", app: app)

            // Enter a sample address and lookup
            let addrField = app.textFields["poolLookup.address"]
            if addrField.waitForExistence(timeout: 4) {
                addrField.tap()
                addrField.typeText("1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa")
                saveScreenshot("17_ckpool_lookup_address_entered", app: app)
            }
            // Go back to Network
            app.navigationBars.buttons.firstMatch.tap()
        }

        // Go back to Fleet
        app.navigationBars.buttons.firstMatch.tap()
    }

    // MARK: - 6. Miner Detail View & All Inner Subsections

    func testCurrentMinerNoticeInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion",
                                   "--preview-number-first", "--preview-number-first-detail", "--ui-test-fallback-notice"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let miner = minerCard(named: "Workshop Gamma", in: app)
            reveal(miner, in: app)
            XCTAssertTrue(miner.label.contains("Mining fallback"))
            miner.tap()

            let title = app.staticTexts["detail.notice.title"]
            let message = app.staticTexts["detail.notice.message.0"]
            let mute = app.buttons["detail.notice.snooze"]
            let muted = app.descendants(matching: .any)["detail.notice.silencedStatus"].firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 8))
            XCTAssertEqual(title.label, "Miner notices")
            XCTAssertTrue(message.label.contains("Mining on the fallback pool"))
            XCTAssertTrue(mute.isHittable)
            XCTAssertGreaterThanOrEqual(mute.frame.height, 44)
            XCTAssertGreaterThan(title.frame.minY, app.navigationBars.firstMatch.frame.maxY)
            XCTAssertLessThan(mute.frame.maxY, app.frame.maxY)
            saveScreenshot("198-iphone-miner-notice-\(appearance)", app: app)

            mute.tap()
            XCTAssertTrue(muted.waitForExistence(timeout: 5))
            XCTAssertTrue(message.exists)
            XCTAssertFalse(mute.exists)
            saveScreenshot("198-iphone-miner-notice-muted-\(appearance)", app: app)

            app.navigationBars.buttons.firstMatch.tap()
            reveal(miner, in: app)
            let quietMiner = NSPredicate(format: "NOT (label CONTAINS %@)", "Mining fallback")
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: quietMiner, object: miner)],
                                        timeout: 5), .completed)
            miner.tap()
            XCTAssertTrue(muted.waitForExistence(timeout: 5))
            XCTAssertTrue(message.exists)
            app.terminate()
        }
    }

    func testCurrentMinerActivityInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion",
                                   "--preview-number-first", "--preview-number-first-detail", "--ui-test-uptime-history"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let miner = minerCard(named: "Workshop Gamma", in: app)
            reveal(miner, in: app)
            XCTAssertTrue(miner.isHittable)
            miner.tap()

            let activity = app.descendants(matching: .any)["detail.uptimeHeatmap"].firstMatch
            XCTAssertTrue(activity.waitForExistence(timeout: 8))
            let chart = app.descendants(matching: .any)["dashboard.historyChart"].firstMatch
            XCTAssertLessThan(chart.frame.maxY, activity.frame.minY)
            let viewportBottom = app.frame.maxY - 34
            for _ in 0..<3 where activity.frame.maxY > viewportBottom {
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.91))
                let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.69))
                start.press(forDuration: 0.05, thenDragTo: end)
            }
            XCTAssertEqual(activity.label, "Mining activity, last 24 hours")
            XCTAssertEqual(activity.value as? String, "Hashing 18 of last 24 hours. 2 with zero hashrate. 4 with no readings.")
            XCTAssertGreaterThan(activity.frame.minY, app.navigationBars.firstMatch.frame.maxY)
            XCTAssertLessThanOrEqual(activity.frame.maxY, viewportBottom)
            saveScreenshot("197-iphone-miner-activity-\(appearance)", app: app)
            app.terminate()
        }
    }

    func testCurrentMinerDiagnosticsInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion",
                                   "--preview-number-first", "--preview-number-first-detail"]
            if appearance == "light" {
                app.launchArguments.append("--ui-test-light-appearance")
            } else {
                app.launchArguments.append("--ui-test-dashboard-essentials")
            }
            app.launch()

            let miner = minerCard(named: "Workshop Gamma", in: app)
            reveal(miner, in: app)
            XCTAssertTrue(miner.isHittable)
            miner.tap()
            let link = app.buttons["detail.diagnostics"]
            reveal(link, in: app)
            XCTAssertTrue(link.isHittable)
            link.tap()

            XCTAssertTrue(app.navigationBars["Diagnostics"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["diagnostics.minerName"].label, "Workshop Gamma")
            XCTAssertTrue(app.staticTexts["Simulated readings"].exists)
            let readings = app.descendants(matching: .any)
            let power = readings["diagnostics.power"].firstMatch
            XCTAssertTrue(power.exists)
            XCTAssertTrue(power.label.contains("W"), power.label)
            saveScreenshot("104-iphone-diagnostics-\(appearance)", app: app)

            let category = app.buttons["diagnostics.category"]
            XCTAssertEqual(category.value as? String, "Electrical & clocks")
            category.tap()
            let cooling = app.buttons["Thermal & cooling"]
            XCTAssertTrue(cooling.waitForExistence(timeout: 5))
            cooling.tap()
            XCTAssertEqual(category.value as? String, "Thermal & cooling")
            let fan = readings["diagnostics.fan1.rpm"].firstMatch
            XCTAssertTrue(fan.waitForExistence(timeout: 5))
            XCTAssertTrue(fan.label.contains("RPM"), fan.label)
            XCTAssertFalse(power.exists)
            saveScreenshot("104-iphone-diagnostics-\(appearance)-cooling", app: app)
            app.terminate()
        }
    }

    func testCurrentFirmwareTelemetryInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion",
                                   "--preview-number-first", "--preview-number-first-detail",
                                   "--ui-test-asic-telemetry", "--ui-test-fallback-notice"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            let miner = minerCard(named: "Workshop Gamma", in: app)
            reveal(miner, in: app)
            XCTAssertTrue(miner.isHittable)
            miner.tap()
            let link = app.buttons["detail.firmwareTelemetryLink"]
            reveal(link, in: app)
            XCTAssertTrue(link.isHittable)
            link.tap()

            XCTAssertTrue(app.navigationBars["Firmware telemetry"].waitForExistence(timeout: 7))
            let pool = app.descendants(matching: .any)["detail.poolDiagnostics.transport"].firstMatch
            XCTAssertTrue(pool.label.contains("Using fallback pool"), pool.debugDescription)
            XCTAssertTrue(pool.label.contains("TLS configured"), pool.debugDescription)
            let domain = app.descendants(matching: .any)["detail.asicDomain.0.0"].firstMatch
            XCTAssertTrue(domain.waitForExistence(timeout: 5))
            XCTAssertTrue(domain.label.contains("building trend"), domain.label)
            saveScreenshot("96-iphone-\(appearance)", app: app)

            let disclosure = app.buttons["detail.asicTelemetry.disclosure"]
            reveal(disclosure, in: app)
            disclosure.tap()
            XCTAssertTrue(domain.waitForNonExistence(timeout: 5))
            XCTAssertTrue(pool.exists)
            disclosure.tap()
            XCTAssertTrue(domain.waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    func testCurrentFirmwareSnapshotAndRetainedDomainFallbacks() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let fixture = """
        {"hostname":"workshop-gamma","version":"v2.13.0","hashRate":1234,"power":19.5,"temp":51,
         "ASICModel":"BM1370","macAddr":"02:00:00:00:00:01","frequency":550,"coreVoltage":1120,
         "stratumURL":"primary.pool.invalid","stratumPort":3333,"isUsingFallbackStratum":false}
        """
        let page = app.navigationBars["Firmware telemetry"]
        let link = app.buttons["detail.firmwareTelemetryLink"]
        let unavailable = app.staticTexts["detail.firmwareTelemetry.unavailable.title"]
        let guidance = app.staticTexts["detail.firmwareTelemetry.unavailable.message"]
        let retained = app.staticTexts["detail.firmwareTelemetry.retained"]
        let domainNotice = app.staticTexts["detail.asicTelemetry.unsupportedDetail"]
        let pool = app.descendants(matching: .any)["detail.poolDiagnostics.transport"].firstMatch
        let total = app.descendants(matching: .any)["detail.asicTelemetry.minerTotal"].firstMatch

        for appearance in ["light", "dark"] {
            let arguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                             "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
                + (appearance == "light" ? ["--ui-test-light-appearance"] : [])
            server.setInfoResponse(status: 200, json: fixture)
            app.launchArguments = arguments + ["--ui-test-firmware-snapshot-unavailable"]
            app.launch()
            openCurrentMiner(app)
            reveal(link, in: app)
            link.tap()
            XCTAssertTrue(page.waitForExistence(timeout: 5))
            XCTAssertTrue(unavailable.waitForExistence(timeout: 5))
            XCTAssertEqual(unavailable.label, "Firmware readings unavailable")
            XCTAssertEqual(guidance.label, "Waiting for a snapshot from this miner.")
            XCTAssertFalse(pool.exists)
            XCTAssertFalse(app.scrollViews.containing(.staticText, identifier: unavailable.identifier).firstMatch.exists)
            XCTAssertTrue(app.frame.contains(guidance.frame))
            saveScreenshot("242-iphone-firmware-snapshot-unavailable-\(appearance)", app: app)
            app.terminate()

            app.launchArguments = arguments
            app.launch()
            openCurrentMiner(app)
            server.setInfoResponse(status: 503, json: #"{"error":"Offline fixture"}"#)
            app.buttons["detail.refresh"].tap()
            let offline = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "Offline"),
                                                    object: app.buttons["detail.statusDisclosure"])
            XCTAssertEqual(XCTWaiter.wait(for: [offline], timeout: 8), .completed)
            reveal(link, in: app)
            link.tap()
            XCTAssertTrue(retained.waitForExistence(timeout: 5))
            XCTAssertEqual(retained.label, "The readings below are retained from the last available snapshot.")
            XCTAssertEqual(domainNotice.label, "The last available snapshot had no hashrate readings for individual chips or domains.")
            XCTAssertTrue(pool.label.contains("Primary pool selected"))
            XCTAssertTrue(total.label.contains("Last known miner total"), total.debugDescription)
            XCTAssertTrue([total.label, total.value as? String ?? ""].joined(separator: " ").contains("1.23 TH/s"))
            XCTAssertFalse(app.buttons["detail.asicTelemetry.disclosure"].exists)
            for element in [retained, pool, domainNotice, total] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.debugDescription)
            }
            saveScreenshot("243-iphone-retained-telemetry-without-domains-\(appearance)", app: app)

            page.buttons.firstMatch.tap()
            server.setInfoResponse(status: 200, json: fixture)
            app.buttons["detail.refresh"].tap()
            let restored = XCTNSPredicateExpectation(predicate: NSPredicate(format: "NOT (label CONTAINS %@)", "Offline"),
                                                     object: app.buttons["detail.statusDisclosure"])
            XCTAssertEqual(XCTWaiter.wait(for: [restored], timeout: 8), .completed)
            reveal(link, in: app)
            link.tap()
            XCTAssertTrue(domainNotice.waitForExistence(timeout: 5))
            XCTAssertEqual(domainNotice.label, "The latest firmware response had no hashrate readings for individual chips or domains.")
            XCTAssertFalse(retained.exists)
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentRetainedFirmwareTelemetryInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let healthyInfo = """
        {"hostname":"workshop-gamma","version":"v2.13.0","hashRate":1234,"power":19.5,"temp":51,
         "ASICModel":"BM1370","macAddr":"02:00:00:00:00:01","frequency":550,"coreVoltage":1120,
         "stratumURL":"stratum.ckpool.org","stratumPort":3333,"isUsingFallbackStratum":false,"stratumTLS":1,
         "expectedHashrate":1240,"hashrateMonitor":{"asics":[{"domains":[310,305.2,309.7,307.1]}]}}
        """

        for appearance in ["light", "dark"] {
            server.setInfoResponse(status: 200, json: healthyInfo)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)

            let link = app.buttons["detail.firmwareTelemetryLink"]
            let bar = app.navigationBars["Firmware telemetry"]
            let notice = app.staticTexts["detail.firmwareTelemetry.retained"]
            let pool = app.descendants(matching: .any)["detail.poolDiagnostics.transport"].firstMatch
            let domain = app.descendants(matching: .any)["detail.asicDomain.0.0"].firstMatch
            let disclosure = app.buttons["detail.asicTelemetry.disclosure"]
            func openTelemetry() {
                reveal(link, in: app)
                XCTAssertTrue(link.isHittable)
                link.tap()
                XCTAssertTrue(bar.waitForExistence(timeout: 6))
                XCTAssertTrue(domain.waitForExistence(timeout: 6))
            }
            func backToMiner() {
                bar.buttons.firstMatch.tap()
                XCTAssertTrue(app.buttons["detail.refresh"].waitForExistence(timeout: 5))
            }

            openTelemetry()
            XCTAssertFalse(notice.exists)
            XCTAssertTrue(pool.label.contains("Primary pool selected"))
            XCTAssertTrue(domain.label.contains("310.0 GH/s"), domain.label)
            XCTAssertTrue(disclosure.label.contains("ASIC hashrate"))
            XCTAssertFalse(disclosure.label.contains("Last known"))
            backToMiner()

            server.setInfoResponse(status: 503, json: #"{"error":"Offline fixture"}"#)
            app.buttons["detail.refresh"].tap()
            let offline = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "Offline"),
                                                    object: app.buttons["detail.statusDisclosure"])
            XCTAssertEqual(XCTWaiter.wait(for: [offline], timeout: 8), .completed)
            openTelemetry()
            XCTAssertTrue(notice.waitForExistence(timeout: 5))
            XCTAssertEqual(notice.label, "The readings below are retained from the last available snapshot.")
            XCTAssertTrue(disclosure.label.contains("Last known ASIC hashrate"), disclosure.label)
            XCTAssertTrue(pool.label.contains("Primary pool selected"))
            XCTAssertTrue(domain.label.contains("310.0 GH/s"), domain.label)
            XCTAssertLessThan(notice.frame.maxY, pool.frame.minY)
            for element in [notice, pool, disclosure, domain] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            saveScreenshot("232-iphone-firmware-telemetry-retained-\(appearance)", app: app)

            disclosure.tap()
            XCTAssertTrue(domain.waitForNonExistence(timeout: 5))
            XCTAssertTrue(notice.exists)
            disclosure.tap()
            XCTAssertTrue(domain.waitForExistence(timeout: 5))
            backToMiner()

            server.setInfoResponse(status: 200, json: healthyInfo.replacingOccurrences(of: "310,305.2", with: "329.1,305.2"))
            app.buttons["detail.refresh"].tap()
            let recovered = XCTNSPredicateExpectation(predicate: NSPredicate(format: "NOT (label CONTAINS %@)", "Offline"),
                                                      object: app.buttons["detail.statusDisclosure"])
            XCTAssertEqual(XCTWaiter.wait(for: [recovered], timeout: 8), .completed)
            openTelemetry()
            XCTAssertFalse(notice.exists)
            XCTAssertTrue(disclosure.label.contains("ASIC hashrate"))
            XCTAssertFalse(disclosure.label.contains("Last known"))
            XCTAssertTrue(domain.label.contains("329.1 GH/s"), domain.label)
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentFirmwareTelemetryWithoutDomainReadingsInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion",
                                   "--preview-number-first", "--preview-number-first-detail"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let miner = minerCard(named: "Workshop Gamma", in: app)
            reveal(miner, in: app)
            miner.tap()
            let link = app.buttons["detail.firmwareTelemetryLink"]
            reveal(link, in: app)
            XCTAssertTrue(link.isHittable)
            link.tap()

            let title = app.staticTexts["detail.asicTelemetry.unsupported"]
            let detail = app.staticTexts["detail.asicTelemetry.unsupportedDetail"]
            let total = app.descendants(matching: .any)["detail.asicTelemetry.minerTotal"].firstMatch
            let pool = app.descendants(matching: .any)["detail.poolDiagnostics.transport"].firstMatch
            XCTAssertTrue(app.navigationBars["Firmware telemetry"].waitForExistence(timeout: 5))
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(title.label, "Per-domain hashrate unavailable")
            XCTAssertTrue(detail.label.contains("individual chips or domains"))
            XCTAssertTrue(total.label.contains("Miner total hashrate"))
            let displayedTotal = [total.label, total.value as? String ?? ""].joined(separator: " ")
            XCTAssertTrue(displayedTotal.contains("1.22 TH/s"), displayedTotal)
            XCTAssertFalse(app.buttons["detail.asicTelemetry.disclosure"].exists)
            XCTAssertFalse(app.descendants(matching: .any)["detail.asicDomain.0.0"].exists)
            for element in [title, detail, total, pool] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            saveScreenshot("162-iphone-firmware-domain-readings-unavailable-\(appearance)", app: app)
            app.terminate()
        }
    }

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

    private func captureCurrentMinerDetail(_ app: XCUIApplication, mode: String, appearance: String) {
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
