import XCTest

/// Later capture sections of FleetPageCaptureUITests: miner settings categories, compatibility
/// and endpoint exploration, the Settings tab sub-pages, About, and light appearance coverage.
extension FleetPageCaptureUITests {
    // MARK: - 7. Miner Settings Categories (General, Cooling, Display, Pools, Tuning, Advanced)

    func testCurrentMinerSettingsHubInBothViewsAndAppearances() {
        let app = XCUIApplication()
        defer { app.terminate() }
        for appearance in ["dark", "light"] {
            for mode in ["full", "essentials", "demo"] {
                captureCurrentSettingsHub(app, mode: mode, appearance: appearance)
            }
        }
    }

    func testMinerSettingsWithoutEditableControlsInBothAppearances() throws {
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: """
        {"hostname":"workshop-observer","deviceModel":"BitForge","version":"v2.13.0",
         "ASICModel":"BM1370","hashRate":1234,"power":19.5,"temp":51}
        """)
        server.setASICResponse(status: 200, json: #"{}"#)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let settings = app.buttons["detail.previewControls.settings"]
            reveal(settings, in: app)
            XCTAssertTrue(settings.isHittable)
            settings.tap()

            let heading = app.staticTexts["settings.hubTitle"]
            let status = app.staticTexts["settings.controlsUnavailable.title"]
            let guidance = app.staticTexts["settings.controlsUnavailable.guidance"]
            let diagnostics = app.buttons["settings.preview.diagnostics"]
            let tools = app.buttons["settings.preview.tools"]
            let compatibility = app.buttons["settings.preview.compatibility"]
            XCTAssertTrue(status.waitForExistence(timeout: 5))
            XCTAssertEqual(status.label, "No editable controls")
            XCTAssertTrue(guidance.label.contains("Open Diagnostics"))
            XCTAssertFalse(app.staticTexts["Save or confirm to send edits to this miner."].exists)
            XCTAssertFalse(app.staticTexts["Controls"].exists)
            XCTAssertFalse(app.descendants(matching: .any)["miner.offlineReadOnly"].firstMatch.exists)
            for element in [heading, status, guidance, diagnostics, tools, compatibility] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertLessThan(diagnostics.frame.minY, tools.frame.minY)
            XCTAssertGreaterThanOrEqual(diagnostics.frame.height.rounded(), 44)
            saveScreenshot("171-iphone-miner-settings-no-editable-controls-\(appearance)", app: app)

            diagnostics.tap()
            let firmware = app.descendants(matching: .any)["settings.reportedState.firmware"].firstMatch
            XCTAssertTrue(firmware.waitForExistence(timeout: 5))
            XCTAssertTrue(firmware.label.contains("v2.13.0"))
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testMinerSettingsOfflineRecoveryInBothAppearances() throws {
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["dark", "light"] {
            server.setInfoResponse(status: 200, json: toolsFixtureInfo)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)

            server.setInfoResponse(status: 503, json: #"{"error":"Offline fixture"}"#)
            app.buttons["detail.refresh"].tap()
            let status = app.descendants(matching: .any)["detail.statusDisclosure"].firstMatch
            let offline = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                status.exists && status.label.contains("Offline")
            }, object: nil)
            wait(for: [offline], timeout: 5)

            let settings = app.buttons["detail.previewControls.settings"]
            reveal(settings, in: app)
            XCTAssertTrue(settings.isHittable)
            settings.tap()

            let title = app.staticTexts["settings.connection.title"]
            let guidance = app.staticTexts["settings.connection.guidance"]
            let lastReading = app.staticTexts["settings.connection.lastReading"]
            let refresh = app.buttons["settings.connection.refresh"]
            let tuning = app.buttons["settings.preview.tuning"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(title.label, "Miner is unreachable")
            XCTAssertTrue(guidance.label.contains("read only"))
            XCTAssertTrue(lastReading.label.hasPrefix("Last reading"))
            XCTAssertEqual(refresh.label, "Refresh connection")
            XCTAssertTrue(refresh.isEnabled)
            XCTAssertGreaterThanOrEqual(refresh.frame.height.rounded(), 44)
            for element in [title, guidance, lastReading, refresh, app.buttons["settings.preview.diagnostics"],
                            app.buttons["settings.preview.tools"], app.buttons["settings.preview.compatibility"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertFalse(tuning.exists)
            XCTAssertFalse(app.staticTexts["settings.controlsUnavailable.title"].exists)
            saveScreenshot("172-iphone-miner-settings-offline-\(appearance)", app: app)

            let readsBeforeRefresh = server.journal.filter { $0.path == "/api/system/info" }.count
            server.holdNextInfoRead()
            refresh.tap()
            let pending = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                server.hasPendingInfoRead && refresh.exists && !refresh.isEnabled
            }, object: nil)
            wait(for: [pending], timeout: 5)
            XCTAssertFalse(tuning.exists)
            server.setInfoResponse(status: 200, json: toolsFixtureInfo)
            XCTAssertTrue(server.finishInfoRead(status: 200, json: toolsFixtureInfo))
            XCTAssertTrue(title.waitForNonExistence(timeout: 5))
            XCTAssertTrue(tuning.waitForExistence(timeout: 5))
            XCTAssertTrue(tuning.isEnabled)
            XCTAssertEqual(server.journal.filter { $0.path == "/api/system/info" }.count, readsBeforeRefresh + 1)
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentMinerSettingsDiagnosticsInBothAppearances() throws {
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let settings = app.buttons["detail.previewControls.settings"]
            reveal(settings, in: app)
            settings.tap()
            let route = app.buttons["settings.preview.diagnostics"]
            reveal(route, in: app)
            let beforeOpening = server.journal.filter { $0.path == "/api/system/info" }.count
            route.tap()

            let title = app.staticTexts["settings.diagnostics.title"]
            let source = app.descendants(matching: .any)["settings.reportedState.source"].firstMatch
            let system = app.staticTexts["settings.diagnostics.system.title"]
            let cooling = app.staticTexts["settings.diagnostics.cooling.title"]
            let details = app.buttons["detail.diagnosticsDisclosure"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertTrue(source.label.contains("read only"))
            XCTAssertEqual(system.label, "System & clocks")
            XCTAssertEqual(cooling.label, "Cooling & ASIC errors")
            XCTAssertLessThan(system.frame.minY, cooling.frame.minY)
            for (id, value) in [("firmware", "v2.13.0"), ("frequency.configured", "550 MHz"),
                                ("temperature.primary", "51 °C"), ("hardwareErrors", "Not reported")] {
                let reading = app.descendants(matching: .any)["settings.reportedState.\(id)"].firstMatch
                XCTAssertTrue(reading.label.contains(value), reading.label)
                XCTAssertTrue(reading.isHittable && app.frame.contains(reading.frame), id)
            }
            for element in [title, source, system, cooling, details] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertEqual(details.value as? String, "Collapsed")
            XCTAssertGreaterThanOrEqual(details.frame.height.rounded(), 44)
            saveScreenshot("173-iphone-miner-settings-diagnostics-\(appearance)", app: app)

            details.tap()
            XCTAssertTrue(app.descendants(matching: .any)["diagnostics.section.electrical"].firstMatch.waitForExistence(timeout: 5))
            XCTAssertEqual(details.value as? String, "Expanded")
            XCTAssertEqual(server.journal.filter { $0.path == "/api/system/info" }.count, beforeOpening)
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func captureCurrentSettingsHub(_ app: XCUIApplication, mode: String, appearance: String) {
        let showsCompactHub = mode != "demo"
        app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion"]
        if showsCompactHub {
            app.launchArguments += ["--preview-number-first", "--preview-number-first-detail",
                                    "--preview-number-first-settings-hub", "--preview-number-first-cooling"]
        }
        if mode == "essentials" { app.launchArguments.append("--ui-test-dashboard-essentials") }
        if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
        app.launch()

        let miner = minerCard(named: "Workshop Gamma", in: app)
        reveal(miner, in: app)
        XCTAssertTrue(miner.isHittable)
        miner.tap()
        let entry = app.buttons[showsCompactHub ? "detail.previewControls.settings" : "detail.settings"]
        reveal(entry, in: app)
        XCTAssertTrue(entry.isHittable)
        entry.tap()

        let heading = app.staticTexts["settings.hubTitle"]
        XCTAssertTrue(heading.waitForExistence(timeout: 6))
        XCTAssertTrue(heading.isHittable)
        let general = app.buttons[showsCompactHub ? "settings.preview.general" : "settings.general"]
        XCTAssertTrue(general.isHittable)
        if showsCompactHub {
            XCTAssertTrue(app.buttons["settings.preview.restart"].exists)
            XCTAssertEqual(app.buttons["settings.preview.diagnostics"].exists, mode == "full")
        } else {
            let quickEdit = app.textFields["settings.quick.hostname"]
            XCTAssertTrue(quickEdit.exists)
            XCTAssertLessThan(general.frame.maxY, quickEdit.frame.minY)
        }
        saveScreenshot("23-iphone-\(mode)-\(appearance)", app: app)
        general.tap()
        XCTAssertTrue(app.textFields["settings.general.hostname"].waitForExistence(timeout: 6))
        app.navigationBars["General"].buttons.firstMatch.tap()
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        app.terminate()
    }

    func testCurrentGeneralSettingsInBothViewsAndAppearances() throws {
        let server = try LoopbackMinerServer()
        server.enableStatisticsInterval(30)
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["dark", "light"] {
            for mode in ["full", "essentials"] {
                app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                       "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
                if mode == "essentials" { app.launchArguments.append("--ui-test-dashboard-essentials") }
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                app.launch()

                let miner = minerCard(named: "Loopback review fixture", in: app)
                XCTAssertTrue(miner.waitForExistence(timeout: 10))
                let connected = XCTNSPredicateExpectation(
                    predicate: NSPredicate(format: "label CONTAINS[c] 'online'"), object: miner
                )
                XCTAssertEqual(XCTWaiter.wait(for: [connected], timeout: 10), .completed)
                reveal(miner, in: app)
                miner.tap()

                let settings = app.buttons["detail.previewControls.settings"]
                reveal(settings, in: app)
                XCTAssertTrue(settings.isHittable)
                settings.tap()

                let general = app.buttons["settings.preview.general"]
                XCTAssertTrue(general.waitForExistence(timeout: 6))
                general.tap()
                let heading = app.staticTexts["settings.general.title"]
                let hostname = app.textFields["settings.general.hostname"]
                XCTAssertTrue(heading.waitForExistence(timeout: 6))
                XCTAssertEqual(hostname.value as? String, "loopback-before")
                let interval = app.buttons["settings.general.interval"]
                XCTAssertEqual(interval.value as? String, "30 seconds")
                XCTAssertTrue(app.buttons["settings.general.saveHostname"].exists)
                XCTAssertTrue(app.buttons["settings.general.saveInterval"].exists)
                saveScreenshot("25-iphone-\(mode)-\(appearance)", app: app)

                if mode == "essentials", appearance == "light" {
                    try verifyGeneralSettingsSave(app, server: server)
                }
                app.terminate()
            }
        }
    }

    func verifyGeneralSettingsSave(_ app: XCUIApplication, server: LoopbackMinerServer) throws {
        let interval = app.buttons["settings.general.interval"]
        reveal(interval, in: app)
        interval.tap()
        let minute = app.buttons["1 minute"].firstMatch
        XCTAssertTrue(minute.waitForExistence(timeout: 5))
        minute.tap()
        XCTAssertEqual(interval.value as? String, "1 minute")
        let estimate = app.descendants(matching: .any)["settings.general.retention"].firstMatch
        XCTAssertTrue(estimate.label.contains("About 12 hours"))
        XCTAssertTrue(server.writes.isEmpty)

        let saveInterval = app.buttons["settings.general.saveInterval"]
        reveal(saveInterval, in: app)
        saveInterval.tap()
        dismissGeneralSaveReceipt(app, screenshot: "128-iphone-miner-settings-save-accepted-light")
        XCTAssertEqual(interval.value as? String, "1 minute")

        let hostname = app.textFields["settings.general.hostname"]
        reveal(hostname, in: app, towardTop: true)
        hostname.tap()
        hostname.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "loopback-before".count)
                          + "workshop-gamma\n")
        XCTAssertEqual(server.writes.count, 1)
        let saveName = app.buttons["settings.general.saveHostname"]
        reveal(saveName, in: app)
        saveName.tap()
        dismissGeneralSaveReceipt(app)
        XCTAssertEqual(hostname.value as? String, "workshop-gamma")
        XCTAssertEqual(server.writes.map(\.method), ["PATCH", "PATCH"])
        let payloads = try server.writes.map { try JSONSerialization.jsonObject(with: $0.body) as? NSDictionary }
        XCTAssertEqual(payloads, [["statsFrequency": 60] as NSDictionary, ["hostname": "workshop-gamma"] as NSDictionary])
    }

    func dismissGeneralSaveReceipt(_ app: XCUIApplication, screenshot: String? = nil) {
        let receipt = app.staticTexts["settings.saveResult.title"]
        XCTAssertTrue(receipt.waitForExistence(timeout: 8))
        XCTAssertEqual(receipt.label, "Request accepted")
        let done = app.buttons["settings.saveResult.done"]
        assertSaveResultFits(app, action: done)
        if let screenshot { saveScreenshot(screenshot, app: app) }
        done.tap()
        XCTAssertTrue(receipt.waitForNonExistence(timeout: 5))
    }

    func testCurrentCoolingReviewInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            server.holdCoolingWrites(temperatureTarget: 60)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let miner = minerCard(named: "Loopback review fixture", in: app)
            XCTAssertTrue(miner.waitForExistence(timeout: 10))
            let connected = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label CONTAINS[c] 'online'"), object: miner
            )
            XCTAssertEqual(XCTWaiter.wait(for: [connected], timeout: 10), .completed)
            reveal(miner, in: app)
            miner.tap()
            let route = app.buttons["detail.previewControls.cooling"]
            reveal(route, in: app)
            route.tap()
            let decrease = app.buttons["cooling.temptarget.decrease"]
            reveal(decrease, in: app)
            decrease.tap()

            let commit = app.buttons["cooling.commit"]
            reveal(commit, in: app)
            commit.tap()
            let review = app.navigationBars["Review cooling changes"]
            XCTAssertTrue(review.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["cooling.review.target"].label.contains("127.0.0.1:\(port)"))
            let change = app.descendants(matching: .any)["cooling.review.change.temptarget"].firstMatch
            XCTAssertTrue(change.label.contains("60 °C"))
            XCTAssertTrue(change.label.contains("59 °C"))
            XCTAssertTrue(app.staticTexts["cooling.review.json"].label.contains("\"temptarget\" : 59"))
            XCTAssertTrue(server.writes.isEmpty)
            saveScreenshot("106-iphone-review-cooling-\(appearance)", app: app)

            if appearance == "light" {
                app.buttons["cooling.review.cancel"].tap()
                XCTAssertTrue(review.waitForNonExistence(timeout: 5))
                XCTAssertTrue(commit.isEnabled)
                XCTAssertTrue(server.writes.isEmpty)
            } else {
                let apply = app.buttons["cooling.review.apply"]
                XCTAssertTrue(apply.isHittable)
                apply.tap()
                XCTAssertTrue(apply.wait(for: \.label, toEqual: "Applying…", timeout: 5))
                XCTAssertFalse(apply.isEnabled)
                XCTAssertFalse(app.buttons["cooling.review.cancel"].isEnabled)
                let pending = XCTNSPredicateExpectation(
                    predicate: NSPredicate { _, _ in server.hasPendingCoolingWrite }, object: nil
                )
                XCTAssertEqual(XCTWaiter.wait(for: [pending], timeout: 8), .completed)
                let write = try XCTUnwrap(server.writes.first)
                XCTAssertEqual(server.writes.count, 1)
                XCTAssertEqual(try JSONSerialization.jsonObject(with: write.body) as? [String: Int], ["temptarget": 59])
                XCTAssertTrue(server.finishCoolingWrite())
                XCTAssertTrue(app.staticTexts["cooling.result"].waitForExistence(timeout: 8))
            }
            app.terminate()
        }
    }

    func testCurrentCoolingSettingsInBothViewsAndAppearances() throws {
        let server = try LoopbackMinerServer()
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["dark", "light"] {
            for mode in ["full", "essentials"] {
                server.holdCoolingWrites(temperatureTarget: 60)
                app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                       "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
                if mode == "essentials" { app.launchArguments.append("--ui-test-dashboard-essentials") }
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                app.launch()
                let miner = minerCard(named: "Loopback review fixture", in: app)
                XCTAssertTrue(miner.waitForExistence(timeout: 10))
                let connected = XCTNSPredicateExpectation(
                    predicate: NSPredicate(format: "label CONTAINS[c] 'online'"), object: miner
                )
                XCTAssertEqual(XCTWaiter.wait(for: [connected], timeout: 10), .completed)
                reveal(miner, in: app)
                miner.tap()

                let route = app.buttons["detail.previewControls.cooling"]
                reveal(route, in: app)
                XCTAssertTrue(route.isHittable)
                route.tap()
                let heading = app.staticTexts["settings.cooling.title"]
                XCTAssertTrue(heading.waitForExistence(timeout: 6))
                XCTAssertEqual(app.staticTexts["settings.cooling.temperatureReading"].label, "51 °C")
                XCTAssertEqual(app.staticTexts["settings.cooling.fanSpeedReading"].label, "65 %")
                XCTAssertTrue(app.buttons["cooling.mode.automatic"].isSelected)
                let commit = app.buttons["cooling.commit"]
                XCTAssertEqual(commit.label, mode == "full" ? "Review Changes" : "Apply Changes")
                XCTAssertFalse(commit.isEnabled)
                saveScreenshot("26-iphone-\(mode)-\(appearance)", app: app)

                if appearance == "light" {
                    try verifyCoolingSettingSave(app, server: server, reviewChanges: mode == "full")
                }
                app.terminate()
            }
        }
    }

    func verifyCoolingSettingSave(
        _ app: XCUIApplication, server: LoopbackMinerServer, reviewChanges: Bool
    ) throws {
        let writeCount = server.writes.count
        let decrease = app.buttons["cooling.temptarget.decrease"]
        reveal(decrease, in: app)
        decrease.tap()
        XCTAssertTrue(app.staticTexts["cooling.temptarget.value"].label.contains("59"))
        XCTAssertEqual(server.writes.count, writeCount)

        let commit = app.buttons["cooling.commit"]
        reveal(commit, in: app)
        commit.tap()
        if reviewChanges {
            let json = app.staticTexts["cooling.review.json"]
            XCTAssertTrue(json.waitForExistence(timeout: 5))
            XCTAssertTrue(json.label.contains("\"temptarget\""))
            XCTAssertEqual(server.writes.count, writeCount)
            app.buttons["cooling.review.apply"].tap()
        }
        let pending = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in server.hasPendingCoolingWrite }, object: nil
        )
        XCTAssertEqual(XCTWaiter.wait(for: [pending], timeout: 8), .completed)
        XCTAssertEqual(server.writes.count, writeCount + 1)
        let write = try XCTUnwrap(server.writes.last)
        let payload = try JSONSerialization.jsonObject(with: write.body) as? [String: Int]
        XCTAssertEqual(payload, ["temptarget": 59])
        XCTAssertTrue(server.finishCoolingWrite())
        XCTAssertTrue(app.staticTexts["cooling.result"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["cooling.temptarget.value"].label.contains("59"))
        XCTAssertFalse(commit.isEnabled)
    }

    func testCurrentDisplaySettingsInBothViewsAndAppearances() throws {
        let server = try LoopbackMinerServer()
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["dark", "light"] {
            for mode in ["full", "essentials"] {
                server.holdDisplayWrites()
                app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                       "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
                if mode == "essentials" { app.launchArguments.append("--ui-test-dashboard-essentials") }
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                app.launch()
                let miner = minerCard(named: "Loopback review fixture", in: app)
                XCTAssertTrue(miner.waitForExistence(timeout: 10))
                let connected = XCTNSPredicateExpectation(
                    predicate: NSPredicate(format: "label CONTAINS[c] 'online'"), object: miner
                )
                XCTAssertEqual(XCTWaiter.wait(for: [connected], timeout: 10), .completed)
                reveal(miner, in: app)
                miner.tap()

                let settings = app.buttons["detail.previewControls.settings"]
                reveal(settings, in: app)
                XCTAssertTrue(settings.isHittable)
                settings.tap()
                let display = app.buttons["settings.preview.display"]
                XCTAssertTrue(display.waitForExistence(timeout: 6))
                display.tap()

                let heading = app.staticTexts["settings.display.title"]
                XCTAssertTrue(heading.waitForExistence(timeout: 6))
                XCTAssertEqual(app.buttons["settings.display.rotation"].value as? String, "0°")
                XCTAssertEqual(app.switches["settings.display.inversion"].value as? String, "0")
                XCTAssertEqual(app.textFields["settings.display.timeout"].value as? String, "5")
                let saveTimeout = app.buttons["settings.display.save.displayTimeout"]
                XCTAssertLessThanOrEqual(saveTimeout.frame.maxY, app.frame.maxY)
                saveScreenshot("27-iphone-\(mode)-\(appearance)", app: app)

                if mode == "full" || appearance == "light" {
                    try verifyDisplayDraftAndSave(app, server: server, essentials: mode == "essentials",
                                                  appearance: appearance)
                }
                app.terminate()
            }
        }
    }
}
