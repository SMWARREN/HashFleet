import XCTest

extension FleetPageCaptureUITests {
    func testCurrentFirstRunDashboardPickerInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-dashboard-fresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let heading = app.staticTexts["dashboard.chooseView"]
            let sheet = app.scrollViews["dashboard.chooseView.sheet"]
            let essentials = app.buttons["dashboard.chooseView.essentials"]
            let full = app.buttons["dashboard.chooseView.full"]
            let walkthrough = app.buttons["dashboard.chooseView.walkthrough"]
            let skip = app.buttons["dashboard.chooseView.skip"]
            let settings = app.staticTexts["dashboard.chooseView.settingsNote"]
            XCTAssertTrue(heading.waitForExistence(timeout: 10))
            XCTAssertTrue(sheet.exists)
            XCTAssertGreaterThan(heading.frame.minY, app.frame.minY + app.frame.height * 0.25)
            for element in [heading, essentials, full, walkthrough, skip, settings] {
                XCTAssertTrue(element.isHittable && sheet.frame.contains(element.frame), element.identifier)
            }
            for action in [essentials, full, walkthrough, skip] {
                XCTAssertGreaterThanOrEqual(action.frame.height, 44, action.identifier)
            }
            XCTAssertLessThanOrEqual(essentials.frame.maxY, full.frame.minY)
            XCTAssertLessThanOrEqual(full.frame.maxY, walkthrough.frame.minY)
            XCTAssertFalse(app.buttons["dashboard.addMiner"].isHittable)
            saveScreenshot("143-iphone-dashboard-picker-\(appearance)", app: app)

