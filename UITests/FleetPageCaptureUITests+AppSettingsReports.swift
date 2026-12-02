import XCTest

extension FleetPageCaptureUITests {
    func testCurrentSnapshotPDFInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            app.launchArguments = [
                "--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-testing-mixed-fleet",
                "--ui-test-dashboard-essentials", "--ui-test-reduce-motion"
            ]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openFleetSettings(in: app)
            let route = app.buttons["monitoring.reports"]
            reveal(route, in: app)
            route.tap()
            let preview = app.buttons["fleetReport.previewPDF"]
            reveal(preview, in: app)
            preview.tap()

            let bar = app.navigationBars["Snapshot PDF"]
            XCTAssertTrue(bar.waitForExistence(timeout: 8))
            let page = app.staticTexts["fleetReport.pdfPage"]
            XCTAssertTrue(page.waitForExistence(timeout: 5))
            XCTAssertTrue(page.label.hasPrefix("Page 1 of "))
            XCTAssertFalse(app.buttons["fleetReport.pdf.previousPage"].isEnabled)
            let zoom = app.buttons["fleetReport.pdf.zoomIn"]
            XCTAssertTrue(zoom.isHittable && zoom.isEnabled)
            XCTAssertGreaterThanOrEqual(zoom.frame.width, 44)
            let fit = app.buttons["fleetReport.pdfFit"]
            XCTAssertTrue(fit.isHittable)
            saveScreenshot("72-iphone-\(appearance)", app: app)

