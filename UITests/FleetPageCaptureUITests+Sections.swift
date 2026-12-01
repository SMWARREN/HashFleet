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

    private func captureCurrentSettingsHub(_ app: XCUIApplication, mode: String, appearance: String) {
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

    private func verifyGeneralSettingsSave(_ app: XCUIApplication, server: LoopbackMinerServer) throws {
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

    private func dismissGeneralSaveReceipt(_ app: XCUIApplication, screenshot: String? = nil) {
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

    private func verifyCoolingSettingSave(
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

    private func verifyDisplayDraftAndSave(
        _ app: XCUIApplication, server: LoopbackMinerServer, essentials: Bool, appearance: String
    ) throws {
        let before = server.writes.count
        if !essentials {
            let rotation = app.buttons["settings.display.rotation"]
            rotation.tap()
            let quarterTurn = app.buttons["90°"].firstMatch
            XCTAssertTrue(quarterTurn.waitForExistence(timeout: 5))
            quarterTurn.tap()
            XCTAssertEqual(rotation.value as? String, "90°")
            XCTAssertEqual(server.writes.count, before)
            try verifyDisplayWrite(app, server: server, field: "rotation", value: 90,
                                   screenshot: "128-iphone-miner-settings-save-\(appearance)")
            XCTAssertEqual(rotation.value as? String, "90°")
            return
        }

        let inversion = app.switches["settings.display.inversion"]
        reveal(inversion, in: app)
        inversion.tap()
        XCTAssertEqual(inversion.value as? String, "1")
        XCTAssertEqual(server.writes.count, before)
        try verifyDisplayWrite(app, server: server, field: "invertscreen", value: 1)
        XCTAssertEqual(inversion.value as? String, "1")

        let timeout = app.textFields["settings.display.timeout"]
        reveal(timeout, in: app)
        timeout.tap()
        timeout.typeText(XCUIKeyboardKey.delete.rawValue + "10")
        let done = app.navigationBars["Display"].buttons["settings.keyboardDone"]
        XCTAssertTrue(done.isHittable)
        done.tap()
        XCTAssertEqual(timeout.value as? String, "10")
        XCTAssertEqual(server.writes.count, before + 1)
        try verifyDisplayWrite(app, server: server, field: "displayTimeout", value: 10, restart: true)
        XCTAssertEqual(timeout.value as? String, "10")
    }

    private func verifyDisplayWrite(
        _ app: XCUIApplication, server: LoopbackMinerServer, field: String, value: Int,
        restart: Bool = false, screenshot: String? = nil
    ) throws {
        let before = server.writes.count
        let save = app.buttons["settings.display.save.\(field)"]
        reveal(save, in: app)
        save.tap()
        let pending = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in server.hasPendingDisplayWrite }, object: nil
        )
        XCTAssertEqual(XCTWaiter.wait(for: [pending], timeout: 8), .completed)
        XCTAssertTrue(save.wait(for: \.label, toEqual: "Saving…", timeout: 4))
        let offer = app.staticTexts["settings.saveResult.title"]
        XCTAssertFalse(offer.exists)
        XCTAssertEqual(server.writes.count, before + 1)
        let write = try XCTUnwrap(server.writes.last)
        XCTAssertEqual(try JSONSerialization.jsonObject(with: write.body) as? [String: Int], [field: value])
        XCTAssertTrue(server.finishDisplayWrite())
        XCTAssertTrue(offer.waitForExistence(timeout: 8))
        XCTAssertEqual(offer.label, "Display settings saved")
        let restartButton = app.buttons["settings.saveResult.restart"]
        let later = app.buttons["settings.saveResult.later"]
        assertSaveResultFits(app, action: restartButton)
        XCTAssertTrue(later.isHittable)
        XCTAssertLessThanOrEqual(later.frame.maxY, app.frame.maxY)
        if let screenshot { saveScreenshot(screenshot, app: app) }
        (restart ? restartButton : later).tap()
        XCTAssertTrue(offer.waitForNonExistence(timeout: 5))
        if restart {
            let requested = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in server.writes.last?.path == "/api/system/restart" }, object: nil
            )
            XCTAssertEqual(XCTWaiter.wait(for: [requested], timeout: 8), .completed)
            XCTAssertEqual(server.writes.count, before + 2)
            XCTAssertEqual(server.writes.last?.method, "POST")
        } else {
            XCTAssertEqual(server.writes.count, before + 1)
        }
    }

    private func assertSaveResultFits(_ app: XCUIApplication, action: XCUIElement) {
        let title = app.staticTexts["settings.saveResult.title"]
        let message = app.staticTexts["settings.saveResult.message"]
        let address = app.descendants(matching: .any)["settings.saveResult.address"].firstMatch
        XCTAssertTrue(action.isHittable)
        XCTAssertLessThanOrEqual(action.frame.maxY, app.frame.maxY)
        for element in [title, address, message] {
            XCTAssertTrue(element.exists)
            XCTAssertLessThanOrEqual(element.frame.maxY, action.frame.minY)
        }
    }

    func testCapture07_MinerSettingsCategories() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo"]
        app.launch()
        assertNoLegacyModeSelector(in: app)
        defer { app.terminate() }
        let miner = minerCard(named: "Workshop Gamma", in: app)
        reveal(miner, in: app)
        miner.tap()
        let settings = app.buttons["detail.settings"]
        reveal(settings, in: app)
        settings.tap()
        XCTAssertTrue(app.navigationBars["Miner settings"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.textFields["settings.quick.hostname"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["settings.reportedState"].exists)
        saveScreenshot("23_miner_settings_unified_workspace", app: app)
        let pages = [("general", "General", "25"), ("cooling", "Cooling", "26"),
                     ("display", "Display", "27"), ("pools", "Pools", "28"),
                     ("tuning", "Frequency & voltage", "31"), ("advanced", "Tools & firmware", "32")]
        for (id, title, number) in pages {
            let route = app.buttons["settings.\(id)"]
            reveal(route, in: app)
            XCTAssertTrue(route.exists && route.isHittable)
            app.staticTexts[title].firstMatch.tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["BackButton"].exists)
            saveScreenshot("\(number)_miner_settings_category_\(id)", app: app)
            if id == "pools" {
                captureGuidedPoolSetup(app)
            }
            if id == "advanced" {
                captureAdvancedDetours(app)
            }
            let backButtons = app.buttons.matching(identifier: "BackButton")
            XCTAssertGreaterThan(backButtons.count, 0)
            backButtons.element(boundBy: backButtons.count - 1).tap()
            let settingsHub = app.textFields["settings.quick.hostname"]
            if !settingsHub.waitForExistence(timeout: 1) {
                let settings = app.buttons["detail.settings"]
                reveal(settings, in: app)
                XCTAssertTrue(settings.waitForExistence(timeout: 5) && settings.isHittable)
                settings.tap()
            }
            XCTAssertTrue(settingsHub.waitForExistence(timeout: 5))
        }
    }

    private func captureGuidedPoolSetup(_ app: XCUIApplication) {
        let guided = app.buttons["settings.pools.guidedSetup"]
        reveal(guided, in: app)
        guided.tap()
        XCTAssertTrue(app.navigationBars["Guided Pool Setup"].waitForExistence(timeout: 5))
        saveScreenshot("29_mining_setup_catalog_modal", app: app)
        app.swipeUp()
        saveScreenshot("30_mining_setup_catalog_scrolled", app: app)
        app.navigationBars["Guided Pool Setup"].buttons.firstMatch.tap()
    }

    private func captureAdvancedDetours(_ app: XCUIApplication) {
        let custom = app.buttons["settings.customJSON"]
        reveal(custom, in: app)
        custom.tap()
        XCTAssertTrue(app.textViews["custom_json.editor"].waitForExistence(timeout: 5))
        saveScreenshot("51_custom_firmware_json", app: app)
        app.navigationBars["Custom JSON"].buttons.firstMatch.tap()
        let firmware = app.buttons["Firmware OTA update"]
        reveal(firmware, in: app)
        firmware.tap()
        XCTAssertTrue(app.navigationBars["Upload firmware"].waitForExistence(timeout: 5))
        saveScreenshot("52_firmware_update", app: app)
        app.navigationBars["Upload firmware"].buttons.firstMatch.tap()
        let webUI = app.buttons["Custom web UI update"]
        reveal(webUI, in: app)
        webUI.tap()
        XCTAssertTrue(app.navigationBars["Upload web interface"].waitForExistence(timeout: 5))
        saveScreenshot("53_web_interface_update", app: app)
        app.navigationBars["Upload web interface"].buttons.firstMatch.tap()
    }

    // MARK: - 8. Compatibility, Endpoint Explorer, Live Console & Write Preview Sheet

    func testCapture08_CompatibilityAndEndpointExplorerAndLiveConsole() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo"]
        app.launch()
        assertNoLegacyModeSelector(in: app)
        defer { app.terminate() }

        XCTAssertTrue(app.navigationBars["Hash Fleet"].waitForExistence(timeout: 8))

        // Open first miner
        let miner = minerCard(named: "Workshop Gamma", in: app)
        reveal(miner, in: app)
        miner.tap()

        // 1. Check Compatibility
        let compatLink = app.buttons["detail.compatibility"]
        reveal(compatLink, in: app)
        if compatLink.waitForExistence(timeout: 5) {
            compatLink.tap()
            XCTAssertTrue(app.navigationBars["Check compatibility"].waitForExistence(timeout: 6))
            saveScreenshot("33_miner_compatibility_view", app: app)
            app.swipeUp()
            saveScreenshot("34_miner_compatibility_view_scrolled", app: app)
            app.navigationBars.buttons.firstMatch.tap()
        }

        // Developer tools are directly visible after the explicit mode opt-in. The section header
        // is a visual grouping label and is not guaranteed to remain a separate accessibility node.
        let endpointExplorer = app.buttons["detail.endpointExplorer"]
        reveal(endpointExplorer, in: app)
        XCTAssertTrue(endpointExplorer.exists && endpointExplorer.isHittable)

        // 2. Endpoint Explorer
        endpointExplorer.tap()
        XCTAssertTrue(app.navigationBars["Endpoint explorer"].waitForExistence(timeout: 6))
        saveScreenshot("35_endpoint_explorer_catalog", app: app)

        // Open a read endpoint (e.g. System info GET /api/system/info)
        let systemInfoRow = app.staticTexts["System info"].firstMatch
        if systemInfoRow.waitForExistence(timeout: 4) {
            systemInfoRow.tap()
            XCTAssertTrue(app.navigationBars["System info"].waitForExistence(timeout: 5))
            saveScreenshot("36_miner_endpoint_read_view", app: app)
            app.navigationBars.buttons.firstMatch.tap()
        }

        captureWriteEndpointReview(app)
        app.navigationBars.buttons.firstMatch.tap()

        // 3. Live Console
        let liveConsole = app.buttons["detail.liveConsole"]
        reveal(liveConsole, in: app)
        if liveConsole.waitForExistence(timeout: 5) {
            liveConsole.tap()
            XCTAssertTrue(app.navigationBars["Live console"].waitForExistence(timeout: 6))
            saveScreenshot("39_miner_live_console", app: app)
            app.navigationBars.buttons.firstMatch.tap()
        }
    }

    /// Opens a write endpoint (e.g. Restart POST /api/system/restart) and captures the
    /// confirmation review sheet presented before sending.
    private func captureWriteEndpointReview(_ app: XCUIApplication) {
        let restartRow = app.staticTexts["Restart device"].firstMatch
        reveal(restartRow, in: app)
        XCTAssertTrue(restartRow.exists && restartRow.isHittable)
        guard restartRow.waitForExistence(timeout: 4) else { return }
        restartRow.tap()
        XCTAssertTrue(app.navigationBars["Restart device"].waitForExistence(timeout: 5))
        saveScreenshot("37_miner_endpoint_write_view", app: app)

        // Tap send request to bring up the confirmation review sheet
        let sendBtn = app.buttons["endpoint.send"]
        if sendBtn.waitForExistence(timeout: 4), sendBtn.isEnabled {
            sendBtn.tap()
            _ = app.navigationBars["Review before sending"].waitForExistence(timeout: 4)
            saveScreenshot("38_write_confirmation_review_sheet", app: app)
            if app.buttons["Cancel"].exists {
                app.buttons["Cancel"].tap()
            }
        }
        app.navigationBars.buttons.firstMatch.tap()
    }

    // MARK: - 9. Settings Tab & Sub-Pages

    func testCapture09_SettingsTabAndSubPages() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo"]
        app.launch()
        defer { app.terminate() }

        XCTAssertTrue(app.buttons["dashboard.settingsMenu"].waitForExistence(timeout: 8))
        openFleetSettings(in: app)
        saveScreenshot("40_settings_main_menu", app: app)

        let pages = [
            (id: "monitoring.fleet", title: "Preferences", screenshot: "41_settings_fleet_preferences"),
            (id: "monitoring.widgets", title: "Widgets", screenshot: "42_settings_widgets_page"),
            (id: "monitoring.liveActivity", title: "Live Activity", screenshot: "43_settings_live_activity_page"),
            (id: "monitoring.systemFeatures", title: "Shortcuts & Controls", screenshot: "44_settings_shortcuts_and_controls"),
            (id: "monitoring.performance", title: "Frame Pacing", screenshot: "45_settings_frame_pacing_diagnostics")
        ]

        for page in pages {
            let route = app.buttons[page.id]
            reveal(route, in: app)
            XCTAssertTrue(route.waitForExistence(timeout: 5) && route.isHittable)
            route.tap()
            let navigationBar = app.navigationBars[page.title]
            XCTAssertTrue(navigationBar.waitForExistence(timeout: 5))
            saveScreenshot(page.screenshot, app: app)
            navigationBar.buttons.firstMatch.tap()
            XCTAssertTrue(app.buttons["monitoring.settings.done"].waitForExistence(timeout: 5))
        }
    }

    // MARK: - 10. About Tab

    func testCapture10_AboutTab() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo"]
        app.launch()
        defer { app.terminate() }

        XCTAssertTrue(app.buttons["dashboard.settingsMenu"].waitForExistence(timeout: 8))
        openFleetAbout(in: app)
        saveScreenshot("46_about_page_top", app: app)

        app.swipeUp()
        saveScreenshot("47_about_page_bottom", app: app)
    }

    // MARK: - 11. Light Appearance Coverage for Key Views

    func testCapture11_LightAppearanceKeyViews() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo", "--ui-test-light-appearance"]
        app.launch()
        defer { app.terminate() }

        XCTAssertTrue(app.navigationBars["Hash Fleet"].waitForExistence(timeout: 8))
        saveScreenshot("48_light_dashboard_demo", app: app)

        // Settings tab in light mode
        openFleetSettings(in: app)
        saveScreenshot("49_light_settings_tab", app: app)

        // About tab in light mode
        returnToFleet(in: app)
        openFleetAbout(in: app)
        saveScreenshot("50_light_about_tab", app: app)
    }
}