            (appearance == "light" ? essentials : full).tap()
            XCTAssertTrue(heading.waitForNonExistence(timeout: 5))
            app.terminate()
        }
    }

    func testCurrentScheduledSummaryDisconnectInBothAppearances() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-dashboard-essentials",
                                   "--ui-test-reduce-motion", "--ui-test-push-disconnect"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openFleetSettings(in: app)

            let notifications = app.buttons["monitoring.notifications"]
            revealFleetControl(notifications, in: app)
            notifications.tap()
            let disconnect = app.buttons["notifications.remote.disconnect"]
            revealFleetControl(disconnect, in: app)
            XCTAssertTrue(disconnect.isEnabled)
            disconnect.tap()

            let title = app.staticTexts["notifications.remote.disconnectReview.title"]
            let server = app.staticTexts["notifications.remote.disconnectReview.server"]
            let local = app.staticTexts["notifications.remote.disconnectReview.local"]
            let keep = app.buttons["notifications.remote.disconnectReview.cancel"]
            let confirm = app.buttons["notifications.remote.disconnectReview.confirm"]
            XCTAssertTrue(title.waitForExistence(timeout: 6))
            XCTAssertEqual(title.label, "Disconnect this device?")
            XCTAssertGreaterThan(title.frame.minY, app.frame.minY + app.frame.height * 0.30)
            XCTAssertTrue(server.label.contains("push token"))
            XCTAssertTrue(local.label.contains("local alerts"))
            for element in [title, server, local, keep, confirm] {
                XCTAssertTrue(element.isHittable, element.identifier)
                XCTAssertTrue(app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertLessThanOrEqual(local.frame.maxY, confirm.frame.minY)
            saveScreenshot("138-iphone-scheduled-summary-disconnect-\(appearance)", app: app)

            keep.tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5))
            revealFleetControl(disconnect, in: app)
            XCTAssertTrue(disconnect.isEnabled)

            if appearance == "dark" {
                disconnect.tap()
                XCTAssertTrue(confirm.waitForExistence(timeout: 5))
                confirm.tap()
                XCTAssertTrue(title.waitForNonExistence(timeout: 5))
                let status = app.staticTexts["notifications.remote.status"]
                let disconnected = XCTNSPredicateExpectation(
                    predicate: NSPredicate(format: "label BEGINSWITH %@", "Disconnected."), object: status)
                XCTAssertEqual(XCTWaiter.wait(for: [disconnected], timeout: 5), .completed)
                XCTAssertFalse(disconnect.exists)
            }
            app.terminate()
        }
    }

    func testCurrentMonitoringErrorInBothAppearances() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        let scenarios = [
            ("widgets", "Widgets", "--ui-test-monitoring-error", "Could not save the shared widget snapshot"),
            ("liveActivity", "Live Activity", "--ui-test-monitoring-error=liveActivity", "Refresh your fleet in the app")
        ]
        for (destination, pageTitle, fixtureArgument, expectedMessage) in scenarios {
            for appearance in ["light", "dark"] {
                app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-dashboard-essentials",
                                       "--ui-test-reduce-motion", fixtureArgument]
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                app.launch()
                openFleetSettings(in: app)
                let route = app.buttons["monitoring.\(destination)"]
                revealFleetControl(route, in: app)
                route.tap()

                let title = app.staticTexts["monitoring.error.title"]
                let message = app.staticTexts["monitoring.error.message"]
                let done = app.buttons["monitoring.error.done"]
                XCTAssertTrue(title.waitForExistence(timeout: 6))
                XCTAssertEqual(title.label, "Monitoring issue")
                XCTAssertTrue(message.label.contains(expectedMessage))
                XCTAssertTrue(done.isHittable)
                XCTAssertGreaterThan(title.frame.minY, app.frame.minY + app.frame.height * 0.30)
                XCTAssertGreaterThan(message.frame.height, 0)
                XCTAssertLessThanOrEqual(message.frame.maxY, done.frame.minY)
                XCTAssertLessThanOrEqual(done.frame.maxY, app.frame.maxY)
                saveScreenshot("137-iphone-monitoring-error-\(destination)-\(appearance)", app: app)

                done.tap()
                XCTAssertTrue(title.waitForNonExistence(timeout: 5))
                XCTAssertTrue(app.navigationBars[pageTitle].exists)
                app.terminate()
            }
        }
    }

    func testCurrentTipJarResultsInBothAppearances() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        let scenarios = [
            ("light", "success", "Thank you for the tip", "Your tip was received"),
            ("dark", "success", "Thank you for the tip", "Your tip was received"),
            ("light", "pending", "Tip awaiting approval", "Ask to Buy"),
            ("dark", "pending", "Tip awaiting approval", "Ask to Buy"),
            ("light", "failed", "Tip purchase incomplete", "Try again later"),
            ("dark", "failed", "Tip purchase incomplete", "Try again later")
        ]
        for (appearance, outcome, expectedTitle, expectedMessage) in scenarios {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo",
                                   "--ui-test-reduce-motion", "--ui-test-tip-result=\(outcome)"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            dashboardSettingsMenu(in: app).tap()
            let support = app.buttons["dashboard.openSupport"]
            XCTAssertTrue(support.waitForExistence(timeout: 5))
            support.tap()

            let title = app.staticTexts["support.tipJar.result.title"]
            let message = app.staticTexts["support.tipJar.result.message"]
            let done = app.buttons["support.tipJar.result.done"]
            XCTAssertTrue(title.waitForExistence(timeout: 8))
            XCTAssertEqual(title.label, expectedTitle)
            XCTAssertTrue(message.label.contains(expectedMessage))
            XCTAssertTrue(done.isHittable)
            XCTAssertGreaterThan(title.frame.minY, app.frame.minY + app.frame.height * 0.30)
            XCTAssertGreaterThan(message.frame.height, 0)
            XCTAssertLessThanOrEqual(message.frame.maxY, done.frame.minY)
            XCTAssertLessThanOrEqual(done.frame.maxY, app.frame.maxY)
            XCTAssertFalse(
                app.scrollViews.containing(.staticText, identifier: "support.tipJar.result.title").firstMatch.exists
            )
            saveScreenshot("135-iphone-tip-jar-\(outcome)-\(appearance)", app: app)

            done.tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.navigationBars["Support Hash Fleet"].exists)
            app.terminate()
        }
    }

    func testCurrentBackupExportFailureInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-unreadable-storage", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let storageNotice = app.buttons["localStorage.done"]
            XCTAssertTrue(storageNotice.waitForExistence(timeout: 8))
            storageNotice.tap()
            openFleetSettings(in: app)
            let backup = app.buttons["monitoring.backup"]
            revealFleetControl(backup, in: app)
            backup.tap()

            let export = app.buttons["fleetBackup.export"]
            XCTAssertTrue(export.waitForExistence(timeout: 5))
            export.tap()
            let title = app.staticTexts["fleetBackup.failure.title"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            let operation = app.staticTexts["Export failed"]
            let message = app.staticTexts["fleetBackup.failure.message"]
            let recovery = app.staticTexts["fleetBackup.failure.recovery"]
            let done = app.buttons["fleetBackup.failure.done"]
            XCTAssertEqual(title.label, "Backup unavailable")
            XCTAssertEqual(message.label, "Saved fleet storage needs attention before a restore can be applied.")
            XCTAssertEqual(recovery.label, "Check local fleet storage, then try again.")
            XCTAssertEqual(done.label, "Done")
            for detail in [title, operation, message, recovery] {
                XCTAssertTrue(detail.isHittable && app.frame.contains(detail.frame), detail.identifier)
                XCTAssertLessThan(detail.frame.maxY, done.frame.minY)
            }
            XCTAssertTrue(done.isHittable && app.frame.contains(done.frame))
            XCTAssertFalse(app.scrollViews.containing(.staticText, identifier: "fleetBackup.failure.title").firstMatch.exists)
            XCTAssertFalse(app.staticTexts["fleetBackup.failure.filename"].exists)
            saveScreenshot("234-iphone-backup-export-failure-\(appearance)", app: app)

            done.tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.navigationBars["Backup & restore"].exists)
            XCTAssertTrue(export.isHittable)
            app.terminate()
        }
    }

    func testCurrentLocalStorageNoticeInBothAppearances() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-unreadable-storage", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let title = app.staticTexts["localStorage.title"]
            let message = app.staticTexts["localStorage.message"]
            let done = app.buttons["localStorage.done"]
            XCTAssertTrue(title.waitForExistence(timeout: 6))
            XCTAssertEqual(title.label, "Local storage")
            XCTAssertTrue(message.label.contains("Your saved fleet could not be read"))
            XCTAssertTrue(message.label.contains("The original data has not been overwritten"))
            XCTAssertTrue(done.isHittable)
            XCTAssertGreaterThan(title.frame.minY, app.frame.minY + app.frame.height * 0.30)
            XCTAssertGreaterThan(message.frame.height, 0)
            XCTAssertLessThanOrEqual(message.frame.maxY, done.frame.minY)
            XCTAssertLessThanOrEqual(done.frame.maxY, app.frame.maxY)
            saveScreenshot("134-iphone-local-storage-\(appearance)", app: app)

            done.tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.buttons["dashboard.addMiner"].isHittable)
            app.terminate()
        }

        app.launchArguments = ["--ui-testing", "--ui-test-preserve-storage", "--ui-test-reduce-motion"]
        app.launch()
        XCTAssertTrue(app.staticTexts["localStorage.title"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["localStorage.message"].label.contains("Your saved fleet could not be read"))
    }

    func testCurrentClearTelemetryConfirmationInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openFleetSettings(in: app)
            let fleet = app.buttons["monitoring.fleet"]
            revealFleetControl(fleet, in: app)
            fleet.tap()
            XCTAssertTrue(app.navigationBars["Preferences"].waitForExistence(timeout: 5))

            let opener = app.buttons["preferences.clearTelemetry"]
            revealFleetControl(opener, in: app)
            XCTAssertTrue(opener.isEnabled && opener.isHittable)
            opener.tap()
            let keep = app.buttons["telemetryClear.keep"]
            let clear = app.buttons["telemetryClear.confirm"]
            XCTAssertTrue(keep.waitForExistence(timeout: 5))
            XCTAssertTrue(keep.isHittable && clear.isHittable && clear.isEnabled)
            for id in ["title", "impact", "freshHistory"] {
                let text = app.staticTexts["telemetryClear.\(id)"]
                XCTAssertTrue(text.exists)
                XCTAssertTrue(app.frame.contains(text.frame))
                XCTAssertLessThan(text.frame.maxY, keep.frame.minY)
            }
            saveScreenshot("122-iphone-clear-telemetry-\(appearance)", app: app)
            keep.tap()
            XCTAssertTrue(keep.waitForNonExistence(timeout: 5))
            XCTAssertTrue(opener.isEnabled && opener.isHittable)
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentAppSettingsInBothAppearances() {
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-dashboard-essentials", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openFleetSettings(in: app)

            let hero = app.descendants(matching: .any)["monitoring.hero"].firstMatch
            XCTAssertTrue(hero.waitForExistence(timeout: 5))
            XCTAssertTrue(hero.label.contains("App settings"))
            let essentials = app.buttons["settings.dashboardView.essentials"]
            let full = app.buttons["settings.dashboardView.full"]
            XCTAssertTrue(essentials.isSelected)
            XCTAssertTrue(full.isHittable)
            XCTAssertGreaterThanOrEqual(essentials.frame.height, 44)
            XCTAssertGreaterThanOrEqual(full.frame.height, 44)
            let notifications = app.buttons["monitoring.notifications"]
            XCTAssertEqual(notifications.value as? String, "Collapsed")
            saveScreenshot("62-iphone-\(appearance)", app: app)

            if appearance == "dark" {
                full.tap()
                XCTAssertTrue(full.isSelected)
                essentials.tap()
                XCTAssertTrue(essentials.isSelected)

                reveal(notifications, in: app)
                notifications.tap()
                XCTAssertEqual(notifications.value as? String, "Expanded")
                let preview = app.buttons["notifications.previewSessionBest"]
                reveal(preview, in: app)
                XCTAssertTrue(preview.isHittable)
                reveal(notifications, in: app, towardTop: true)
                notifications.tap()
                XCTAssertEqual(notifications.value as? String, "Collapsed")

                let fleet = app.buttons["monitoring.fleet"]
                revealFleetControl(fleet, in: app)
                fleet.tap()
                let preferences = app.navigationBars["Preferences"]
                XCTAssertTrue(preferences.waitForExistence(timeout: 5))
                preferences.buttons.firstMatch.tap()
                XCTAssertTrue(app.navigationBars["App settings"].waitForExistence(timeout: 5))
            }
            app.terminate()
        }
    }

    func testCurrentFleetPreferencesInBothAppearances() {
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-dashboard-essentials", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openFleetSettings(in: app)
            app.buttons["monitoring.fleet"].tap()

            XCTAssertTrue(app.navigationBars["Preferences"].waitForExistence(timeout: 5))
            let hero = app.descendants(matching: .any)["preferences.hero"].firstMatch
            XCTAssertTrue(hero.waitForExistence(timeout: 5))
            XCTAssertTrue(hero.label.contains("Fleet preferences"))
            let colorMode = app.buttons["preferences.appearance"]
            XCTAssertTrue(colorMode.isHittable)
            let title = appearance.capitalized
            XCTAssertTrue(colorMode.label.contains(title) || colorMode.value as? String == title)
            XCTAssertTrue(app.switches["preferences.compactCards"].exists)
            XCTAssertTrue(app.buttons["preferences.sortOption"].exists)
            saveScreenshot("63-iphone-\(appearance)", app: app)

            if appearance == "dark" { verifyFleetPreferencesControls(in: app) }
            app.terminate()
        }
    }

    func verifyFleetPreferencesControls(in app: XCUIApplication) {
        let sort = app.buttons["preferences.sortOption"]
        revealFleetControl(sort, in: app)
        sort.tap()
        let hashrate = app.buttons["Hashrate"]
        XCTAssertTrue(hashrate.waitForExistence(timeout: 5))
        hashrate.tap()
        XCTAssertTrue(sort.label.contains("Hashrate") || sort.value as? String == "Hashrate")

        let storage = app.switches["preferences.telemetryStorageEnabled"]
        revealFleetControl(storage, in: app)
        XCTAssertEqual(storage.value as? String, "1")
        let retention = app.buttons["preferences.telemetryRetention"]
        XCTAssertTrue(retention.exists)
        storage.switches.firstMatch.tap()
        XCTAssertEqual(storage.value as? String, "0")
        XCTAssertTrue(retention.waitForNonExistence(timeout: 5))
        storage.switches.firstMatch.tap()
        XCTAssertTrue(retention.waitForExistence(timeout: 5))
    }

    func testCurrentWidgetSettingsInBothAppearances() {
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-dashboard-essentials", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openFleetSettings(in: app)
            let route = app.buttons["monitoring.widgets"]
            revealFleetControl(route, in: app)
            route.tap()

            XCTAssertTrue(app.navigationBars["Widgets"].waitForExistence(timeout: 5))
            let hero = app.descendants(matching: .any)["widgetSettings.hero"].firstMatch
            XCTAssertTrue(hero.waitForExistence(timeout: 5))
            let preview = app.descendants(matching: .any)["monitoring.glancePreview"].firstMatch
            XCTAssertTrue(preview.isHittable)
            XCTAssertTrue(preview.label.contains("Demo sample data. No hardware connected."))
            let sharing = app.switches["monitoring.widgetSharing"]
            XCTAssertTrue(sharing.isHittable)
            XCTAssertEqual(sharing.value as? String, "0")
            saveScreenshot("64-iphone-\(appearance)", app: app)

            if appearance == "dark" { verifyWidgetSettingsInDemo(in: app) }
            app.terminate()
        }
    }

    func verifyWidgetSettingsInDemo(in app: XCUIApplication) {
        let refresh = app.switches["monitoring.widgetRefresh"]
        reveal(refresh, in: app)
        XCTAssertTrue(refresh.exists)
        XCTAssertFalse(refresh.isEnabled)
        let automatic = app.switches["monitoring.automaticWidgetRefresh"]
        reveal(automatic, in: app)
        XCTAssertTrue(automatic.exists)
        XCTAssertFalse(automatic.isEnabled)

        let home = app.buttons["widgetSettings.addHome"]
        revealFleetControl(home, in: app)
        home.tap()
        let instructions = app.staticTexts["Touch and hold the Home Screen. Choose Edit → Add Widget, then search for Hash Fleet."]
        XCTAssertTrue(instructions.waitForExistence(timeout: 5))
    }

    func testCurrentLiveActivitySettingsInBothAppearances() {
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            app.launchArguments = [
                "--ui-testing", "--demo", "--ui-test-dashboard-essentials", "--ui-test-reduce-motion", "--ui-test-offline-demo"
            ]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openFleetSettings(in: app)
            let route = app.buttons["monitoring.liveActivity"]
            revealFleetControl(route, in: app)
            route.tap()

            XCTAssertTrue(app.navigationBars["Live Activity"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["liveActivitySettings.title"].exists)
            XCTAssertTrue(app.buttons["monitoring.startActivity"].isHittable)
            let status = app.staticTexts["liveActivitySettings.status"]
            XCTAssertEqual(status.label, "Not running")
            let preview = app.descendants(matching: .any)["monitoring.glancePreview"].firstMatch
            XCTAssertTrue(preview.isHittable)
            XCTAssertTrue(preview.label.contains("Demo sample data. No hardware connected."))
            saveScreenshot("65-iphone-\(appearance)", app: app)
            app.terminate()
        }
    }

    func testCurrentFramePacingInBothAppearances() {
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            app.launchArguments = [
                "--ui-testing", "--demo", "--ui-test-dashboard-essentials", "--ui-test-reduce-motion",
                "--ui-test-offline-demo", "--frame-pacing"
            ]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openFleetSettings(in: app)
            let route = app.buttons["monitoring.performance"]
            revealFleetControl(route, in: app)
            route.tap()

            XCTAssertTrue(app.navigationBars["Frame Pacing"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["performance.title"].exists)
            XCTAssertEqual(app.switches["performance.enabled"].value as? String, "1")
            XCTAssertEqual(app.staticTexts["performance.recordingStatus"].label, "Recording")
            let measurement = app.staticTexts["performance.currentMeasurement"]
            let hasLiveSamples = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label MATCHES %@", "Current screen: Frame Pacing · Samples [1-9][0-9]+"),
                object: measurement
            )
            XCTAssertEqual(XCTWaiter.wait(for: [hasLiveSamples], timeout: 8), .completed)
            saveScreenshot("67-iphone-\(appearance)", app: app)
            app.terminate()
        }
    }
}
