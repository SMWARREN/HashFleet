import XCTest

extension FleetPageCaptureUITests {
    func testCurrentAddMinerValidationInBothAppearances() throws {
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
            let open = app.buttons["dashboard.connectFirstMiner"]
            XCTAssertTrue(open.waitForExistence(timeout: 10))
            open.tap()

            let field = app.textFields["addMiner.address"]
            reveal(field, in: app)
            field.tap()
            let invalidAddress = "http://\(address)/admin"
            let initialRequests = server.journal.count
            field.typeText(invalidAddress + "\n")

            let error = app.descendants(matching: .any)["addMiner.validationError"].firstMatch
            let add = app.buttons["addMiner.save"]
            let cancel = app.buttons["addMiner.dismiss"]
            XCTAssertTrue(error.waitForExistence(timeout: 5))
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
            XCTAssertEqual(field.value as? String, invalidAddress)
            XCTAssertTrue(error.label.contains("Unable to add miner") && error.label.contains("Paths, credentials"))
            XCTAssertEqual(server.journal.count, initialRequests)
            for element in [field, error, add, cancel] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertGreaterThanOrEqual(add.frame.height.rounded(), 44)
            saveScreenshot("151-iphone-add-miner-validation-\(appearance)", app: app)

            if appearance == "light" {
                field.tap()
                field.typeKey("a", modifierFlags: .command)
                field.typeText(address)
                XCTAssertEqual(field.value as? String, address)
                XCTAssertTrue(error.waitForNonExistence(timeout: 5))
                field.typeText("\n")
                XCTAssertTrue(cancel.waitForNonExistence(timeout: 6))
                let newMiner = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'dashboard.miner.'")).firstMatch
                XCTAssertTrue(newMiner.waitForExistence(timeout: 8))
            } else {
                cancel.tap()
                XCTAssertTrue(open.waitForExistence(timeout: 5))
            }
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentMinerCachedReconnectInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            server.setInfoResponse(status: 200, json: toolsFixtureInfo)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion",
                                   "--ui-test-dashboard-essentials"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            let miner = minerCard(named: "Loopback review fixture", in: app)
            let hashrate = app.descendants(matching: .any)["detail.previewHashrate"].firstMatch

            app.launch()
            XCTAssertTrue(miner.waitForExistence(timeout: 8))
            reveal(miner, in: app)
            miner.tap()
            XCTAssertTrue(hashrate.waitForExistence(timeout: 8))
            XCTAssertEqual(hashrate.value as? String, "1.23 TH/s")
            app.terminate()

            server.holdNextInfoRead()
            app.launchArguments.append("--ui-test-preserve-storage")
            app.launch()
            XCTAssertTrue(miner.waitForExistence(timeout: 8))
            reveal(miner, in: app)
            miner.tap()

            let notice = app.descendants(matching: .any)["miner.offlineReadOnly"].firstMatch
            XCTAssertTrue(notice.waitForExistence(timeout: 5))
            for wording in ["Reconnecting · read only", "Last known settings · last seen",
                            "Reconnect and refresh before changing settings. Cached readings are not live.",
                            "Passwords and wallet credentials are not stored in the cache."] {
                XCTAssertTrue(notice.label.contains(wording), notice.label)
            }
            XCTAssertEqual(hashrate.label, "LAST KNOWN HASHRATE")
            XCTAssertEqual(hashrate.value as? String, "1.23 TH/s")
            XCTAssertTrue(app.buttons["detail.statusDisclosure"].label.contains("Reconnecting"))
            XCTAssertTrue(app.frame.contains(notice.frame) && app.frame.contains(hashrate.frame))
            XCTAssertLessThanOrEqual(notice.frame.maxY, hashrate.frame.minY)
            XCTAssertFalse(app.buttons["detail.previewControls.cooling"].exists)
            saveScreenshot("202-iphone-miner-cached-reconnect-\(appearance)", app: app)

            let updated = toolsFixtureInfo.replacingOccurrences(of: "1234", with: "1876")
            XCTAssertTrue(server.finishInfoRead(status: 200, json: updated))
            XCTAssertTrue(notice.waitForNonExistence(timeout: 8))
            XCTAssertEqual(hashrate.value as? String, "1.88 TH/s")
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentMinerCachedOfflineInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            server.setInfoResponse(status: 200, json: toolsFixtureInfo)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion",
                                   "--ui-test-dashboard-essentials"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }

            let miner = minerCard(named: "Loopback review fixture", in: app)
            let hashrate = app.descendants(matching: .any)["detail.previewHashrate"].firstMatch
            app.launch()
            XCTAssertTrue(miner.waitForExistence(timeout: 8))
            reveal(miner, in: app)
            miner.tap()
            XCTAssertTrue(hashrate.waitForExistence(timeout: 8))
            XCTAssertEqual(hashrate.value as? String, "1.23 TH/s")
            app.terminate()

            server.setInfoResponse(status: 503, json: #"{"error":"Offline fixture"}"#)
            app.launchArguments.append("--ui-test-preserve-storage")
            app.launch()
            XCTAssertTrue(miner.waitForExistence(timeout: 8))
            reveal(miner, in: app)
            miner.tap()

            let notice = app.descendants(matching: .any)["miner.offlineReadOnly"].firstMatch
            let status = app.buttons["detail.statusDisclosure"]
            let offline = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in
                    notice.exists && notice.label.contains("Offline or stale · read only")
                        && status.exists && status.label.contains("Offline")
                }, object: nil
            )
            XCTAssertEqual(XCTWaiter.wait(for: [offline], timeout: 8), .completed)
            for wording in ["Last known settings · last seen",
                            "Reconnect and refresh before changing settings. Cached readings are not live.",
                            "Passwords and wallet credentials are not stored in the cache."] {
                XCTAssertTrue(notice.label.contains(wording), notice.label)
            }
            XCTAssertEqual(hashrate.label, "LAST KNOWN HASHRATE")
            XCTAssertEqual(hashrate.value as? String, "1.23 TH/s")
            XCTAssertTrue(app.frame.contains(notice.frame) && app.frame.contains(hashrate.frame))
            XCTAssertLessThanOrEqual(notice.frame.maxY, hashrate.frame.minY)
            XCTAssertFalse(app.buttons["detail.previewControls.cooling"].exists)
            saveScreenshot("203-iphone-miner-cached-offline-\(appearance)", app: app)

            status.tap()
            let error = app.descendants(matching: .any)["detail.telemetryError"].firstMatch
            XCTAssertTrue(error.waitForExistence(timeout: 5))
            XCTAssertTrue(error.label.contains("HTTP 503"), error.label)
            status.tap()

            let updated = toolsFixtureInfo.replacingOccurrences(of: "1234", with: "1876")
            server.setInfoResponse(status: 200, json: updated)
            app.buttons["detail.refresh"].tap()
            XCTAssertTrue(notice.waitForNonExistence(timeout: 8))
            XCTAssertEqual(hashrate.value as? String, "1.88 TH/s")
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentMinerHTTPFallbackInBothAppearances() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            server.setLiveConsoleStreamsEnabled(false)
            server.setInfoResponse(status: 200, json: toolsFixtureInfo)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-reduce-motion", "--ui-test-dashboard-essentials"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let miner = minerCard(named: "Loopback review fixture", in: app)
            XCTAssertTrue(miner.waitForExistence(timeout: 8))
            reveal(miner, in: app)
            miner.tap()

            let notice = app.descendants(matching: .any)["detail.liveError"].firstMatch
            let hashrate = app.descendants(matching: .any)["detail.previewHashrate"].firstMatch
            XCTAssertTrue(notice.waitForExistence(timeout: 10))
            XCTAssertEqual(notice.label, "Live monitoring unavailable · using HTTP refresh")
            XCTAssertEqual(hashrate.label, "LATEST HASHRATE")
            XCTAssertEqual(hashrate.value as? String, "1.23 TH/s")
            XCTAssertTrue(app.frame.contains(notice.frame) && app.frame.contains(hashrate.frame))
            XCTAssertLessThanOrEqual(notice.frame.maxY, hashrate.frame.minY)
            XCTAssertFalse(app.descendants(matching: .any)["miner.offlineReadOnly"].firstMatch.exists)
            XCTAssertTrue(server.journal.contains { $0.path == "/api/ws/live" })
            saveScreenshot("204-iphone-miner-http-fallback-\(appearance)", app: app)

            let updated = toolsFixtureInfo.replacingOccurrences(of: "1234", with: "1876")
            server.setInfoResponse(status: 200, json: updated)
            app.buttons["detail.refresh"].tap()
            let newHTTPReading = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in hashrate.value as? String == "1.88 TH/s" }, object: nil
            )
            XCTAssertEqual(XCTWaiter.wait(for: [newHTTPReading], timeout: 8), .completed)
            XCTAssertTrue(notice.waitForExistence(timeout: 5))

            server.setLiveConsoleStreamsEnabled(true)
            let streamResumed = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in
                    hashrate.label == "LIVE HASHRATE" && hashrate.value as? String == "1.23 TH/s" && !notice.exists
                }, object: nil
            )
            XCTAssertEqual(XCTWaiter.wait(for: [streamResumed], timeout: 20), .completed)
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentMinerStaleReadingsInBothAppearances() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        defer { app.terminate(); server.stop() }

        app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                               "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion",
                               "--ui-test-dashboard-essentials", "--ui-test-light-appearance"]
        app.launch()
        let miner = minerCard(named: "Loopback review fixture", in: app)
        XCTAssertTrue(miner.waitForExistence(timeout: 8))
        reveal(miner, in: app)
        miner.tap()

        let status = app.buttons["detail.statusDisclosure"]
        let hashrate = app.descendants(matching: .any)["detail.previewHashrate"].firstMatch
        XCTAssertTrue(hashrate.waitForExistence(timeout: 8))
        XCTAssertTrue(status.label.contains("Connected"), status.label)
        let stale = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "Readings may be stale"),
            object: status
        )
        // Verify the real clock transition while automatic polling is disabled for this fixture.
        XCTAssertEqual(XCTWaiter.wait(for: [stale], timeout: 135), .completed)

        for appearance in ["light", "dark"] {
            if appearance == "dark" {
                returnToFleet(in: app)
                setDashboardAppearance("Dark", in: app)
                XCTAssertEqual(dashboardSettingsMenu(in: app).value as? String, "Dark")
                reveal(miner, in: app)
                miner.tap()
                XCTAssertTrue(status.waitForExistence(timeout: 5))
            }
            XCTAssertTrue(status.label.contains("Readings may be stale"), status.label)
            XCTAssertTrue(status.label.contains("Updated 2 min ago"), status.label)
            XCTAssertEqual(hashrate.label, "LATEST HASHRATE")
            XCTAssertEqual(hashrate.value as? String, "1.23 TH/s")
            XCTAssertTrue(app.frame.contains(status.frame) && app.frame.contains(hashrate.frame))
            XCTAssertLessThanOrEqual(status.frame.maxY, hashrate.frame.minY)
            XCTAssertEqual(status.value as? String, "Collapsed")
            saveScreenshot("205-iphone-miner-stale-readings-\(appearance)", app: app)
        }

        status.tap()
        XCTAssertTrue(app.descendants(matching: .any)["detail.address"].firstMatch.waitForExistence(timeout: 5))
        status.tap()

        // A successful read of identical data advances the observation timestamp.
        app.buttons["detail.refresh"].tap()
        let refreshed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "Connected"), object: status
        )
        XCTAssertEqual(XCTWaiter.wait(for: [refreshed], timeout: 8), .completed)
        XCTAssertEqual(hashrate.value as? String, "1.23 TH/s")
        XCTAssertTrue(server.writes.isEmpty)
    }

    func testCurrentMinerPausedStateInBothAppearances() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        var info = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(toolsFixtureInfo.utf8)) as? [String: Any])
        info["miningPaused"] = true
        info["hashRate"] = 0
        let pausedInfo = (String(bytes: try JSONSerialization.data(withJSONObject: info), encoding: .utf8) ?? "")
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            server.setInfoResponse(status: 200, json: pausedInfo)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion",
                                   "--ui-test-dashboard-essentials"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let miner = minerCard(named: "Loopback review fixture", in: app)
            XCTAssertTrue(miner.waitForExistence(timeout: 8))
            reveal(miner, in: app)
            miner.tap()

            let status = app.buttons["detail.statusDisclosure"]
            let hashrate = app.descendants(matching: .any)["detail.previewHashrate"].firstMatch
            XCTAssertTrue(hashrate.waitForExistence(timeout: 8))
            XCTAssertTrue(status.label.contains("Mining paused"), status.label)
            XCTAssertTrue(status.label.contains("Mining is paused by the miner. Hashes and shares are currently suspended."),
                          status.label)
            XCTAssertTrue(status.label.contains("Updated"), status.label)
            XCTAssertEqual(status.value as? String, "Collapsed")
            XCTAssertEqual(hashrate.label, "LATEST HASHRATE")
            XCTAssertEqual(hashrate.value as? String, "0 GH/s")
            XCTAssertTrue(app.frame.contains(status.frame) && app.frame.contains(hashrate.frame))
            XCTAssertLessThanOrEqual(status.frame.maxY, hashrate.frame.minY)
            XCTAssertFalse(app.descendants(matching: .any)["detail.reportedFaults"].firstMatch.exists)
            saveScreenshot("206-iphone-miner-mining-paused-\(appearance)", app: app)

            status.tap()
            XCTAssertTrue(app.descendants(matching: .any)["detail.address"].firstMatch.waitForExistence(timeout: 5))
            status.tap()

            server.setInfoResponse(status: 200, json: toolsFixtureInfo)
            app.buttons["detail.refresh"].tap()
            let active = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label CONTAINS %@", "Connected"), object: status
            )
            XCTAssertEqual(XCTWaiter.wait(for: [active], timeout: 8), .completed)
            XCTAssertEqual(hashrate.value as? String, "1.23 TH/s")
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentMinerHashrateNotReportedInBothAppearances() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        var info = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(toolsFixtureInfo.utf8)) as? [String: Any])
        info.removeValue(forKey: "hashRate")
        info["temp"] = 53
        let partialInfo = (String(bytes: try JSONSerialization.data(withJSONObject: info), encoding: .utf8) ?? "")
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            server.setInfoResponse(status: 200, json: toolsFixtureInfo)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion",
                                   "--ui-test-dashboard-essentials"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)

            let all = app.descendants(matching: .any)
            let hashrate = all["detail.previewHashrate"].firstMatch
            let history = all["detail.retainedHistoryAverage"].firstMatch
            let temperature = all["detail.hero.temperature"].firstMatch
            let rateIs = { (value: String) in
                XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: hashrate)
            }
            XCTAssertEqual(XCTWaiter.wait(for: [rateIs("1.23 TH/s")], timeout: 8), .completed)
            server.setInfoResponse(status: 200, json: toolsFixtureInfo.replacingOccurrences(of: "1234", with: "1250"))
            app.buttons["detail.refresh"].tap()
            XCTAssertEqual(XCTWaiter.wait(for: [rateIs("1.25 TH/s")], timeout: 8), .completed)

            server.setInfoResponse(status: 200, json: partialInfo)
            app.buttons["detail.refresh"].tap()
            XCTAssertEqual(XCTWaiter.wait(for: [rateIs("Not reported")], timeout: 8), .completed)
            XCTAssertEqual(hashrate.label, "LATEST HASHRATE")
            XCTAssertEqual(temperature.value as? String, "53 degrees Celsius")
            XCTAssertEqual(all["detail.hero.power"].firstMatch.value as? String, "19.5 watts")
            XCTAssertEqual(history.label, "Retained history average: 1.24 TH/s · 2 readings")
            XCTAssertTrue(app.buttons["detail.statusDisclosure"].label.contains("Connected"))
            XCTAssertFalse(all["detail.unavailable.title"].firstMatch.exists)
            for element in [hashrate, temperature, history] {
                XCTAssertTrue(app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertLessThanOrEqual(history.frame.maxY, all["detail.historyMetric"].firstMatch.frame.minY)
            saveScreenshot("207-iphone-miner-hashrate-not-reported-\(appearance)", app: app)

            server.setInfoResponse(status: 200, json: toolsFixtureInfo.replacingOccurrences(of: "1234", with: "0"))
            app.buttons["detail.refresh"].tap()
            XCTAssertEqual(XCTWaiter.wait(for: [rateIs("0 GH/s")], timeout: 8), .completed)
            XCTAssertFalse(history.exists)
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentMinerDetailFirmwareNoticeInBothAppearances() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            server.setInfoResponse(status: 200, json: toolsFixtureInfo)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion",
                                   "--ui-test-loopback-firmware-notice", "--ui-test-dashboard-essentials"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)

            let disclosure = app.buttons["detail.firmwareDisclosure"]
            let all = app.descendants(matching: .any)
            let rate = all["detail.previewHashrate"].firstMatch
            let release = all["detail.firmwareRelease.v2.14.0"].firstMatch
            let dismiss = app.buttons["detail.firmwareUpdates.dismiss"]
            let installed = all.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@",
                                                     "Installed", "v2.13.0")).firstMatch
            let available = all.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@",
                                                     "Available", "v2.14.0")).firstMatch

            XCTAssertTrue(disclosure.waitForExistence(timeout: 8))
            XCTAssertEqual(disclosure.label, "Firmware update · v2.14.0")
            XCTAssertEqual(disclosure.value as? String, "Collapsed")
            XCTAssertEqual(rate.value as? String, "1.23 TH/s")
            XCTAssertTrue(app.frame.contains(disclosure.frame) && app.frame.contains(rate.frame))
            XCTAssertFalse(release.exists)
            saveScreenshot("208-iphone-miner-detail-firmware-\(appearance)", app: app)

            disclosure.tap()
            XCTAssertEqual(disclosure.value as? String, "Expanded")
            XCTAssertTrue(release.waitForExistence(timeout: 5))
            XCTAssertTrue(release.label.contains("View release"), release.label)
            XCTAssertEqual(dismiss.label, "Dismiss this update")
            for element in [installed, available, release, dismiss, rate] {
                XCTAssertTrue(element.exists && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertGreaterThanOrEqual(dismiss.frame.height, 44)
            XCTAssertLessThanOrEqual(dismiss.frame.maxY, rate.frame.minY)
            saveScreenshot("208-iphone-miner-detail-firmware-expanded-\(appearance)", app: app)

            disclosure.tap()
            XCTAssertTrue(release.waitForNonExistence(timeout: 5))
            disclosure.tap()
            if appearance == "light" {
                dismiss.tap()
            } else {
                server.setInfoResponse(status: 200, json: toolsFixtureInfo.replacingOccurrences(of: "v2.13.0", with: "v2.14.0"))
                app.buttons["detail.refresh"].tap()
            }
            XCTAssertTrue(disclosure.waitForNonExistence(timeout: 8))
            XCTAssertTrue(rate.exists)
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentMinerReadingsLoadingInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            server.setInfoResponse(status: 200, json: toolsFixtureInfo)
            server.holdNextInfoRead()
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion",
                                   "--ui-test-dashboard-essentials"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let miner = minerCard(named: "Loopback review fixture", in: app)
            XCTAssertTrue(miner.waitForExistence(timeout: 8))
            reveal(miner, in: app)
            miner.tap()

            let loading = app.descendants(matching: .any)["detail.loading"].firstMatch
            let hashrate = app.descendants(matching: .any)["detail.previewHashrate"].firstMatch
            XCTAssertTrue(loading.waitForExistence(timeout: 5))
            for wording in ["Loading miner readings…", "Hold tight. I'm fetching this miner's readings.",
                            "Loading hashrate", "Loading shares and uptime"] {
                XCTAssertTrue(loading.label.contains(wording), loading.label)
            }
            XCTAssertTrue(app.frame.contains(loading.frame))
            XCTAssertFalse(hashrate.exists)
            saveScreenshot("201-iphone-miner-loading-\(appearance)", app: app)

            XCTAssertTrue(server.finishInfoRead(status: 200, json: toolsFixtureInfo))
            XCTAssertTrue(loading.waitForNonExistence(timeout: 8))
            XCTAssertTrue(hashrate.waitForExistence(timeout: 8))
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }
}