            if appearance == "dark" { verifySnapshotPDFControls(in: app, page: page, fit: fit) }
            bar.buttons["Done"].tap()
            XCTAssertTrue(app.navigationBars["Fleet Reports"].waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    func testCurrentElectricityEstimatesInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            app.launchArguments = [
                "--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-dashboard-essentials", "--ui-test-reduce-motion"
            ]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openFleetSettings(in: app)
            let route = app.buttons["monitoring.energy"]
            reveal(route, in: app)
            route.tap()

            let bar = app.navigationBars["Electricity estimates"]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            let daily = app.descendants(matching: .any)["energy.dailyCostValue"].firstMatch
            XCTAssertTrue(daily.label.contains("Set your rate"), daily.debugDescription)
            let rate = app.textFields["energy.rateField"]
            reveal(rate, in: app)
            rate.tap()
            rate.typeText("0.15")
            bar.buttons["energy.keyboardDone"].tap()
            XCTAssertTrue(daily.label.contains("Set your rate"), daily.debugDescription)

            let save = app.buttons["energy.save"]
            reveal(save, in: app)
            XCTAssertGreaterThanOrEqual(save.frame.height, 44)
            save.tap()
            XCTAssertTrue(app.staticTexts["energy.feedback"].waitForExistence(timeout: 5))
            app.swipeDown()
            XCTAssertTrue(daily.label.contains("$0.18"), daily.debugDescription)
            saveScreenshot("73-iphone-\(appearance)", app: app)

            let load = app.descendants(matching: .any)["energy.monthlyCostValue"].firstMatch
            reveal(load, in: app)
            let monthlyText = [load.label] + load.staticTexts.allElementsBoundByIndex.map(\.label)
            XCTAssertTrue(monthlyText.joined(separator: " ").contains("$5.49"), load.debugDescription)
            let powerNow = app.descendants(matching: .any)["energy.history.powerNow"].firstMatch
            reveal(powerNow, in: app)
            XCTAssertTrue(powerNow.isHittable)
            let empty = app.staticTexts["energy.history.empty.title"]
            reveal(empty, in: app)
            XCTAssertEqual(empty.label, "No saved power readings yet")
            XCTAssertFalse(app.descendants(matching: .any)["energy.history.yesterday"].exists)
            saveScreenshot("73-iphone-\(appearance)-measured", app: app)
            app.terminate()
        }
    }

    func testCurrentMeasuredUseEmptyInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-dashboard-essentials", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openFleetSettings(in: app)
            let fleet = app.buttons["monitoring.fleet"]
            reveal(fleet, in: app)
            fleet.tap()
            let preferences = app.navigationBars["Preferences"]
            let storage = app.switches["preferences.telemetryStorageEnabled"]
            XCTAssertTrue(preferences.waitForExistence(timeout: 5))
            reveal(storage, in: app)
            if storage.value as? String == "1" { storage.switches.firstMatch.tap() }
            XCTAssertEqual(storage.value as? String, "0")
            preferences.buttons["BackButton"].tap()

            let route = app.buttons["monitoring.energy"]
            reveal(route, in: app)
            route.tap()
            let page = app.navigationBars["Electricity estimates"]
            XCTAssertTrue(page.waitForExistence(timeout: 5))
            let title = app.staticTexts["energy.history.empty.title"]
            let detail = app.staticTexts["energy.history.empty.detail"]
            let settings = app.buttons["energy.history.empty.preferences"]
            reveal(settings, in: app)
            XCTAssertEqual(title.label, "Telemetry storage is off")
            XCTAssertTrue(detail.label.contains("future power readings"))
            for element in [title, detail, settings] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertGreaterThanOrEqual(settings.frame.height.rounded(), 44)
            XCTAssertFalse(app.descendants(matching: .any)["energy.history.yesterday"].exists)
            XCTAssertFalse(app.descendants(matching: .any)["energy.history.chart"].exists)
            saveScreenshot("164-iphone-measured-use-empty-\(appearance)", app: app)

            settings.tap()
            XCTAssertTrue(preferences.waitForExistence(timeout: 5))
            XCTAssertTrue(storage.waitForExistence(timeout: 5))
            XCTAssertTrue(storage.isHittable && app.frame.contains(storage.frame))
            XCTAssertEqual(storage.value as? String, "0")
            storage.switches.firstMatch.tap()
            XCTAssertEqual(storage.value as? String, "1")
            preferences.buttons["BackButton"].tap()
            XCTAssertTrue(page.waitForExistence(timeout: 5))
            let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "No saved power readings yet"),
                                                    object: title)
            wait(for: [updated], timeout: 5)
            XCTAssertFalse(settings.exists)
            app.terminate()
        }
    }

    func testCurrentNetworkInsightsInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            // Demo must load its local sample even with public data disabled.
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            let route = app.buttons["dashboard.networkDetails"]
            reveal(route, in: app)
            route.tap()

            let bar = app.navigationBars["Network insights"]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Demo · not live"].exists)
            let refresh = app.buttons["insights.load"]
            XCTAssertTrue(refresh.isHittable && refresh.isEnabled)
            XCTAssertGreaterThanOrEqual(refresh.frame.height.rounded(), 44)
            XCTAssertTrue(app.staticTexts["BTC · USD"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.descendants(matching: .any)["insights.externalDataOff"].exists)
            saveScreenshot("74-iphone-\(appearance)", app: app)

            let backlog = app.staticTexts["Waiting transactions"]
            reveal(backlog, in: app)
            XCTAssertTrue(backlog.isHittable)
            let fee = app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Fastest", "sat/vB")
            ).firstMatch
            XCTAssertTrue(fee.exists)
            XCTAssertTrue(fee.label.contains("4"))
            let backlogFees = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Total pending fees")).firstMatch
            reveal(backlogFees, in: app)
            XCTAssertTrue(backlogFees.isHittable)
            saveScreenshot("74-iphone-\(appearance)-mempool", app: app)

            if appearance == "dark" {
                let lookup = app.buttons["insights.lookup"]
                reveal(lookup, in: app, towardTop: true)
                lookup.tap()
                XCTAssertTrue(app.navigationBars["CKPool lookup"].waitForExistence(timeout: 5))
                XCTAssertFalse(app.buttons["poolLookup.submit"].isEnabled)
            }
            app.terminate()
        }
    }

    func testCurrentNetworkInsightsWithExternalDataOffInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-dashboard-essentials", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let menu = app.buttons["dashboard.headerLogoButton"]
            XCTAssertTrue(menu.waitForExistence(timeout: 8))
            menu.tap()
            let tools = app.buttons["sidebar.moreTools"]
            reveal(tools, in: app)
            tools.tap()
            let network = app.buttons["sidebar.destination.network"]
            reveal(network, in: app)
            network.tap()

            let bar = app.navigationBars["Network insights"]
            let status = app.descendants(matching: .any)["insights.externalDataOff"].firstMatch
            let preferences = app.buttons["insights.externalDataPreferences"]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            XCTAssertTrue(status.label.contains("External network data is off"))
            XCTAssertFalse(app.buttons["insights.load"].exists)
            XCTAssertFalse(app.staticTexts["BTC · USD"].exists)
            for element in [status, preferences, app.buttons["insights.poolHub"],
                            app.buttons["insights.lookup"], app.buttons["insights.poolNetworks"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertGreaterThanOrEqual(preferences.frame.height.rounded(), 44)
            saveScreenshot("154-iphone-network-insights-data-off-\(appearance)", app: app)

            preferences.tap()
            let prefsBar = app.navigationBars["Preferences"]
            XCTAssertTrue(prefsBar.waitForExistence(timeout: 5))
            let toggle = app.switches["preferences.externalData"]
            XCTAssertTrue(toggle.waitForExistence(timeout: 5))
            XCTAssertTrue(toggle.isHittable)
            XCTAssertEqual(toggle.value as? String, "0")
            prefsBar.buttons["BackButton"].tap()
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            XCTAssertTrue(preferences.isHittable)
            app.terminate()
        }
    }

    func testCurrentConnectedPoolStatsWithExternalDataOffInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-dashboard-essentials", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let menu = app.buttons["dashboard.headerLogoButton"]
            XCTAssertTrue(menu.waitForExistence(timeout: 8))
            menu.tap()
            let tools = app.buttons["sidebar.moreTools"]
            reveal(tools, in: app)
            tools.tap()
            let network = app.buttons["sidebar.destination.network"]
            reveal(network, in: app)
            network.tap()
            let hub = app.buttons["insights.poolHub"]
            reveal(hub, in: app)
            hub.tap()

            let hubBar = app.navigationBars["Connected pool stats"]
            let title = app.staticTexts["poolHub.disabled.title"]
            let privacy = app.descendants(matching: .any)["poolHub.disabled.privacy"].firstMatch
            let settings = app.buttons["poolHub.disabled.openPreferences"]
            XCTAssertTrue(hubBar.waitForExistence(timeout: 5))
            for element in [title, privacy, settings] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertTrue(privacy.label.contains("payout address") && privacy.label.contains("public IP"))
            XCTAssertGreaterThanOrEqual(settings.frame.height.rounded(), 44)
            XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(
                format: "identifier BEGINSWITH 'poolHub.card.'"
            )).firstMatch.exists)
            saveScreenshot("153-iphone-connected-pools-data-off-\(appearance)", app: app)

            settings.tap()
            let prefs = app.navigationBars["Preferences"]
            XCTAssertTrue(prefs.waitForExistence(timeout: 5))
            let toggle = app.switches["preferences.externalData"]
            XCTAssertTrue(toggle.waitForExistence(timeout: 5))
            XCTAssertTrue(toggle.isHittable && app.frame.contains(toggle.frame))
            XCTAssertEqual(toggle.value as? String, "0")
            prefs.buttons["BackButton"].tap()
            XCTAssertTrue(hubBar.waitForExistence(timeout: 5))
            XCTAssertTrue(settings.isHittable)
            app.terminate()
        }
    }

    func testCurrentConnectedPoolResultFallbacks() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }
        for appearance in ["light", "dark"] {
            for outcome in ["unavailable", "unrecorded"] {
                app.launchArguments = ["--ui-testing", "--demo", "--ui-test-reduce-motion",
                                       "--ui-test-connected-pool-results=\(outcome)"]
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                app.launch()
                let network = app.buttons["dashboard.networkDetails"]
                reveal(network, in: app)
                network.tap()
                let hub = app.buttons["insights.poolHub"]
                reveal(hub, in: app)
                hub.tap()
                let page = app.navigationBars["Connected pool stats"]
                XCTAssertTrue(page.waitForExistence(timeout: 5))
                let card = app.descendants(matching: .any)["poolHub.card.ckpool.BTC"].firstMatch
                XCTAssertTrue(card.waitForExistence(timeout: 5))
                let title = card.staticTexts["poolHub.poolUnavailable.title"]
                let article = card.staticTexts["poolHub.accountUnavailable"]
                let unrecorded = card.staticTexts["poolHub.accountUnrecorded"]
                if outcome == "unavailable" {
                    XCTAssertTrue(title.waitForExistence(timeout: 5))
                    XCTAssertEqual(title.label, "Pool status unavailable")
                    XCTAssertEqual(card.staticTexts["poolHub.poolUnavailable"].label, "The public data source returned HTTP 503.")
                    XCTAssertEqual(article.label, "Account unavailable: The public data source returned HTTP 503.")
                    XCTAssertTrue(app.frame.contains(title.frame) && app.frame.contains(article.frame))
                    XCTAssertFalse(unrecorded.exists)
                    saveScreenshot("248-iphone-connected-pool-unavailable-\(appearance)", app: app)
                } else {
                    XCTAssertTrue(unrecorded.waitForExistence(timeout: 5))
                    XCTAssertEqual(unrecorded.label, "No pool account statistics recorded for this address yet.")
                    XCTAssertFalse(title.exists)
                    XCTAssertFalse(article.exists)
                    XCTAssertTrue(app.frame.contains(unrecorded.frame))
                    saveScreenshot("249-iphone-connected-pool-unrecorded-\(appearance)", app: app)
                }
                XCTAssertFalse(card.buttons["poolHub.shareHistory"].exists)
                XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "1BoatSLR")).firstMatch.exists)
                app.terminate()
            }
        }
    }

    func testCurrentLocalNotificationDeliveryFailures() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }
        for appearance in ["light", "dark"] {
            for outcome in ["blocked", "failed"] {
                app.launchArguments = ["--ui-testing", "--ui-test-reduce-motion", "--ui-test-notification-delivery=\(outcome)"]
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                app.launch()
                openFleetSettings(in: app)
                app.buttons["monitoring.notifications"].tap()
                let send = app.buttons["preferences.sendTestNotification"]
                reveal(send, in: app)
                send.tap()
                let result = app.staticTexts["notifications.testResult"]
                XCTAssertTrue(result.waitForExistence(timeout: 5))
                XCTAssertEqual(result.label, outcome == "blocked"
                    ? "Notification permission is needed to send a test. Use Open Settings above to allow notifications, then try again."
                    : "Couldn’t send the test notification. Try again or check Hash Fleet notification permission in Settings.")
                XCTAssertTrue(app.frame.contains(result.frame) && result.isHittable)
                XCTAssertTrue(app.frame.contains(send.frame) && send.isHittable && send.isEnabled)
                XCTAssertLessThan(result.frame.maxY, send.frame.minY)
                let number = outcome == "blocked" ? 250 : 251
                saveScreenshot("\(number)-iphone-test-notification-\(outcome)-\(appearance)", app: app)
                app.terminate()
            }
        }
    }

    func testCurrentConnectedPoolStatsInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            let route = app.buttons["dashboard.networkDetails"]
            reveal(route, in: app)
            route.tap()
            let hub = app.buttons["insights.poolHub"]
            reveal(hub, in: app)
            hub.tap()

            XCTAssertTrue(app.navigationBars["Connected pool stats"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Sample pool data. No internet requests."].exists)
            let card = app.descendants(matching: .any)["poolHub.card.ckpool.BTC"].firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 5))
            XCTAssertTrue(card.staticTexts["3 connected"].exists)
            let history = card.buttons["poolHub.shareHistory"]
            XCTAssertTrue(history.waitForExistence(timeout: 8))
            XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "1BoatSLR")).firstMatch.exists)
            saveScreenshot("75-iphone-\(appearance)", app: app)

            reveal(history, in: app)
            XCTAssertGreaterThanOrEqual(history.frame.height.rounded(), 44)
            XCTAssertEqual(history.value as? String, "Collapsed")
            history.tap()
            XCTAssertEqual(history.value as? String, "Expanded")
            let details = card.descendants(matching: .any)["poolHub.shareHistoryDetails"].firstMatch
            XCTAssertTrue(details.waitForExistence(timeout: 5))
            let best = card.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Best ever")).firstMatch
            reveal(best, in: app)
            XCTAssertTrue(best.isHittable)
            saveScreenshot("75-iphone-\(appearance)-shares", app: app)
            reveal(history, in: app, towardTop: true)
            history.tap()
            XCTAssertFalse(details.exists)
            app.terminate()
        }
    }

    func verifySnapshotPDFControls(in app: XCUIApplication, page: XCUIElement, fit: XCUIElement) {
        let original = fit.value as? String ?? ""
        XCTAssertFalse(original.isEmpty)
        app.buttons["fleetReport.pdf.zoomIn"].tap()
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != %@", original), object: fit)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed)
        fit.tap()
        let fitted = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", original), object: fit)
        XCTAssertEqual(XCTWaiter.wait(for: [fitted], timeout: 5), .completed)

        let next = app.buttons["fleetReport.pdf.nextPage"]
        XCTAssertTrue(next.isEnabled, page.label)
        next.tap()
        XCTAssertTrue(page.label.hasPrefix("Page 2 of "), page.label)
        app.buttons["fleetReport.pdf.previousPage"].tap()
        XCTAssertTrue(page.label.hasPrefix("Page 1 of "), page.label)
    }
}
