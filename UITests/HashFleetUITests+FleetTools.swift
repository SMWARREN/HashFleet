import XCTest

extension HashFleetUITests {
    func testFleetToolsNativeSharingAndImportCancellation() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo"]
        app.launch()
        defer { app.terminate() }
        openFleetSettings(in: app)
        let reports = app.buttons["monitoring.reports"]
        reveal(reports, in: app)
        reports.tap()
        for identifier in ["fleetReport.sharePDF", "fleetReport.shareCSV"] {
            let share = app.buttons[identifier]
            reveal(share, in: app)
            share.tap()
            let close = app.buttons["Close"].firstMatch
            XCTAssertTrue(close.waitForExistence(timeout: 10), app.debugDescription)
            recordScreenshot(identifier + " native activity sheet", app: app)
            close.tap()
            XCTAssertTrue(app.navigationBars["Fleet Reports"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.staticTexts["fleetReport.exportError"].exists)
        }
        app.navigationBars["Fleet Reports"].buttons.element(boundBy: 0).tap()
        let backup = app.buttons["monitoring.backup"]
        reveal(backup, in: app)
        backup.tap()
        app.buttons["fleetBackup.import"].tap()
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 10), app.debugDescription)
        recordScreenshot("Fleet backup native document picker", app: app)
        cancel.tap()
        XCTAssertTrue(app.navigationBars["Backup & restore"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["fleetBackup.confirm"].exists)
        XCTAssertFalse(app.buttons["fleetBackup.export"].isEnabled)
    }

    func testFleetToolsPrivateAddressRequiresRevealAndRehidesAfterBackground() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo"]
        app.launch()
        assertNoLegacyModeSelector(in: app)
        defer { app.terminate() }
        let miner = minerButton(named: "Workshop Gamma", in: app)
        reveal(miner, in: app)
        miner.tap()
        let identity = app.buttons["detail.identityDisclosure"]
        reveal(identity, in: app)
        identity.tap()
        let show = app.buttons["detail.privateAddress.reveal"]
        reveal(show, in: app)
        XCTAssertFalse(app.staticTexts["detail.privateAddress.value"].exists)
        XCTAssertFalse(app.buttons["detail.privateAddress.copy"].exists)
        show.tap()
        XCTAssertTrue(app.staticTexts["detail.privateAddress.value"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["detail.privateAddress.copy"].exists)
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["detail.privateAddress.value"].exists)
        XCTAssertFalse(app.buttons["detail.privateAddress.copy"].exists)
    }

    func testFleetToolsReportPreviewAndBackupDemoSafety() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo"]
        app.launch()
        defer { app.terminate() }
        openFleetSettings(in: app)
        let reports = app.buttons["monitoring.reports"]
        reveal(reports, in: app)
        reports.tap()
        XCTAssertTrue(app.navigationBars["Fleet Reports"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["fleetReport.demo"].exists)
        let preview = app.buttons["fleetReport.previewPDF"]
        reveal(preview, in: app)
        preview.tap()
        XCTAssertTrue(app.navigationBars["Snapshot PDF"].waitForExistence(timeout: 5))
        recordScreenshot("Fleet snapshot PDF", app: app)
        app.navigationBars["Snapshot PDF"].buttons["Done"].tap()
        app.navigationBars["Fleet Reports"].buttons.element(boundBy: 0).tap()
        let backup = app.buttons["monitoring.backup"]
        reveal(backup, in: app)
        backup.tap()
        XCTAssertTrue(app.navigationBars["Backup & restore"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["fleetBackup.export"].isEnabled)
        XCTAssertTrue(app.buttons["fleetBackup.import"].isEnabled)
        XCTAssertFalse(app.buttons["fleetBackup.confirm"].exists)
        recordScreenshot("Fleet backup privacy and demo guard", app: app)
    }

    func testFleetToolsThermalPageNeverConfiguresDemoMiners() throws {
        assertDemoDoesNotConfigureAlertMiners(title: "Temperature", prefix: "temperatureAlerts")
    }

    func testFleetToolsPowerPageNeverConfiguresDemoMiners() throws {
        assertDemoDoesNotConfigureAlertMiners(title: "Power", prefix: "powerAlerts")
    }

    private func assertDemoDoesNotConfigureAlertMiners(title: String, prefix: String) {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo"]
        app.launch()
        defer { app.terminate() }
        openFleetSettings(in: app)
        let entry = app.buttons["monitoring.\(prefix)"]
        reveal(entry, in: app)
        entry.tap()
        XCTAssertTrue(app.navigationBars["\(title) alerts"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["No miners yet"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "\(prefix).miner.")).count, 0)
        recordScreenshot("\(title) alerts real-fleet guard", app: app)
    }

    func testCurrentTemperatureAlertsInBothAppearances() throws {
        try captureCurrentAlertPages(title: "Temperature", prefix: "temperatureAlerts", draft: "72", screenshotNumber: 84)
    }

    func testCurrentPowerAlertsInBothAppearances() throws {
        try captureCurrentAlertPages(title: "Power", prefix: "powerAlerts", draft: "125", screenshotNumber: 85)
    }

    private func captureCurrentAlertPages(title: String, prefix: String, draft: String, screenshotNumber: Int) throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        defer { server.stop() }

        for appearance in ["dark", "light"] {
            let app = XCUIApplication()
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            defer { app.terminate() }
            openFleetSettings(in: app)
            let entry = app.buttons["monitoring.\(prefix)"]
            reveal(entry, in: app)
            entry.tap()

            let fleet = app.navigationBars["\(title) alerts"]
            XCTAssertTrue(fleet.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["\(prefix).fleetHero"].exists)
            let miner = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "\(prefix).miner.")).firstMatch
            XCTAssertTrue(miner.waitForExistence(timeout: 5))
            XCTAssertTrue(miner.label.contains("Off"))
            recordScreenshot("\(screenshotNumber)-iphone-\(appearance)", app: app)

            miner.tap()
            let editor = app.navigationBars["\(title) alert"]
            XCTAssertTrue(editor.waitForExistence(timeout: 5))
            let threshold = app.textFields["\(prefix).threshold"]
            XCTAssertTrue(threshold.isHittable)
            XCTAssertEqual(app.switches["\(prefix).enabled"].value as? String, "0")
            XCTAssertFalse(app.buttons["\(prefix).save"].isEnabled)
            recordScreenshot("\(screenshotNumber)-iphone-\(appearance)-editor", app: app)

            if appearance == "dark" {
                threshold.tap()
                assertFleetEditingFieldAboveKeyboard(threshold, in: app, navigation: editor)
                let original = try XCTUnwrap(threshold.value as? String)
                threshold.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
                threshold.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: original.count) + draft)
                editor.buttons["\(prefix).keyboardDone"].tap()
                let save = app.buttons["\(prefix).save"]
                XCTAssertTrue(save.isEnabled)
                save.tap()
                XCTAssertTrue(app.descendants(matching: .any)["\(prefix).saved"].firstMatch.waitForExistence(timeout: 5))
                editor.buttons["BackButton"].tap()
                XCTAssertTrue(fleet.waitForExistence(timeout: 5))
                XCTAssertTrue(miner.label.contains(draft))
                XCTAssertTrue(miner.label.contains("Off"))
            }
        }
        XCTAssertTrue(server.writes.isEmpty)
    }

    func testAlertKeyboardsKeepBothThresholdDraftsWithoutSaving() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)"]
        app.launch()
        defer { app.terminate(); server.stop() }
        openFleetSettings(in: app)
        for (prefix, title) in [("temperatureAlerts", "Temperature"), ("powerAlerts", "Power")] {
            let settingsRow = app.buttons["monitoring.\(prefix)"]
            reveal(settingsRow, in: app)
            settingsRow.tap()
            let miners = app.navigationBars["\(title) alerts"]
            XCTAssertTrue(miners.waitForExistence(timeout: 5))
            let firstMiner = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "\(prefix).miner.")).firstMatch
            XCTAssertTrue(firstMiner.waitForExistence(timeout: 5))
            firstMiner.tap()
            let navigation = app.navigationBars["\(title) alert"]
            XCTAssertTrue(navigation.waitForExistence(timeout: 5))
            let threshold = app.textFields["\(prefix).threshold"]
            reveal(threshold, in: app)
            threshold.tap()
            assertFleetEditingFieldAboveKeyboard(threshold, in: app, navigation: navigation)
            let original = try XCTUnwrap(threshold.value as? String)
            threshold.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
            threshold.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: original.count) + "73")
            let done = navigation.buttons["\(prefix).keyboardDone"]
            XCTAssertTrue(done.isHittable)
            done.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
            XCTAssertEqual(threshold.value as? String, "73")
            let unsaved = app.staticTexts["Changes are not applied until you save."]
            reveal(unsaved, in: app)
            XCTAssertTrue(unsaved.exists)
            navigation.buttons["BackButton"].tap()
            XCTAssertTrue(miners.waitForExistence(timeout: 5))
            miners.buttons["BackButton"].tap()
        }
        XCTAssertTrue(server.writes.isEmpty)
    }

    func testFleetToolsEnergyPageUsesExplicitEstimateCopy() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo"]
        app.launch()
        defer { app.terminate() }
        openFleetSettings(in: app)
        let energy = app.buttons["monitoring.energy"]
        reveal(energy, in: app)
        energy.tap()
        let rate = app.textFields["energy.rateField"]
        XCTAssertTrue(rate.waitForExistence(timeout: 5))
        rate.tap()
        if let previous = rate.value as? String, previous != "Price per kWh" {
            rate.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count))
        }
        rate.typeText("0.15")
        app.buttons["energy.save"].tap()
        XCTAssertTrue(app.staticTexts["energy.feedback"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["energy.feedback"].label.contains("Rate saved"))
        let dailyCost = app.descendants(matching: .any)["energy.dailyCostValue"]
        reveal(dailyCost, in: app)
        XCTAssertTrue(dailyCost.exists, app.debugDescription)
        XCTAssertTrue(dailyCost.label.contains("$"), dailyCost.debugDescription)
        let disclaimer = app.descendants(matching: .any)["energy.disclaimerLabel"]
        reveal(disclaimer, in: app)
        XCTAssertTrue(disclaimer.exists)
        recordScreenshot("Electricity estimate assumptions", app: app)
    }
}
