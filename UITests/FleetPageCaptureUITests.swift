import XCTest

/// Accepts and captures screenshots of all navigable app screens and modal sheet flows
/// in Hash Fleet, saving PNG files directly to the designated scratch directory.
@MainActor
final class FleetPageCaptureUITests: XCTestCase {
    var outputDir: URL {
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
}

extension FleetPageCaptureUITests {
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
            let bitcoin = app.descendants(matching: .any)["dashboard.chain.BTC"].firstMatch
            XCTAssertTrue(bitcoin.waitForExistence(timeout: 5))
            XCTAssertTrue(bitcoin.label.contains("Block reward 3.125 BTC. ≈ $250,000 per block."), bitcoin.label)
            XCTAssertFalse(bitcoin.label.contains("Price ") || bitcoin.label.contains("$80,000"), bitcoin.label)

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
}
