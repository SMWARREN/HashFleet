import XCTest

extension FleetPageCaptureUITests {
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

    func verifyAboutActions(in app: XCUIApplication, support: XCUIElement) {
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
}
