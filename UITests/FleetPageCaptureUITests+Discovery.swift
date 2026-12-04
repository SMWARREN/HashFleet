import XCTest

extension FleetPageCaptureUITests {
    func testCurrentMinerReadingsUnavailableInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            server.setInfoResponse(status: 503, json: #"{"error":"Offline fixture"}"#)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion",
                                   "--ui-test-dashboard-essentials"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let miner = minerCard(named: "Loopback review fixture", in: app)
            XCTAssertTrue(miner.waitForExistence(timeout: 10))
            reveal(miner, in: app)
            miner.tap()
            let title = app.staticTexts["detail.unavailable.title"]
            let retry = app.buttons["detail.unavailable.retry"]
            XCTAssertTrue(title.waitForExistence(timeout: 10))
            XCTAssertTrue(title.isHittable && retry.isHittable && retry.isEnabled)
            XCTAssertTrue(app.frame.contains(retry.frame))
            XCTAssertGreaterThanOrEqual(retry.frame.height, 44)
            saveScreenshot("149-iphone-readings-unavailable-\(appearance)", app: app)

            let connection = app.buttons["detail.unavailable.connection"]
            connection.tap()
            let error = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "HTTP 503")).firstMatch
            XCTAssertTrue(error.waitForExistence(timeout: 5))
            connection.tap()

            server.holdNextInfoRead()
            retry.tap()
            let checking = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                server.hasPendingInfoRead && retry.exists && !retry.isEnabled
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [checking], timeout: 5), .completed)
            server.setInfoResponse(status: 200, json: toolsFixtureInfo)
            XCTAssertTrue(server.finishInfoRead(status: 200, json: toolsFixtureInfo))
            XCTAssertTrue(title.waitForNonExistence(timeout: 5))
            let hashrate = app.descendants(matching: .any)["detail.previewHashrate"].firstMatch
            XCTAssertTrue(hashrate.waitForExistence(timeout: 5))
            if appearance == "light" {
                server.setInfoResponse(status: 503, json: #"{"error":"Offline fixture"}"#)
                app.buttons["detail.refresh"].tap()
                let status = app.descendants(matching: .any)["detail.statusDisclosure"].firstMatch
                let offline = XCTNSPredicateExpectation(
                    predicate: NSPredicate { _, _ in status.exists && status.label.contains("Offline") }, object: nil
                )
                XCTAssertEqual(XCTWaiter.wait(for: [offline], timeout: 5), .completed)
                XCTAssertTrue(hashrate.exists)
                XCTAssertFalse(title.exists)
            }
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentFleetMenuSearchInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion",
                                   "--ui-test-dashboard-essentials"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let menu = app.buttons["dashboard.headerLogoButton"]
            XCTAssertTrue(menu.waitForExistence(timeout: 8))
            menu.tap()
            let search = app.textFields["fleetMenu.search"]
            let count = app.staticTexts["fleetMenu.search.count"]
            let clear = app.buttons["fleetMenu.search.clear"]
            let empty = app.staticTexts["sidebar.minerSearchEmpty"]
            let miners = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'sidebar.destination.miner-'"))
            let office = miners.matching(NSPredicate(format: "label CONTAINS 'Office Gamma'")).firstMatch

            XCTAssertTrue(search.waitForExistence(timeout: 5))
            search.tap()
            search.typeText("Zeta\n")
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
            XCTAssertTrue(empty.isHittable && clear.isHittable)
            XCTAssertEqual(count.label, "0 matches")
            XCTAssertEqual(miners.count, 0)
            XCTAssertGreaterThanOrEqual(clear.frame.width, 44)
            XCTAssertGreaterThanOrEqual(clear.frame.height, 44)
            saveScreenshot("148-iphone-find-miner-empty-\(appearance)", app: app)

            clear.tap()
            XCTAssertTrue(count.waitForNonExistence(timeout: 3))
            XCTAssertEqual(miners.count, 3)
            search.tap()
            search.typeText("office-demo\n")
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
            XCTAssertEqual(count.label, "1 match")
            XCTAssertEqual(miners.count, 1)
            XCTAssertTrue(office.isHittable)
            saveScreenshot("148-iphone-find-miner-match-\(appearance)", app: app)

            office.tap()
            XCTAssertTrue(app.navigationBars["Office Gamma"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["fleetMenu.done"].exists)
            app.terminate()
        }
    }

    func testCurrentUnavailableMinerInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion",
                                   "--ui-test-dashboard-essentials", "--ui-test-in-app-alert=missing-miner"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let banner = app.buttons["inAppAlert.banner"]
            XCTAssertTrue(banner.waitForExistence(timeout: 8))
            banner.tap()

            let title = app.staticTexts["unavailableMiner.title"]
            let message = app.staticTexts["unavailableMiner.message"]
            let returnButton = app.buttons["unavailableMiner.return"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            for element in [title, message, returnButton] {
                XCTAssertTrue(element.exists && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertTrue(returnButton.isHittable)
            XCTAssertGreaterThanOrEqual(returnButton.frame.height, 44)
            saveScreenshot("147-iphone-miner-unavailable-\(appearance)", app: app)

            returnButton.tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.buttons["dashboard.settingsMenu"].isHittable)
            XCTAssertFalse(banner.exists)
            app.terminate()
        }
    }

    func testCurrentForegroundBannerInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        let scenarios = [
            ("offline", "--ui-test-in-app-alert", "went offline", "Last known readings"),
            ("recovery", "--ui-test-in-app-alert=recovery", "is back online", "readings have resumed"),
            ("temperature", "--ui-test-in-app-alert=temperature", "Temperature alert", "Check your miner and cooling")
        ]
        for (scenario, fixture, title, message) in scenarios {
            for appearance in ["light", "dark"] {
                app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion",
                                       "--ui-test-dashboard-essentials", "--ui-test-notification-delay=4", fixture]
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                app.launch()

                let banner = app.buttons["inAppAlert.banner"]
                let dismiss = app.buttons["inAppAlert.dismiss"]
                let settings = app.buttons["dashboard.settingsMenu"]
                XCTAssertTrue(banner.waitForExistence(timeout: 9))
                XCTAssertTrue(banner.label.contains(title))
                XCTAssertTrue(banner.label.contains(message))
                let settled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                    settings.isHittable && banner.isHittable && dismiss.isHittable
                        && banner.frame.minY >= settings.frame.maxY - 1
                }, object: nil)
                XCTAssertEqual(XCTWaiter.wait(for: [settled], timeout: 3), .completed,
                               "Banner and dashboard controls must remain reachable in \(scenario) \(appearance).")
                XCTAssertTrue(app.frame.contains(banner.frame) && banner.frame.contains(dismiss.frame))
                XCTAssertGreaterThanOrEqual(banner.frame.minY, settings.frame.maxY - 1)
                XCTAssertGreaterThanOrEqual(dismiss.frame.width, 44)
                XCTAssertGreaterThanOrEqual(dismiss.frame.height, 44)
                saveScreenshot("145-iphone-foreground-banner-\(scenario)-\(appearance)", app: app)

                if scenario == "offline" && appearance == "light" {
                    banner.tap()
                    XCTAssertTrue(app.descendants(matching: .any)["detail.minerTitle"].waitForExistence(timeout: 5))
                } else {
                    dismiss.tap()
                    XCTAssertTrue(settings.isHittable)
                    XCTAssertFalse(app.descendants(matching: .any)["detail.minerTitle"].exists)
                }
                XCTAssertTrue(banner.waitForNonExistence(timeout: 3))
                app.terminate()
            }
        }
    }

    func testCurrentForegroundTemperatureBannerAtLargestText() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }
        app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion",
                               "--ui-test-dashboard-essentials", "--ui-test-in-app-alert=temperature",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()

        let message = app.scrollViews["inAppAlert.messageScroll"]
        let open = app.buttons["inAppAlert.banner"]
        let dismiss = app.buttons["inAppAlert.dismiss"]
        let settings = app.buttons["dashboard.settingsMenu"]
        XCTAssertTrue(message.waitForExistence(timeout: 9))
        for element in [message, open, dismiss] {
            XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
        }
        XCTAssertTrue(settings.isHittable)
        XCTAssertGreaterThanOrEqual(message.frame.minY, settings.frame.maxY - 1)
        XCTAssertLessThanOrEqual(message.frame.maxY, open.frame.minY)
        let reading = message.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Primary chip reported")).firstMatch
        XCTAssertTrue(reading.exists)
        let originalY = reading.frame.minY
        message.swipeUp()
        XCTAssertLessThan(reading.frame.minY, originalY)
        XCTAssertTrue(open.isHittable && dismiss.isHittable)
        dismiss.tap()
        XCTAssertTrue(message.waitForNonExistence(timeout: 3))
    }

    func testCurrentHardwareGuideInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let guide = app.buttons["onboarding.hardwareGuide"]
            let add = app.buttons["onboarding.hardwareGuide.addMiner"]
            let steps = ["network", "address", "monitor"].map {
                app.descendants(matching: .any)["onboarding.hardwareGuide.step.\($0)"].firstMatch
            }
            XCTAssertTrue(guide.waitForExistence(timeout: 10))
            revealFleetControl(guide, in: app)
            XCTAssertEqual(guide.value as? String, "Collapsed")
            XCTAssertFalse(add.exists)
            guide.tap()
            XCTAssertTrue(add.waitForExistence(timeout: 5))
            XCTAssertEqual(guide.value as? String, "Expanded")
            revealFleetControl(add, in: app)

            let navigation = app.navigationBars.firstMatch.frame
            for element in [guide] + steps + [add] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
                XCTAssertGreaterThanOrEqual(element.frame.minY, navigation.maxY, element.identifier)
            }
            XCTAssertTrue(steps[0].label.contains("iPhone"))
            XCTAssertLessThanOrEqual(steps[0].frame.maxY, steps[1].frame.minY)
            XCTAssertLessThanOrEqual(steps[1].frame.maxY, steps[2].frame.minY)
            XCTAssertGreaterThanOrEqual(add.frame.height, 44)
            saveScreenshot("144-iphone-hardware-guide-\(appearance)", app: app)

            if appearance == "light" {
                guide.tap()
                XCTAssertTrue(add.waitForNonExistence(timeout: 5))
                XCTAssertEqual(guide.value as? String, "Collapsed")
            } else {
                add.tap()
                XCTAssertTrue(app.navigationBars["Add a miner"].waitForExistence(timeout: 5))
                app.buttons["addMiner.dismiss"].tap()
                XCTAssertTrue(app.navigationBars["Add a miner"].waitForNonExistence(timeout: 5))
                XCTAssertTrue(guide.exists)
            }
            app.terminate()
        }
    }

    func testCurrentAddMinerLocalNetworkAccessInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for denied in [false, true] {
            for appearance in ["light", "dark"] {
                app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion"]
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                if denied { app.launchArguments.append("--ui-test-local-network-denied") } else { app.launchArguments.append("--ui-test-local-network-approval") }
                app.launch()

                let addMiner = app.buttons["dashboard.addMiner"]
                XCTAssertTrue(addMiner.waitForExistence(timeout: 8))
                addMiner.tap()

                let title = app.staticTexts["Find miners on Wi-Fi"]
                let guidance = app.staticTexts["addMiner.localNetwork.guidance"]
                let action = app.buttons["addMiner.allowLocalNetwork"]
                let scroll = app.scrollViews["addMiner.formScroll"]
                let address = app.textFields["addMiner.address"]
                let save = app.buttons["addMiner.save"]
                XCTAssertTrue(title.waitForExistence(timeout: 5))
                XCTAssertEqual(guidance.label, denied
                               ? "Local network access is off. Turn on Hash Fleet in Settings › Privacy & Security › Local Network, then try again."
                               : "Hash Fleet finds and talks to your miners directly on your Wi-Fi network. Nothing is sent to the internet. "
                                   + "Next, iOS will ask whether to allow this. You can choose either option and change it later in Settings.")
                XCTAssertTrue(action.isEnabled && action.isHittable)
                XCTAssertEqual(action.label, denied ? "Open Settings" : "Continue")
                XCTAssertGreaterThan(action.frame.height, 43.99)
                XCTAssertFalse(app.buttons["addMiner.discoveryStart"].exists)
                for element in [title, guidance, action] {
                    XCTAssertTrue(scroll.frame.contains(element.frame), "Outside the initial viewport: \(element)")
                }
                XCTAssertTrue(address.exists)
                XCTAssertFalse(save.isEnabled)
                let state = denied ? "denied-" : ""
                saveScreenshot("200-iphone-local-network-access-\(state)\(appearance)", app: app)

                if !denied {
                    action.tap()
                    let waiting = app.buttons["addMiner.allowLocalNetwork"]
                    XCTAssertEqual(waiting.label, "Waiting for permission…")
                    XCTAssertFalse(waiting.isEnabled)
                    saveScreenshot("200-iphone-local-network-access-waiting-\(appearance)", app: app)
                    let scan = app.buttons["addMiner.discoveryStart"]
                    XCTAssertTrue(scan.waitForExistence(timeout: 8))
                    XCTAssertEqual(scan.label, "Scan nearby miners")
                    XCTAssertTrue(scan.isHittable)
                    saveScreenshot("200-iphone-local-network-access-ready-\(appearance)", app: app)
                }

                app.buttons["addMiner.dismiss"].tap()
                XCTAssertTrue(action.waitForNonExistence(timeout: 5))
                app.terminate()
            }
        }
    }

    func testCurrentAddMinerScanProgressInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo",
                                   "--ui-test-reduce-motion", "--ui-test-discovery=scanning"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let addMiner = app.buttons["dashboard.addMiner"]
            XCTAssertTrue(addMiner.waitForExistence(timeout: 8))
            addMiner.tap()

            let start = app.buttons["addMiner.discoveryStart"]
            let progress = app.descendants(matching: .any)["addMiner.discoveryProgress"].firstMatch
            let candidate = app.buttons["addMiner.discoveryResult.192.0.2.41"]
            let stop = app.buttons["addMiner.discoveryCancel"]
            let addAll = app.buttons["addMiner.addAll"]
            XCTAssertTrue(start.waitForExistence(timeout: 5))
            XCTAssertFalse(progress.exists)
            start.tap()

            XCTAssertTrue(candidate.waitForExistence(timeout: 5))
            XCTAssertEqual(progress.label, "Scanning for miners")
            XCTAssertEqual(progress.value as? String, "Checked 96 of 254 addresses. 1 miner found.")
            for control in [stop, addAll, candidate] {
                XCTAssertTrue(control.isEnabled && control.isHittable && app.frame.contains(control.frame),
                              control.identifier)
                XCTAssertGreaterThanOrEqual(control.frame.height, 44)
            }
            XCTAssertLessThanOrEqual(stop.frame.maxY, candidate.frame.minY)
            XCTAssertTrue(app.descendants(matching: .any)["addMiner.manualCard"].firstMatch.exists)
            saveScreenshot("199-iphone-miner-scan-progress-\(appearance)", app: app)

            stop.tap()
            let outcome = app.staticTexts["addMiner.discoveryOutcome"]
            XCTAssertTrue(outcome.waitForExistence(timeout: 5))
            XCTAssertEqual(outcome.label, "1 miner found")
            XCTAssertFalse(progress.exists)
            XCTAssertTrue(candidate.exists)
            app.buttons["addMiner.dismiss"].tap()
            XCTAssertTrue(outcome.waitForNonExistence(timeout: 5))
            app.terminate()
        }
    }

    func testCurrentAddMinerDiscoveryInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        let outcomes = [
            ("results", "2 miners found"),
            ("empty", "No compatible miners found"),
            ("unavailable", "Wi-Fi scan unavailable")
        ]
        for (scenario, expectedTitle) in outcomes {
            for appearance in ["light", "dark"] {
                app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo",
                                       "--ui-test-reduce-motion", "--ui-test-discovery=\(scenario)"]
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                app.launch()
                let addMiner = app.buttons["dashboard.addMiner"]
                XCTAssertTrue(addMiner.waitForExistence(timeout: 8))
                addMiner.tap()

                let start = app.buttons["addMiner.discoveryStart"]
                let title = app.staticTexts["addMiner.discoveryOutcome"]
                XCTAssertTrue(start.waitForExistence(timeout: 5))
                XCTAssertFalse(title.exists)
                XCTAssertTrue(start.isHittable)
                start.tap()
                XCTAssertTrue(title.waitForExistence(timeout: 5))
                XCTAssertEqual(title.label, expectedTitle)
                XCTAssertTrue(title.isHittable && app.frame.contains(title.frame))

                if scenario == "results" {
                    let first = app.buttons["addMiner.discoveryResult.192.0.2.41"]
                    let second = app.buttons["addMiner.discoveryResult.192.0.2.42"]
                    let addAll = app.buttons["addMiner.addAll"]
                    for action in [first, second, addAll, start] {
                        XCTAssertTrue(action.isHittable && action.isEnabled && app.frame.contains(action.frame),
                                      action.identifier)
                    }
                    XCTAssertEqual(addAll.label, "Add all (2)")
                    XCTAssertLessThanOrEqual(addAll.frame.maxY, first.frame.minY)
                    XCTAssertTrue(app.descendants(matching: .any)["addMiner.manualCard"].firstMatch.exists)
                } else {
                    let retry = app.buttons["addMiner.discoveryRetry"]
                    XCTAssertTrue(retry.isHittable && retry.isEnabled && app.frame.contains(retry.frame))
                    XCTAssertTrue(app.buttons["addMiner.discoverySettings"].isHittable)
                    XCTAssertFalse(app.buttons["addMiner.addAll"].exists)
                    XCTAssertTrue(app.textFields["addMiner.address"].exists)
                }
                let cancel = app.buttons["addMiner.dismiss"]
                XCTAssertTrue(cancel.isHittable)
                saveScreenshot("142-iphone-miner-discovery-\(scenario)-\(appearance)", app: app)
                cancel.tap()
                XCTAssertTrue(title.waitForNonExistence(timeout: 5))
                app.terminate()
            }
        }
    }

    func testCurrentXMRigCommandReviewInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-testing-mixed-fleet",
                                   "--ui-test-xmrig-review", "--ui-test-dashboard-essentials", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            let cpu = minerCard(named: "Sample CPU", in: app)
            reveal(cpu, in: app)
            XCTAssertTrue(cpu.isHittable)
            cpu.tap()

            let control = app.buttons["detail.xmrigControl"].firstMatch
            reveal(control, in: app)
            XCTAssertTrue(control.isHittable)
            control.tap()

            let status = app.staticTexts["xmrig.control.status"]
            XCTAssertTrue(status.waitForExistence(timeout: 5))
            XCTAssertEqual(status.label, "Mining")
            for (action, titleText, effectText, expectedStatus) in [
                ("pause", "Pause mining?", "can be resumed", "Paused"),
                ("resume", "Resume mining?", "existing local configuration", "Mining")
            ] {
                let trigger = app.buttons["xmrig.control.\(action)"]
                reveal(trigger, in: app)
                XCTAssertTrue(trigger.isHittable && trigger.isEnabled)
                trigger.tap()

                let heading = app.staticTexts["xmrig.review.title"]
                let effect = app.staticTexts["xmrig.review.effect"]
                let cancel = app.buttons["xmrig.review.cancel"]
                let confirm = app.buttons["xmrig.review.confirm"]
                XCTAssertTrue(heading.waitForExistence(timeout: 5))
                XCTAssertEqual(heading.label, titleText)
                XCTAssertGreaterThan(heading.frame.minY, app.frame.minY + app.frame.height * 0.30)
                XCTAssertTrue(effect.label.contains(effectText))
                for element in [heading, effect, cancel, confirm] {
                    XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
                }
                XCTAssertLessThanOrEqual(effect.frame.maxY, confirm.frame.minY)
                XCTAssertTrue(confirm.isEnabled)
                saveScreenshot("141-iphone-xmrig-\(action)-\(appearance)", app: app)

                if action == "pause" {
                    cancel.tap()
                    XCTAssertTrue(heading.waitForNonExistence(timeout: 5))
                    XCTAssertEqual(status.label, "Mining")
                    trigger.tap()
                    XCTAssertTrue(confirm.waitForExistence(timeout: 5))
                }
                confirm.tap()
                XCTAssertTrue(heading.waitForNonExistence(timeout: 5))
                let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", expectedStatus),
                                                       object: status)
                XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed)
            }
            app.terminate()
        }
    }
}
