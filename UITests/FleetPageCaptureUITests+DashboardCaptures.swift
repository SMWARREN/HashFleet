import XCTest

extension FleetPageCaptureUITests {
    func captureCurrentDemoOverview(_ app: XCUIApplication, appearance: String, mode: String) {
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

    func chooseView(_ title: String, in app: XCUIApplication) {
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
}
