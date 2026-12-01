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

    private func verifyFleetPreferencesControls(in app: XCUIApplication) {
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

    private func verifyWidgetSettingsInDemo(in app: XCUIApplication) {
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

    func testCurrentAboutInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--ui-test-dashboard-essentials", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openFleetAbout(in: app)

            let bar = app.navigationBars["About Hash Fleet"]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            let hero = app.descendants(matching: .any)["about.hero"].firstMatch
            XCTAssertTrue(hero.isHittable)
            XCTAssertTrue(hero.label.contains("Version"))
            let support = app.descendants(matching: .any)["about.support.link"].firstMatch
            XCTAssertTrue(support.exists)
            saveScreenshot("68-iphone-\(appearance)", app: app)

            if appearance == "dark" { verifyAboutActions(in: app, support: support) }

            let providers = app.descendants(matching: .any)["about.dataProviders"].firstMatch
            reveal(providers, in: app)
            providers.tap()
            let providerLink = app.descendants(matching: .any).matching(
                NSPredicate(format: "label == %@", "mempool.space")
            ).firstMatch
            XCTAssertTrue(providerLink.waitForExistence(timeout: 5))
            let license = app.staticTexts["about.license"]
            reveal(license, in: app)
            XCTAssertTrue(license.isHittable)
            app.swipeUp()
            saveScreenshot("68-iphone-\(appearance)-more", app: app)

            bar.buttons["about.done"].tap()
            XCTAssertTrue(app.navigationBars["Hash Fleet"].waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    private func verifyAboutActions(in app: XCUIApplication, support: XCUIElement) {
        let demo = app.descendants(matching: .any)["about.demo"].firstMatch
        demo.tap()
        let leavingDemo = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "Leave demo"),
            object: demo
        )
        XCTAssertEqual(XCTWaiter.wait(for: [leavingDemo], timeout: 5), .completed)
        demo.tap()
        let exploringDemo = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "Explore a sample fleet"),
            object: demo
        )
        XCTAssertEqual(XCTWaiter.wait(for: [exploringDemo], timeout: 5), .completed)

        reveal(support, in: app)
        support.tap()
        let supportBar = app.navigationBars["Support Hash Fleet"]
        XCTAssertTrue(supportBar.waitForExistence(timeout: 5))
        supportBar.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["About Hash Fleet"].waitForExistence(timeout: 5))
    }

    func testCurrentSupportInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            app.launchArguments = [
                "--ui-testing", "--demo", "--ui-test-dashboard-essentials", "--ui-test-reduce-motion", "--ui-test-offline-demo"
            ]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            dashboardSettingsMenu(in: app).tap()
            let support = app.buttons["dashboard.openSupport"]
            XCTAssertTrue(support.waitForExistence(timeout: 5))
            support.tap()

            XCTAssertTrue(app.navigationBars["Support Hash Fleet"].waitForExistence(timeout: 5))
            let introduction = app.descendants(matching: .any)["support.introduction"].firstMatch
            XCTAssertTrue(introduction.isHittable)
            XCTAssertTrue(introduction.label.contains("Optional tips"))
            let options = app.descendants(matching: .any).matching(
                NSPredicate(format: "identifier BEGINSWITH %@ OR identifier == %@",
                            "about.tipjar.buy.", "support.tipJar.unavailable")
            ).firstMatch
            XCTAssertTrue(options.waitForExistence(timeout: 30))
            saveScreenshot("69-iphone-\(appearance)", app: app)

            let source = app.descendants(matching: .any)["support.source"].firstMatch
            reveal(source, in: app)
            XCTAssertTrue(source.isHittable)
            let done = app.buttons["support.done"]
            XCTAssertTrue(done.isHittable)
            done.tap()
            XCTAssertTrue(app.navigationBars["Hash Fleet"].waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    func testCurrentBackupInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--ui-test-dashboard-essentials", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openFleetSettings(in: app)
            let backup = app.buttons["monitoring.backup"]
            revealFleetControl(backup, in: app)
            backup.tap()

            let bar = app.navigationBars["Backup & restore"]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            let export = app.buttons["fleetBackup.export"]
            let restore = app.buttons["fleetBackup.import"]
            XCTAssertTrue(export.isHittable && export.isEnabled)
            XCTAssertTrue(restore.isHittable && restore.isEnabled)
            XCTAssertGreaterThanOrEqual(export.frame.height, 44)
            XCTAssertGreaterThanOrEqual(restore.frame.height, 44)
            let privacy = app.descendants(matching: .any)["fleetBackup.privacy"].firstMatch
            XCTAssertTrue(privacy.exists)
            XCTAssertTrue(privacy.label.contains("credentials"))
            saveScreenshot("70-iphone-\(appearance)", app: app)

            if appearance == "dark" {
                restore.tap()
                let cancel = app.buttons["Cancel"].firstMatch
                XCTAssertTrue(cancel.waitForExistence(timeout: 10))
                cancel.tap()
                XCTAssertTrue(bar.waitForExistence(timeout: 5))
                XCTAssertFalse(app.buttons["fleetBackup.confirm"].exists)
            }
            bar.buttons["BackButton"].tap()
            XCTAssertTrue(app.navigationBars["App settings"].waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    func testCurrentEmptyReportsInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        let server = try LoopbackMinerServer()
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let address = try server.start()
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-dashboard-essentials", "--ui-test-reduce-motion",
                                   "--ui-test-discovery=empty"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openFleetSettings(in: app)
            let route = app.buttons["monitoring.reports"]
            reveal(route, in: app)
            route.tap()

            let empty = app.descendants(matching: .any)["fleetReport.empty"].firstMatch
            let add = app.buttons["fleetReport.addMiner"]
            let captured = app.staticTexts["fleetReport.capturedAt"]
            let preview = app.buttons["fleetReport.previewPDF"]
            XCTAssertTrue(empty.waitForExistence(timeout: 5))
            XCTAssertTrue(empty.label.contains("You can still export this empty report."))
            XCTAssertTrue(add.isHittable && preview.isHittable)
            XCTAssertGreaterThanOrEqual(add.frame.height.rounded(), 44)
            XCTAssertTrue(app.buttons["fleetReport.saveCSV"].isEnabled)
            saveScreenshot("150-iphone-empty-reports-\(appearance)", app: app)

            preview.tap()
            let pdf = app.navigationBars["Snapshot PDF"]
            XCTAssertTrue(pdf.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["fleetReport.pdfPage"].waitForExistence(timeout: 5))
            pdf.buttons["Done"].tap()
            XCTAssertTrue(pdf.waitForNonExistence(timeout: 5))
            let initialCapture = captured.label

            add.tap()
            let addPage = app.navigationBars["Add a miner"]
            XCTAssertTrue(addPage.waitForExistence(timeout: 5))
            if appearance == "light" {
                app.buttons["addMiner.dismiss"].tap()
                XCTAssertTrue(addPage.waitForNonExistence(timeout: 5))
                XCTAssertEqual(captured.label, initialCapture)
                XCTAssertTrue(add.isHittable)
            } else {
                let field = app.textFields["addMiner.address"]
                reveal(field, in: app)
                field.tap()
                field.typeText(address + "\n")
                XCTAssertTrue(addPage.waitForNonExistence(timeout: 8))
                XCTAssertTrue(empty.label.contains("Capture a new snapshot to include your miners."))
                XCTAssertEqual(captured.label, initialCapture)
                app.buttons["fleetReport.capture"].tap()
                XCTAssertTrue(empty.waitForNonExistence(timeout: 5))
                let firstMiner = app.descendants(matching: .any)["fleetReport.miner.1"].firstMatch
                reveal(firstMiner, in: app)
                XCTAssertTrue(firstMiner.isHittable)
            }
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentReportsInBothAppearances() {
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
            let route = app.buttons["monitoring.reports"]
            reveal(route, in: app)
            route.tap()

            let bar = app.navigationBars["Fleet Reports"]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            let captured = app.staticTexts["fleetReport.capturedAt"]
            XCTAssertTrue(captured.isHittable)
            XCTAssertEqual(app.staticTexts["fleetReport.demo"].label, "Demo / simulated readings")
            let capture = app.buttons["fleetReport.capture"]
            XCTAssertTrue(capture.isHittable)
            XCTAssertGreaterThanOrEqual(capture.frame.height, 44)
            saveScreenshot("71-iphone-\(appearance)", app: app)

            let preview = app.buttons["fleetReport.previewPDF"]
            reveal(preview, in: app)
            XCTAssertTrue(preview.isHittable)
            let firstMiner = app.descendants(matching: .any)["fleetReport.miner.1"].firstMatch
            reveal(firstMiner, in: app)
            XCTAssertTrue(firstMiner.isHittable)
            XCTAssertTrue(app.staticTexts["Miner 1"].exists)
            XCTAssertFalse(app.staticTexts["Workshop Gamma"].exists)
            saveScreenshot("71-iphone-\(appearance)-readings", app: app)
            app.terminate()
        }
    }

    func testCurrentUnreadableAlertRecordsInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }
        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=1",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion",
                                   "--ui-test-unreadable-alert-records"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openFleetSettings(in: app)

            for (number, name, draft) in [(246, "Temperature", "72"), (247, "Power", "125")] {
                let slug = name.lowercased()
                let prefix = "\(slug)Alerts"
                let entry = app.buttons["monitoring.\(prefix)"]
                revealFleetControl(entry, in: app)
                entry.tap()
                let fleet = app.navigationBars["\(name) alerts"]
                let warning = app.staticTexts["\(prefix).storageError"]
                let miner = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "\(prefix).miner.")).firstMatch
                XCTAssertTrue(fleet.waitForExistence(timeout: 5))
                XCTAssertTrue(warning.waitForExistence(timeout: 5))
                XCTAssertEqual(warning.label, "Some \(slug) alert settings could not be read. Those alerts are off. Save a miner’s settings to replace its unreadable record.")
                XCTAssertTrue(miner.label.contains("Off"))
                XCTAssertTrue(app.frame.contains(warning.frame) && app.frame.contains(miner.frame))
                XCTAssertLessThan(warning.frame.maxY, miner.frame.minY)
                saveScreenshot("\(number)-iphone-unreadable-\(slug)-alert-\(appearance)", app: app)

                miner.tap()
                let editor = app.navigationBars["\(name) alert"]
                XCTAssertTrue(editor.waitForExistence(timeout: 5))
                let threshold = app.textFields["\(prefix).threshold"]
                let original = try XCTUnwrap(threshold.value as? String)
                threshold.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
                threshold.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: original.count) + draft)
                editor.buttons["\(prefix).keyboardDone"].tap()
                let save = app.buttons["\(prefix).save"]
                XCTAssertTrue(save.isEnabled)
                save.tap()
                XCTAssertTrue(app.descendants(matching: .any)["\(prefix).saved"].firstMatch.waitForExistence(timeout: 5))
                editor.buttons["BackButton"].tap()
                XCTAssertTrue(fleet.waitForExistence(timeout: 5))
                XCTAssertTrue(warning.waitForNonExistence(timeout: 5))
                XCTAssertTrue(miner.label.contains(draft) && miner.label.contains("Off"))
                fleet.buttons["BackButton"].tap()
                XCTAssertTrue(app.navigationBars["App settings"].waitForExistence(timeout: 5))
            }
            app.terminate()
        }
    }

    func testCurrentAlertEmptyAndPermissionDeniedStates() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            for hasMiner in [false, true] {
                app.launchArguments = ["--ui-testing", "--ui-test-reduce-motion", "--ui-test-deny-alert-permission"]
                if hasMiner {
                    app.launchArguments += ["--ui-test-loopback-review-port=1", "--ui-test-loopback-manual-refresh"]
                }
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                app.launch()
                openFleetSettings(in: app)

                for (number, name) in [(238, "Temperature"), (239, "Power")] {
                    let slug = name.lowercased()
                    let prefix = "\(slug)Alerts"
                    let row = app.buttons["monitoring.\(prefix)"]
                    revealFleetControl(row, in: app)
                    row.tap()
                    let fleet = app.navigationBars["\(name) alerts"]
                    XCTAssertTrue(fleet.waitForExistence(timeout: 5))
                    let miner = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "\(prefix).miner.")).firstMatch
                    if hasMiner {
                        XCTAssertTrue(miner.waitForExistence(timeout: 5))
                        miner.tap()
                        let editor = app.navigationBars["\(name) alert"]
                        XCTAssertTrue(editor.waitForExistence(timeout: 5))
                        let enabled = app.switches["\(prefix).enabled"]
                        let save = app.buttons["\(prefix).save"]
                        enabled.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
                        XCTAssertEqual(enabled.value as? String, "1", enabled.debugDescription)
                        XCTAssertTrue(save.isEnabled)
                        save.tap()
                        let error = app.staticTexts["\(prefix).error"]
                        let settings = app.buttons["\(prefix).openSettings"]
                        XCTAssertTrue(error.waitForExistence(timeout: 5))
                        XCTAssertEqual(error.label, "Notification permission was not granted. Your saved settings are unchanged. Allow notifications in Settings, then save again.")
                        for element in [error, settings, save] {
                            XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.debugDescription)
                            XCTAssertGreaterThan(element.frame.minY, editor.frame.maxY)
                        }
                        XCTAssertEqual(app.buttons.matching(identifier: "\(prefix).openSettings").count, 1)
                        XCTAssertLessThan(error.frame.maxY, settings.frame.minY)
                        XCTAssertFalse(app.descendants(matching: .any)["\(prefix).saved"].firstMatch.exists)
                        saveScreenshot("\(number + 2)-iphone-\(slug)-alert-permission-denied-\(appearance)", app: app)
                        editor.buttons["BackButton"].tap()
                        XCTAssertTrue(fleet.waitForExistence(timeout: 5))
                        XCTAssertTrue(miner.label.contains("Off"))
                    } else {
                        let title = app.staticTexts["\(prefix).empty.title"]
                        let message = app.staticTexts["\(prefix).empty.message"]
                        XCTAssertTrue(title.waitForExistence(timeout: 5))
                        XCTAssertEqual(title.label, "No miners yet")
                        XCTAssertEqual(message.label, "Add a miner to configure its \(slug) alert.")
                        XCTAssertTrue(app.frame.contains(title.frame) && app.frame.contains(message.frame))
                        XCTAssertFalse(miner.exists)
                        saveScreenshot("\(number)-iphone-\(slug)-alerts-empty-\(appearance)", app: app)
                    }
                    fleet.buttons["BackButton"].tap()
                    XCTAssertTrue(app.navigationBars["App settings"].waitForExistence(timeout: 5))
                }
                app.terminate()
            }
        }
    }

    func testCurrentReportSaveFailureInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for (appearance, format) in [("light", "CSV"), ("dark", "PDF")] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion",
                                   "--ui-test-dashboard-essentials", "--ui-test-fail-first-report-save"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openFleetSettings(in: app)
            let route = app.buttons["monitoring.reports"]
            revealFleetControl(route, in: app)
            route.tap()

            let report = app.navigationBars["Fleet Reports"]
            XCTAssertTrue(report.waitForExistence(timeout: 5))
            let save = app.buttons["fleetReport.save\(format)"]
            revealFleetControl(save, in: app)
            save.tap()

            let notice = app.staticTexts["fleetReport.exportError"]
            let nativeSave = app.buttons["Save"].firstMatch
            if !notice.exists, nativeSave.waitForExistence(timeout: 3) { nativeSave.tap() }
            XCTAssertTrue(notice.waitForExistence(timeout: 6), app.debugDescription)
            XCTAssertEqual(notice.label,
                           "The report could not be saved. Try again when local storage is available. No data was shared.")
            let controlsAreVisible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                let viewport = app.frame
                let actions = [notice, app.buttons["fleetReport.savePDF"], app.buttons["fleetReport.saveCSV"]]
                return actions.allSatisfy { $0.isHittable && viewport.contains($0.frame) }
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [controlsAreVisible], timeout: 4), .completed)
            XCTAssertGreaterThanOrEqual(notice.frame.minY, report.frame.maxY)
            XCTAssertFalse(app.buttons["Close"].exists)
            saveScreenshot("236-iphone-report-save-failure-\(appearance)", app: app)

            save.tap()
            XCTAssertTrue(nativeSave.waitForExistence(timeout: 10), app.debugDescription)
            XCTAssertTrue(nativeSave.isEnabled)
            XCTAssertFalse(notice.isHittable)
            app.terminate()
        }
    }

    func testCurrentReportShareFailureInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for (appearance, format) in [("light", "CSV"), ("dark", "PDF")] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion",
                                   "--ui-test-dashboard-essentials", "--ui-test-fail-first-report-share"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openFleetSettings(in: app)
            let route = app.buttons["monitoring.reports"]
            revealFleetControl(route, in: app)
            route.tap()

            let report = app.navigationBars["Fleet Reports"]
            XCTAssertTrue(report.waitForExistence(timeout: 5))
            let capturedAt = app.staticTexts["fleetReport.capturedAt"]
            let capture = capturedAt.label
            let share = app.buttons["fleetReport.share\(format)"]
            revealFleetControl(share, in: app)
            share.tap()

            let notice = app.staticTexts["fleetReport.exportError"]
            XCTAssertTrue(notice.waitForExistence(timeout: 5))
            XCTAssertEqual(notice.label,
                           "The report could not be prepared. Try again when local storage is available. No data was shared.")
            let exportControlsAreVisible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                let viewport = app.frame
                return notice.isHittable && viewport.contains(notice.frame)
                    && share.isHittable && viewport.contains(share.frame)
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [exportControlsAreVisible], timeout: 4), .completed)
            XCTAssertTrue(notice.isHittable && app.frame.contains(notice.frame), notice.debugDescription)
            XCTAssertGreaterThanOrEqual(notice.frame.minY, report.frame.maxY)
            XCTAssertLessThan(notice.frame.maxY, app.buttons["fleetReport.sharePDF"].frame.minY)
            let close = app.buttons["Close"].firstMatch
            XCTAssertFalse(close.exists)
            saveScreenshot("235-iphone-report-share-failure-\(appearance)", app: app)

            share.tap()
            XCTAssertTrue(close.waitForExistence(timeout: 10))
            close.tap()
            XCTAssertTrue(report.waitForExistence(timeout: 5))
            XCTAssertFalse(notice.exists)
            revealFleetControl(capturedAt, in: app, requireHittable: false)
            XCTAssertEqual(capturedAt.label, capture)
            app.terminate()
        }
    }

    func testCurrentUnavailablePDFPreviewInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion",
                                   "--ui-test-dashboard-essentials", "--ui-test-fail-first-report-preview"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openFleetSettings(in: app)
            let route = app.buttons["monitoring.reports"]
            reveal(route, in: app)
            route.tap()

            let reportBar = app.navigationBars["Fleet Reports"]
            XCTAssertTrue(reportBar.waitForExistence(timeout: 5))
            let capture = app.staticTexts["fleetReport.capturedAt"]
            let originalCapture = capture.label
            let preview = app.buttons["fleetReport.previewPDF"]
            reveal(preview, in: app)
            preview.tap()

            let title = app.staticTexts["fleetReport.pdfUnavailable.title"]
            let message = app.staticTexts["fleetReport.pdfUnavailable.message"]
            let back = app.buttons["fleetReport.pdfUnavailable.return"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            for element in [title, message, back] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertGreaterThanOrEqual(back.frame.height.rounded(), 44)
            XCTAssertFalse(app.staticTexts["fleetReport.pdfPage"].exists)
            saveScreenshot("152-iphone-pdf-unavailable-\(appearance)", app: app)

            back.tap()
            XCTAssertTrue(reportBar.waitForExistence(timeout: 5))
            XCTAssertEqual(capture.label, originalCapture)
            reveal(preview, in: app)
            preview.tap()
            let page = app.staticTexts["fleetReport.pdfPage"]
            XCTAssertTrue(page.waitForExistence(timeout: 5))
            XCTAssertTrue(page.label.hasPrefix("Page 1 of "))
            XCTAssertFalse(title.exists)
            app.navigationBars["Snapshot PDF"].buttons["Done"].tap()
            XCTAssertTrue(reportBar.waitForExistence(timeout: 5))
            app.terminate()
        }
    }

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

    private func verifySnapshotPDFControls(in app: XCUIApplication, page: XCUIElement, fit: XCUIElement) {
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
