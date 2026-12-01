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
        let pausedInfo = String(decoding: try JSONSerialization.data(withJSONObject: info), as: UTF8.self)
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
        let partialInfo = String(decoding: try JSONSerialization.data(withJSONObject: info), as: UTF8.self)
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
                if denied { app.launchArguments.append("--ui-test-local-network-denied") }
                else { app.launchArguments.append("--ui-test-local-network-approval") }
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

    func testCurrentHistoryOptionsInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo",
                                   "--preview-number-first", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let trigger = app.buttons["dashboard.historyDisplay"].firstMatch
            reveal(trigger, in: app)
            XCTAssertTrue(trigger.isHittable)
            trigger.tap()
            let title = app.staticTexts["historyOptions.title"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertTrue(app.frame.contains(title.frame))

            let fleet = app.buttons["historyOptions.chartView.fleet"]
            let miners = app.buttons["historyOptions.chartView.miners"]
            let weekly = app.buttons["dashboard.historyRange.weekly"]
            let monthly = app.buttons["dashboard.historyRange.monthly"]
            let yearly = app.buttons["dashboard.historyRange.yearly"]
            let close = app.buttons["historyOptions.close"]
            XCTAssertTrue(fleet.isSelected)
            for control in [close, fleet, miners, weekly, monthly, yearly] {
                XCTAssertTrue(control.isHittable)
                XCTAssertTrue(app.frame.contains(control.frame))
                XCTAssertGreaterThanOrEqual(control.frame.height, 44)
            }
            saveScreenshot("124-iphone-history-options-\(appearance)", app: app)

            miners.tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5))
            XCTAssertEqual(trigger.value as? String, "Individual miners")
            trigger.tap()
            XCTAssertTrue(weekly.waitForExistence(timeout: 5))
            weekly.tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5))
            XCTAssertTrue((trigger.value as? String ?? "").contains("Last 7 days"))
            trigger.tap()
            XCTAssertTrue(weekly.waitForExistence(timeout: 5))
            XCTAssertTrue(weekly.isSelected && miners.isSelected)
            close.tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5))
            XCTAssertTrue((trigger.value as? String ?? "").contains("Last 7 days"))
            app.terminate()
        }
    }

    func testCurrentEmptyHashrateTrendInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            let options = app.buttons["dashboard.historyDisplay"].firstMatch
            let chart = app.descendants(matching: .any)["dashboard.historyChart"].firstMatch
            reveal(options, in: app)
            XCTAssertTrue(chart.waitForExistence(timeout: 5))
            app.chooseSavedHistoryWindow("weekly")

            let title = app.staticTexts["dashboard.historyEmpty.title"]
            let guidance = app.staticTexts["dashboard.historyEmpty.guidance"]
            let recent = app.buttons["dashboard.historyEmpty.recent"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(title.label, "No readings in this time window yet.")
            XCTAssertTrue(guidance.label.contains("telemetry saved on this device"))
            XCTAssertTrue((options.value as? String ?? "").contains("Last 7 days"))
            XCTAssertFalse(chart.exists)
            reveal(recent, in: app)
            for element in [title, guidance, recent] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertGreaterThanOrEqual(recent.frame.height.rounded(), 44)
            saveScreenshot("161-iphone-hashrate-trend-empty-\(appearance)", app: app)

            recent.tap()
            XCTAssertTrue(chart.waitForExistence(timeout: 5))
            XCTAssertFalse(title.exists)
            app.terminate()
        }
    }

    func testCurrentEmptyMinerSensorHistoryInBothAppearances() {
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
            let picker = app.buttons["detail.historyMetric"]
            let chart = app.descendants(matching: .any)["dashboard.historyChart"].firstMatch
            let title = app.staticTexts["detail.sensorHistoryEmpty.title"]
            let guidance = app.staticTexts["detail.sensorHistoryEmpty.guidance"]
            let hashrate = app.buttons["detail.sensorHistoryEmpty.hashrate"]
            XCTAssertTrue(chart.waitForExistence(timeout: 5))

            for metric in ["temperature", "power"] {
                reveal(picker, in: app)
                picker.tap()
                let option = app.descendants(matching: .any)["detail.historyMetric.\(metric)"].firstMatch
                XCTAssertTrue(option.waitForExistence(timeout: 5))
                option.tap()

                XCTAssertTrue(title.waitForExistence(timeout: 5))
                XCTAssertEqual(title.label, "No saved \(metric) readings")
                XCTAssertTrue(guidance.label.contains("Sample miners"))
                XCTAssertEqual(picker.value as? String, metric.capitalized)
                XCTAssertFalse(chart.exists)
                XCTAssertFalse(app.descendants(matching: .any)["detail.sensorHistoryChart"].exists)
                reveal(hashrate, in: app)
                for element in [title, guidance, hashrate] {
                    XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
                }
                XCTAssertGreaterThanOrEqual(hashrate.frame.height.rounded(), 44)
                saveScreenshot("163-iphone-miner-sensor-history-empty-\(metric)-\(appearance)", app: app)

                hashrate.tap()
                XCTAssertTrue(chart.waitForExistence(timeout: 5))
                XCTAssertEqual(picker.value as? String, "Hashrate")
                XCTAssertFalse(title.exists)
            }
            app.terminate()
        }
    }

    func testCurrentRenameMinerInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            server.setInfoResponse(status: 200, json: toolsFixtureInfo)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let name = openRenameSheet(app)
            let cancel = app.buttons["minerRename.cancel"]
            let save = app.buttons["minerRename.save"]
            XCTAssertEqual(name.value as? String, "Loopback review fixture")
            let title = app.staticTexts["minerRename.title"]
            let help = app.staticTexts["minerRename.help"]
            XCTAssertTrue(title.exists && help.exists)
            XCTAssertTrue(app.frame.contains(title.frame) && app.frame.contains(help.frame))
            XCTAssertLessThan(help.frame.maxY, save.frame.minY)
            XCTAssertTrue(name.isHittable && cancel.isHittable && save.isHittable)
            XCTAssertFalse(app.keyboards.firstMatch.exists)
            saveScreenshot("123-iphone-rename-miner-\(appearance)", app: app)
            cancel.tap()
            XCTAssertTrue(save.waitForNonExistence(timeout: 5))

            if appearance == "dark" {
                server.setInfoResponse(status: 503, json: #"{"error":"Offline fixture"}"#)
                app.buttons["detail.refresh"].tap()
                let status = app.buttons["detail.statusDisclosure"]
                let offline = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS[c] 'offline'"), object: status)
                XCTAssertEqual(XCTWaiter.wait(for: [offline], timeout: 8), .completed)

                _ = openRenameSheet(app)
                replaceRenameDraft(String(repeating: "A", count: 65), in: name)
                name.typeText("\n")
                let error = app.descendants(matching: .any)["minerRename.error"].firstMatch
                XCTAssertTrue(error.waitForExistence(timeout: 5))
                XCTAssertTrue(save.exists)
                cancel.tap()
                XCTAssertTrue(save.waitForNonExistence(timeout: 5))

                _ = openRenameSheet(app)
                XCTAssertEqual(name.value as? String, "Loopback review fixture")
                replaceRenameDraft("Desk Gamma", in: name)
                name.typeText("\n")
                XCTAssertTrue(save.waitForNonExistence(timeout: 5))
                app.terminate()
                app.launchArguments.append("--ui-test-preserve-storage")
                app.launch()
                let renamed = minerCard(named: "Desk Gamma", in: app)
                XCTAssertTrue(renamed.waitForExistence(timeout: 10))
            }
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    private func openRenameSheet(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["detail.manageMiner"].tap()
        app.buttons["detail.rename.menu"].firstMatch.tap()
        let name = app.textFields["minerRename.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        return name
    }

    private func replaceRenameDraft(_ draft: String, in name: XCUIElement) {
        name.tap()
        name.typeKey("a", modifierFlags: .command)
        name.typeText(draft)
        XCTAssertEqual(name.value as? String, draft)
    }

    func testCurrentDashboardMinerActionsInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let first = try LoopbackMinerServer()
        let second = try LoopbackMinerServer()
        let firstPort = try XCTUnwrap(try first.start().split(separator: ":").last)
        let secondPort = try XCTUnwrap(try second.start().split(separator: ":").last)
        first.setInfoResponse(status: 200, json: toolsFixtureInfo)
        second.setInfoResponse(status: 200, json: toolsFixtureInfo
            .replacingOccurrences(of: "workshop-gamma", with: "workshop-delta")
            .replacingOccurrences(of: "02:00:00:00:00:01", with: "02:00:00:00:00:02"))
        let app = XCUIApplication()
        defer { app.terminate(); first.stop(); second.stop() }

        let trigger = app.buttons["dashboard.minerActions"]
        let sheet = app.scrollViews["minerActions.sheet"]
        let expand = sheet.buttons["minerActions.expand"]
        let collapse = sheet.buttons["minerActions.collapse"]
        let review = sheet.buttons["dashboard.minersDeleteAll"]
        let close = sheet.buttons["minerActions.close"]

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(firstPort)",
                                   "--ui-test-loopback-review-port=\(secondPort)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            if appearance == "dark" { app.launchArguments.append("--ui-test-dashboard-essentials") }
            app.launch()

            reveal(trigger, in: app)
            trigger.tap()
            XCTAssertTrue(sheet.waitForExistence(timeout: 5))
            let title = sheet.staticTexts["minerActions.title"]
            let count = sheet.staticTexts["2 miner cards"]
            XCTAssertEqual(title.label, "Miner actions")
            let sheetReady = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                close.isHittable && close.frame.height >= 44 && sheet.frame.contains(close.frame)
            }, object: nil)
            wait(for: [sheetReady], timeout: 5)
            for element in [title, count, expand, collapse, review, close] {
                XCTAssertTrue(element.isHittable && sheet.frame.contains(element.frame), element.identifier)
            }
            for action in [expand, collapse, review, close] {
                XCTAssertGreaterThanOrEqual(action.frame.height.rounded(), 44, action.identifier)
            }
            saveScreenshot("193-iphone-dashboard-miner-actions-\(appearance)", app: app)

            close.tap()
            XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
            let compactFirst = app.buttons["Expand Bench Miner 1 card"]
            XCTAssertTrue(compactFirst.exists)

            trigger.tap()
            XCTAssertTrue(expand.waitForExistence(timeout: 5))
            expand.tap()
            XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.buttons["Collapse Bench Miner 1 card"].waitForExistence(timeout: 5))
            let expandedSecond = app.buttons["Collapse Bench Miner 2 card"]
            reveal(expandedSecond, in: app)
            XCTAssertTrue(expandedSecond.exists)

            reveal(trigger, in: app, towardTop: true)
            trigger.tap()
            XCTAssertTrue(collapse.waitForExistence(timeout: 5))
            collapse.tap()
            XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
            XCTAssertTrue(compactFirst.waitForExistence(timeout: 5))
            let compactSecond = app.buttons["Expand Bench Miner 2 card"]
            reveal(compactSecond, in: app)
            XCTAssertTrue(compactSecond.exists)

            reveal(trigger, in: app, towardTop: true)
            trigger.tap()
            XCTAssertTrue(review.waitForExistence(timeout: 5))
            review.tap()
            let keep = app.buttons["fleetDeleteAll.keep"]
            XCTAssertTrue(keep.waitForExistence(timeout: 5))
            XCTAssertFalse(sheet.exists)
            XCTAssertEqual(app.staticTexts["fleetDeleteAll.count"].label, "2 saved miners")
            keep.tap()
            XCTAssertTrue(keep.waitForNonExistence(timeout: 5))
            XCTAssertTrue(minerCard(named: "Bench Miner 1", in: app).exists)
            XCTAssertTrue(minerCard(named: "Bench Miner 2", in: app).exists)
            XCTAssertTrue(first.writes.isEmpty && second.writes.isEmpty)
            app.terminate()
        }

        app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion"]
        app.launch()
        reveal(trigger, in: app)
        trigger.tap()
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        XCTAssertTrue(sheet.staticTexts["3 sample miners"].exists)
        XCTAssertFalse(review.exists)
        close.tap()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
    }

    func testCurrentDeleteAllMinersConfirmationInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let first = try LoopbackMinerServer()
        let second = try LoopbackMinerServer()
        let firstPort = try XCTUnwrap(try first.start().split(separator: ":").last)
        let secondPort = try XCTUnwrap(try second.start().split(separator: ":").last)
        first.setInfoResponse(status: 200, json: toolsFixtureInfo)
        second.setInfoResponse(status: 200, json: toolsFixtureInfo
            .replacingOccurrences(of: "workshop-gamma", with: "workshop-delta")
            .replacingOccurrences(of: "02:00:00:00:00:01", with: "02:00:00:00:00:02"))
        let app = XCUIApplication()
        defer { app.terminate(); first.stop(); second.stop() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(firstPort)",
                                   "--ui-test-loopback-review-port=\(secondPort)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            let firstMiner = minerCard(named: "Bench Miner 1", in: app)
            let secondMiner = minerCard(named: "Bench Miner 2", in: app)
            XCTAssertTrue(firstMiner.waitForExistence(timeout: 10))
            XCTAssertTrue(secondMiner.exists)

            app.buttons["dashboard.settingsMenu"].tap()
            app.buttons["dashboard.deleteAllMiners"].firstMatch.tap()
            let keep = app.buttons["fleetDeleteAll.keep"]
            let delete = app.buttons["fleetDeleteAll.confirm"]
            XCTAssertTrue(keep.waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["fleetDeleteAll.count"].label, "2 saved miners")
            for id in ["title", "impact", "hardware"] {
                let text = app.staticTexts["fleetDeleteAll.\(id)"]
                XCTAssertTrue(text.exists)
                XCTAssertTrue(app.frame.contains(text.frame))
                XCTAssertLessThan(text.frame.maxY, keep.frame.minY)
            }
            XCTAssertTrue(keep.isHittable)
            XCTAssertTrue(delete.isHittable)
            saveScreenshot("121-iphone-delete-all-miners-\(appearance)", app: app)
            keep.tap()
            XCTAssertTrue(keep.waitForNonExistence(timeout: 5))
            XCTAssertTrue(firstMiner.exists)
            XCTAssertTrue(secondMiner.exists)

            if appearance == "dark" {
                app.buttons["dashboard.headerLogoButton"].tap()
                XCTAssertTrue(app.navigationBars["Fleet Menu"].waitForExistence(timeout: 5))
                let actions = app.buttons["sidebar.minerActions"]
                reveal(actions, in: app)
                actions.tap()
                app.buttons["sidebar.deleteAllMiners"].firstMatch.tap()
                XCTAssertTrue(delete.waitForExistence(timeout: 5))
                XCTAssertTrue(delete.isHittable)
                delete.tap()
                XCTAssertTrue(delete.waitForNonExistence(timeout: 5))
                XCTAssertTrue(app.buttons["dashboard.addMiner"].waitForExistence(timeout: 5))
                XCTAssertFalse(firstMiner.exists)
                XCTAssertFalse(secondMiner.exists)
                app.terminate()
                app.launchArguments.append("--ui-test-preserve-storage")
                app.launch()
                XCTAssertTrue(app.buttons["dashboard.addMiner"].waitForExistence(timeout: 5))
                XCTAssertFalse(firstMiner.exists)
                XCTAssertFalse(secondMiner.exists)
            }
            XCTAssertTrue(first.writes.isEmpty && second.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentRemoveMinerConfirmationInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            let card = minerCard(named: "Loopback review fixture", in: app)
            XCTAssertTrue(card.waitForExistence(timeout: 10))
            reveal(card, in: app)
            card.press(forDuration: 1)
            app.buttons["dashboard.removeMiner.menu"].firstMatch.tap()
            let keep = app.buttons["minerRemoval.keep"]
            XCTAssertTrue(keep.waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["minerRemoval.name"].label, "Loopback review fixture")
            keep.tap()
            XCTAssertTrue(keep.waitForNonExistence(timeout: 5))
            XCTAssertTrue(card.exists)

            openCurrentMiner(app)
            app.buttons["detail.manageMiner"].tap()
            app.buttons["detail.removeFromFleet.menu"].firstMatch.tap()
            let remove = app.buttons["minerRemoval.remove"]
            XCTAssertTrue(remove.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["minerRemoval.title"].exists)
            XCTAssertEqual(app.staticTexts["minerRemoval.address"].label, address)
            XCTAssertTrue(keep.isHittable)
            XCTAssertTrue(remove.isHittable)
            saveScreenshot("120-iphone-remove-miner-\(appearance)", app: app)
            if appearance == "dark" {
                remove.tap()
                XCTAssertTrue(remove.waitForNonExistence(timeout: 5))
                XCTAssertTrue(app.navigationBars["Hash Fleet"].waitForExistence(timeout: 5))
                XCTAssertFalse(card.exists)
                app.terminate()
                app.launchArguments.append("--ui-test-preserve-storage")
                app.launch()
                XCTAssertTrue(app.buttons["dashboard.addMiner"].waitForExistence(timeout: 5))
                XCTAssertFalse(card.exists)
            } else {
                keep.tap()
                XCTAssertTrue(keep.waitForNonExistence(timeout: 5))
                XCTAssertTrue(app.buttons["detail.manageMiner"].exists)
            }
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentRawAPIInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        var info = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(toolsFixtureInfo.utf8)) as? [String: Any])
        info["stratumPass"] = "sample-pool-password"
        info["network"] = [["WiFi_SSID": "sample-private-network"]]
        let fixture = try JSONSerialization.data(withJSONObject: info)
        server.setInfoResponse(status: 200, json: String(decoding: fixture, as: UTF8.self))
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let link = app.buttons["detail.rawAPI"]
            reveal(link, in: app)
            let infoReads = server.journal.count { $0.method == "GET" && $0.path == "/api/system/info" }
            link.tap()

            let source = app.staticTexts["detail.rawInfo.source"]
            XCTAssertTrue(source.waitForExistence(timeout: 5))
            XCTAssertEqual(source.label, "Last available readings")
            let json = app.descendants(matching: .any)["detail.previewRawInfo"].firstMatch
            XCTAssertTrue(json.exists)
            XCTAssertTrue(json.label.contains("\"hashRate\" : 1234"))
            XCTAssertEqual(json.label.components(separatedBy: "[redacted]").count - 1, 3)
            XCTAssertFalse(json.label.contains("sample-pool-password"))
            XCTAssertFalse(json.label.contains("sample-private-network"))
            XCTAssertFalse(json.label.contains("02:00:00:00:00:01"))
            XCTAssertFalse(app.buttons["endpoint.send"].exists)
            saveScreenshot("118-iphone-raw-api-\(appearance)", app: app)

            let copy = app.buttons["detail.rawInfo.copy"]
            XCTAssertTrue(copy.isHittable)
            copy.tap()
            XCTAssertEqual(copy.label, "Copied")
            XCTAssertEqual(server.journal.count { $0.method == "GET" && $0.path == "/api/system/info" }, infoReads)
            app.terminate()
        }
        XCTAssertTrue(server.writes.isEmpty)
    }

    func testCurrentMinerWebPageInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let outside = try LoopbackMinerServer()
        let address = try server.start()
        let outsideAddress = try outside.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        outside.enableWebPage()
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        server.setWebPage(minerWebFixture(externalAddress: outsideAddress))
        server.setWebPage("<!doctype html><h1>Miner readings</h1>", path: "/readings")
        let app = XCUIApplication()
        defer { app.terminate(); outside.stop(); server.stop() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let status = app.buttons["detail.statusDisclosure"]
            reveal(status, in: app)
            status.tap()
            let link = app.buttons["detail.address"]
            reveal(link, in: app)
            link.tap()

            let navigation = app.navigationBars["Miner web page"]
            XCTAssertTrue(navigation.waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["minerWeb.address"].label, "http://\(address)")
            let homepage = app.webViews.staticTexts["Workshop Gamma"]
            XCTAssertTrue(homepage.waitForExistence(timeout: 10))
            let reload = app.buttons["minerWeb.reload"]
            XCTAssertTrue(reload.isHittable)
            saveScreenshot("117-iphone-miner-web-\(appearance)", app: app)

            if appearance == "light" {
                app.webViews.links["Firmware reference"].tap()
                XCTAssertTrue(homepage.isHittable)
                app.webViews.links["View readings"].tap()
                XCTAssertTrue(app.webViews.staticTexts["Miner readings"].waitForExistence(timeout: 5))
                XCTAssertTrue(server.journal.contains { $0.method == "GET" && $0.path == "/readings" })
            }

            server.setWebPagesUnavailable(true)
            reload.tap()
            let retry = app.buttons["minerWeb.retry"]
            XCTAssertTrue(retry.waitForExistence(timeout: 10))
            XCTAssertFalse(homepage.isHittable)
            saveScreenshot("117-iphone-miner-web-unavailable-\(appearance)", app: app)

            server.setWebPagesUnavailable(false)
            retry.tap()
            XCTAssertTrue(homepage.waitForExistence(timeout: 10))
            XCTAssertFalse(retry.exists)
            let back = try XCTUnwrap(navigation.buttons.allElementsBoundByIndex.first)
            back.tap()
            XCTAssertTrue(status.waitForExistence(timeout: 5))
            XCTAssertEqual(status.value as? String, "Expanded")
            app.terminate()
        }
        XCTAssertTrue(outside.journal.isEmpty)
        XCTAssertTrue(server.writes.isEmpty)
    }

    private func minerWebFixture(externalAddress: String) -> String {
        """
        <!doctype html>
        <html lang="en">
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta name="color-scheme" content="light dark">
        <style>
          :root { color-scheme: light dark; --canvas: #f1f5f2; --surface: #ffffff; --ink: #182924;
                  --muted: #495e54; --line: #d6e0d9; --accent: #217052; --accent-fill: #d9f1e4; }
          @media (prefers-color-scheme: dark) {
            :root { --canvas: #0b1815; --surface: #142522; --ink: #ecf8ef;
                    --muted: #b0c9bc; --line: #304943; --accent: #8ee1b5; --accent-fill: #1d3b30; }
          }
          * { box-sizing: border-box; }
          body { margin: 0; background: var(--canvas); color: var(--ink);
                 font: 16px -apple-system, BlinkMacSystemFont, sans-serif; }
          main { max-width: 600px; margin: auto; padding: 22px 18px; }
          header { border-bottom: 1px solid var(--line); padding-bottom: 18px; margin-bottom: 20px; }
          h1 { margin: 0 0 6px; font-size: 29px; letter-spacing: -.02em; }
          p { margin: 0; color: var(--muted); }
          .status { display: inline-block; margin-top: 15px; border-radius: 999px; padding: 6px 10px;
                    color: var(--accent); background: var(--accent-fill); font-size: 13px; font-weight: 650; }
          h2 { margin: 0 0 12px; font-size: 18px; }
          .readings { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 9px; }
          .reading { padding: 13px; border: 1px solid var(--line); border-radius: 12px; background: var(--surface); }
          .reading p { font-size: 13px; margin-bottom: 6px; }
          .reading strong { font-size: 21px; font-variant-numeric: tabular-nums; }
          .links { display: flex; gap: 16px; flex-wrap: wrap; margin-top: 13px; }
          a { color: var(--accent); font-size: 14px; padding: 12px 0; font-weight: 650; }
        </style>
        <main>
          <header>
            <h1>Workshop Gamma</h1>
            <p>Sample firmware interface</p>
            <div class="status">Mining</div>
          </header>
          <section aria-label="Current readings">
            <h2>Current readings</h2>
            <div class="readings">
              <div class="reading"><p>Hashrate</p><strong>1.23 TH/s</strong></div>
              <div class="reading"><p>Chip temperature</p><strong>51 °C</strong></div>
              <div class="reading"><p>Power</p><strong>19.5 W</strong></div>
              <div class="reading"><p>Fan speed</p><strong>4,200 RPM</strong></div>
            </div>
            <div class="links">
              <a href="/readings">View readings</a>
              <a href="http://\(externalAddress)/">Firmware reference</a>
            </div>
          </section>
        </main>
        </html>
        """
    }

    func testCurrentFleetMenuInBothViewsAndAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            for mode in ["full", "essentials"] {
                app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion"]
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                if mode == "essentials" { app.launchArguments.append("--ui-test-dashboard-essentials") }
                app.launch()

                let openMenu = app.buttons["dashboard.headerLogoButton"]
                XCTAssertTrue(openMenu.waitForExistence(timeout: 8))
                openMenu.tap()
                let done = app.buttons["fleetMenu.done"]
                XCTAssertTrue(done.waitForExistence(timeout: 5))
                let footer = app.staticTexts["Demo Fleet"]
                XCTAssertTrue(footer.isHittable)
                let overview = app.buttons["sidebar.destination.overview"]
                XCTAssertTrue(overview.isHittable)
                let search = app.textFields["fleetMenu.search"]
                XCTAssertTrue(search.isHittable)
                let add = app.buttons["sidebar.addMiner"]
                XCTAssertTrue(add.isHittable)
                saveScreenshot("116-iphone-fleet-menu-\(mode)-\(appearance)", app: app)

                if mode == "full" && appearance == "light" {
                    search.tap()
                    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
                    search.typeText("Office")
                    XCTAssertTrue(app.buttons.matching(NSPredicate(
                        format: "identifier BEGINSWITH 'sidebar.destination.miner-' AND label CONTAINS 'Office Gamma'"
                    )).firstMatch.exists)
                    XCTAssertFalse(app.buttons.matching(NSPredicate(
                        format: "identifier BEGINSWITH 'sidebar.destination.miner-' AND label CONTAINS 'Little Supra'"
                    )).firstMatch.exists)
                    done.tap()
                    XCTAssertTrue(done.waitForNonExistence(timeout: 5))
                    openMenu.tap()
                    XCTAssertTrue(done.waitForExistence(timeout: 5))
                }

                let reports = app.buttons["sidebar.destination.reports"]
                if mode == "essentials" {
                    XCTAssertFalse(reports.exists)
                    let more = app.buttons["sidebar.moreTools"]
                    reveal(more, in: app)
                    more.tap()
                }
                let footerFrame = footer.frame
                reveal(reports, in: app)
                XCTAssertTrue(reports.isHittable)
                let support = app.buttons["sidebar.destination.support"]
                reveal(support, in: app)
                XCTAssertTrue(support.isHittable)
                XCTAssertEqual(footer.frame.minY, footerFrame.minY, accuracy: 1)
                saveScreenshot("116-iphone-fleet-menu-\(mode)-tools-\(appearance)", app: app)

                done.tap()
                XCTAssertTrue(done.waitForNonExistence(timeout: 5))
                if mode == "full" && appearance == "light" {
                    openMenu.tap()
                    XCTAssertTrue(add.waitForExistence(timeout: 5))
                    add.tap()
                    XCTAssertTrue(app.navigationBars["Add a miner"].waitForExistence(timeout: 5))
                    XCTAssertFalse(done.exists)
                }
                app.terminate()
            }
        }
    }

    func testCurrentCelebrationDetailsInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }
        let scenarios = [("block", "BLOCK FOUND"), ("all-time", "NEW HIGH SCORE"), ("session", "SESSION BEST")]

        for appearance in ["dark", "light"] {
            for (kind, title) in scenarios {
                app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo",
                                       "--ui-test-celebration=\(kind)", "--ui-test-reduce-motion"]
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                app.launch()
                let eyebrow = app.staticTexts["celebration.eyebrow"]
                XCTAssertTrue(eyebrow.waitForExistence(timeout: 8))
                XCTAssertEqual(eyebrow.label, title)
                XCTAssertTrue(app.descendants(matching: .any)["celebration.mascot"].firstMatch.exists)
                let value = app.descendants(matching: .any)["celebration.value"].firstMatch
                XCTAssertTrue(value.label.contains(kind == "block" ? "912,345" : "difficulty"), value.debugDescription)
                XCTAssertTrue(app.buttons["celebration.viewMiner"].isHittable)
                let dismiss = app.buttons["celebration.dismiss"]
                XCTAssertTrue(dismiss.isHittable)
                XCTAssertEqual(app.buttons["celebration.disableSessionAlerts"].exists, kind == "session")
                saveScreenshot("82-iphone-\(appearance)-\(kind)", app: app)
                dismiss.tap()
                XCTAssertTrue(eyebrow.waitForNonExistence(timeout: 5))
                app.terminate()
            }
        }
    }

    func testCurrentCelebrationQueueInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion",
                                   "--ui-test-celebration=queue"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            let celebration = app.descendants(matching: .any)["celebration.screen"].firstMatch
            XCTAssertTrue(celebration.waitForExistence(timeout: 10))
            showCelebrationQueue(in: app)

            let count = app.staticTexts["celebration.queueSheet.count"]
            XCTAssertTrue(count.waitForExistence(timeout: 5))
            XCTAssertEqual(count.label, "3 celebrations in the queue")
            let rows = app.descendants(matching: .any)
            for (kind, name, value) in [("blockFound", "Workshop Gamma", "912345"),
                                        ("bestShareAllTime", "Office Gamma", "18.40G"),
                                        ("bestShareSession", "Little Supra", "9.20M")] {
                let row = rows.matching(NSPredicate(format: "identifier BEGINSWITH %@", "celebration.queueSheet.record.\(kind).")).firstMatch
                XCTAssertTrue(row.exists)
                XCTAssertTrue(row.label.contains(name) && row.label.contains(value), row.debugDescription)
            }
            saveScreenshot("81-iphone-\(appearance)", app: app)

            app.buttons["celebration.queueSheet.done"].tap()
            XCTAssertTrue(count.waitForNonExistence(timeout: 5))
            XCTAssertTrue(celebration.exists)
            showCelebrationQueue(in: app)
            XCTAssertEqual(count.label, "3 celebrations in the queue")
            app.buttons["celebration.queueSheet.clearAll"].tap()
            XCTAssertTrue(celebration.waitForNonExistence(timeout: 5))
            XCTAssertFalse(app.buttons["celebration.queue.resume"].exists)
            app.terminate()
        }
    }

    private func showCelebrationQueue(in app: XCUIApplication) {
        let menu = app.buttons["celebration.moreMenu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        let viewAll = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@",
            "celebration.viewAll", "View all (3)")).firstMatch
        XCTAssertTrue(viewAll.waitForExistence(timeout: 5))
        viewAll.tap()
    }

    var toolsFixtureInfo: String {
        """
        {"hostname":"workshop-gamma","version":"v2.13.0","boardVersion":"601",
         "macAddr":"02:00:00:00:00:01","ASICModel":"BM1370","hashRate":1234,"power":19.5,"temp":51,
         "fanspeed":65,"fanrpm":4200,"frequency":550,"coreVoltage":1120,
         "uptimeSeconds":1200,"stratumURL":"stratum.ckpool.org","useCustomWWW":0}
        """
    }

    func testCurrentHarloCommandReviewInBothAppearances() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        let telemetry = """
        {"firmware":"Harlo-OS","firmware_version":"0.2.101","miner_name":"Workshop Harlo",
         "wifi_mac":"02:00:00:00:00:19","profile":{"name":"Bitaxe Gamma","asic_model":"BM1370","asic_count":1},
         "hashrate_ghs":1193,"asic_temp_c":53.2,"device_power_w":19.4,"asic_paused":false}
        """
        server.setInfoResponse(status: 200, json: telemetry)
        server.setWebPage(telemetry, path: "/api/telemetry")
        server.setWebPage(telemetry, path: "/api/info")
        server.setWebPage(#"{"installed_version":"0.2.101","version":"0.2.110","available":true,"phase":"ready"}"#,
                          path: "/api/updates")
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMinerSettings(app)
            let tools = app.buttons["settings.preview.harloTools"]
            reveal(tools, in: app)
            XCTAssertTrue(tools.isHittable)
            tools.tap()

            let install = app.buttons["harlo.updateInstall"]
            XCTAssertTrue(install.waitForExistence(timeout: 8))
            reveal(install, in: app)
            install.tap()
            let title = app.staticTexts["harlo.review.title"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(title.label, "Install firmware update?")
            let address = app.staticTexts["harlo.review.address"]
            let installed = app.staticTexts["harlo.review.installed"]
            let update = app.staticTexts["harlo.review.update"]
            let detail = app.staticTexts["harlo.review.detail"]
            XCTAssertTrue(address.label.contains("127.0.0.1:\(port)"))
            XCTAssertEqual(installed.label, "0.2.101")
            XCTAssertEqual(update.label, "0.2.110")
            XCTAssertTrue(detail.label.contains("Mining stops"))
            XCTAssertTrue(detail.label.contains("reboots"))
            let apply = app.buttons["harlo.review.apply"]
            let cancel = app.buttons["harlo.review.cancel"]
            XCTAssertEqual(apply.label, "Install update")
            XCTAssertTrue(apply.isHittable && cancel.isHittable)
            XCTAssertLessThanOrEqual(max(apply.frame.maxY, cancel.frame.maxY), app.frame.maxY)
            XCTAssertGreaterThan(title.frame.minY, app.frame.minY + app.frame.height * 0.30)
            for element in [title, address, installed, update, detail] {
                XCTAssertGreaterThan(element.frame.height, 0)
                XCTAssertLessThanOrEqual(element.frame.maxY, apply.frame.minY)
            }
            XCTAssertTrue(server.writes.isEmpty)
            saveScreenshot("132-iphone-harlo-command-review-\(appearance)", app: app)
            cancel.tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5))
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentFirmwareSettingsInBothViewsAndAppearances() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        var info = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(toolsFixtureInfo.utf8)) as? [String: Any])
        info["overclockEnabled"] = 0
        info["useNTP"] = 1
        let fixture = try JSONSerialization.data(withJSONObject: info)
        server.setInfoResponse(status: 200, json: String(decoding: fixture, as: UTF8.self))
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            for mode in ["full", "essentials"] {
                app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                       "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                if mode == "essentials" { app.launchArguments.append("--ui-test-dashboard-essentials") }
                app.launch()
                openCurrentMinerSettings(app)

                let link = app.buttons["settings.preview.firmwareExtras"]
                reveal(link, in: app)
                XCTAssertTrue(link.isHittable)
                link.tap()
                XCTAssertTrue(app.staticTexts["extras.title"].waitForExistence(timeout: 5))
                XCTAssertEqual(app.staticTexts["extras.version"].label, "v2.13.0")
                let overclock = app.switches["extras.overclockEnabled"]
                let clock = app.switches["extras.useNTP"]
                XCTAssertEqual(overclock.value as? String, "0")
                XCTAssertEqual(clock.value as? String, "1")
                XCTAssertTrue(overclock.isHittable && clock.isHittable)
                saveScreenshot("111-iphone-firmware-settings-\(mode)-\(appearance)", app: app)

                let reviewedSwitch = mode == "essentials" ? overclock : clock
                let prompt = mode == "essentials" ? "Enable overclocking?" : "Turn off network time (ntp)?"
                reviewedSwitch.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
                let confirmation = app.staticTexts["extras.review.title"]
                XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
                XCTAssertEqual(confirmation.label, prompt)
                let apply = app.buttons["extras.review.apply"]
                let cancel = app.buttons["extras.review.cancel"]
                let reported = app.staticTexts["extras.review.reported"]
                let proposed = app.staticTexts["extras.review.proposed"]
                let address = app.staticTexts["extras.review.address"]
                let detail = app.staticTexts["extras.review.detail"]
                XCTAssertTrue(address.label.contains("127.0.0.1:\(port)"))
                XCTAssertEqual(reported.label, mode == "essentials" ? "Off" : "On")
                XCTAssertEqual(proposed.label, mode == "essentials" ? "On" : "Off")
                XCTAssertTrue(detail.label.contains(mode == "essentials" ? "can damage the board" : "stop syncing"))
                XCTAssertTrue(apply.isHittable && cancel.isHittable)
                XCTAssertLessThanOrEqual(max(apply.frame.maxY, cancel.frame.maxY), app.frame.maxY)
                XCTAssertGreaterThan(confirmation.frame.minY, app.frame.minY + app.frame.height * 0.30)
                for element in [confirmation, address, reported, proposed, detail] {
                    XCTAssertGreaterThan(element.frame.height, 0)
                    XCTAssertLessThanOrEqual(element.frame.maxY, apply.frame.minY)
                }
                XCTAssertTrue(server.writes.isEmpty)
                if mode == "essentials" {
                    saveScreenshot("131-iphone-firmware-change-review-\(appearance)", app: app)
                }
                cancel.tap()
                XCTAssertTrue(confirmation.waitForNonExistence(timeout: 5))
                XCTAssertEqual(overclock.value as? String, "0")
                XCTAssertEqual(clock.value as? String, "1")
                XCTAssertTrue(server.writes.isEmpty)
                app.terminate()
            }
        }
    }

    func testCurrentToolsAndFirmwareInBothAppearances() throws {
        continueAfterFailure = false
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
            openCurrentTools(app)
            XCTAssertTrue(app.staticTexts["Installed firmware · v2.13.0"].exists)
            XCTAssertTrue(app.buttons["settings.customJSON"].isHittable)
            XCTAssertTrue(app.buttons["settings.tools.ota"].exists)
            XCTAssertTrue(app.buttons["settings.tools.web"].exists)
            saveScreenshot("32-iphone-\(appearance)", app: app)

            if appearance == "dark" {
                verifyToolsDestination(app, id: "settings.customJSON", title: "Custom JSON") {
                    XCTAssertTrue(app.textViews["custom_json.editor"].exists)
                }
                for (id, title, action) in [("wifi", "Scan Wi-Fi networks", "Scan networks"),
                                            ("asic", "ASIC configuration", "Read configuration")] {
                    verifyToolsDestination(app, id: "settings.tools.\(id)", title: title) {
                        XCTAssertEqual(app.buttons["endpoint.send"].label, action)
                    }
                }
            } else {
                for (id, title) in [("ota", "Upload firmware"), ("web", "Upload web interface")] {
                    verifyToolsDestination(app, id: "settings.tools.\(id)", title: title) {
                        XCTAssertTrue(app.buttons["Choose .bin file"].exists)
                        let review = app.buttons["endpoint.send"]
                        XCTAssertFalse(review.isEnabled)
                        XCTAssertEqual(review.label, "Review request…")
                    }
                }
            }
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentFirmwareOTAInBothAppearances() throws {
        try captureBinaryUpdateInBothAppearances(route: "ota", screen: "ota", screenshot: "52")
    }

    func testCurrentCustomWebUIInBothAppearances() throws {
        try captureBinaryUpdateInBothAppearances(route: "web", screen: "webUpdate", screenshot: "53") { app in
            XCTAssertTrue(app.staticTexts["Built-in"].exists)
            XCTAssertTrue(app.staticTexts["endpoint.webUpdate.activation"].label.contains("useCustomWWW"))
        }
    }

    func testCurrentWiFiScanInBothAppearances() throws {
        continueAfterFailure = false
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let nearbyNetworks = """
            {"networks":[{"ssid":"Guest Wi-Fi","rssi":-77},{"ssid":"Workshop","rssi":-62},
            {"ssid":"","rssi":-83},{"ssid":"Studio Network","rssi":-43}]}
            """

        for appearance in ["dark", "light"] {
            server.setWiFiScanResponse(status: 200, json: nearbyNetworks)
            let scanPath = "/api/system/wifi/scan"
            let previousScans = server.journal.filter { $0.path == scanPath }.count
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentTools(app)
            let destination = app.buttons["settings.tools.wifi"]
            reveal(destination, in: app)
            destination.tap()

            XCTAssertTrue(app.staticTexts["endpoint.wifi.title"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Ready to scan"].exists)
            XCTAssertEqual(server.journal.filter { $0.path == scanPath }.count, previousScans)
            let action = app.buttons["endpoint.send"]
            action.tap()
            let studio = app.descendants(matching: .any)["endpoint.wifi.network.3"].firstMatch
            let workshop = app.descendants(matching: .any)["endpoint.wifi.network.1"].firstMatch
            let hidden = app.descendants(matching: .any)["endpoint.wifi.network.2"].firstMatch
            XCTAssertTrue(studio.waitForExistence(timeout: 5))
            XCTAssertTrue(studio.label.contains("Studio Network"))
            XCTAssertTrue(studio.label.contains("43 dBm"))
            XCTAssertTrue(workshop.exists)
            XCTAssertLessThan(studio.frame.minY, workshop.frame.minY)
            XCTAssertTrue(hidden.label.contains("Hidden network"))
            XCTAssertEqual(action.label, "Scan again")
            saveScreenshot("54-iphone-\(appearance)", app: app)

            verifyEmptyWiFiScan(app, server: server, nearbyNetworks: nearbyNetworks, appearance: appearance)
            verifyUnrecognizedWiFiScan(app, server: server, nearbyNetworks: nearbyNetworks, appearance: appearance)
            verifyWiFiScanFailure(app, server: server, nearbyNetworks: nearbyNetworks, appearance: appearance)
            let scans = server.journal.filter { $0.path == scanPath }
            XCTAssertEqual(scans.count, previousScans + 7)
            XCTAssertTrue(scans.allSatisfy { $0.method == "GET" && $0.body.isEmpty })
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    private func verifyEmptyWiFiScan(
        _ app: XCUIApplication, server: LoopbackMinerServer, nearbyNetworks: String, appearance: String
    ) {
        let action = app.buttons["endpoint.send"]
        let heading = app.staticTexts["endpoint.wifi.empty.title"]
        let guidance = app.staticTexts["endpoint.wifi.empty.guidance"]
        let network = app.descendants(matching: .any)["endpoint.wifi.network.3"].firstMatch
        let rawResponse = app.buttons["endpoint.wifi.rawResponse"]

        server.setWiFiScanResponse(status: 200, json: #"{"networks":[]}"#)
        action.tap()
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        XCTAssertEqual(heading.label, "No networks found")
        XCTAssertTrue(guidance.label.contains("finished scanning"))
        XCTAssertEqual(action.label, "Scan again")
        XCTAssertFalse(network.exists)
        for element in [heading, guidance, action, rawResponse] {
            XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
        }
        XCTAssertGreaterThanOrEqual(action.frame.height.rounded(), 44)
        saveScreenshot("159-iphone-wifi-scan-empty-\(appearance)", app: app)

        server.setWiFiScanResponse(status: 200, json: nearbyNetworks)
        action.tap()
        XCTAssertTrue(network.waitForExistence(timeout: 5))
        XCTAssertTrue(network.label.contains("Studio Network"))
        XCTAssertFalse(heading.exists)
    }

    private func verifyUnrecognizedWiFiScan(
        _ app: XCUIApplication, server: LoopbackMinerServer, nearbyNetworks: String, appearance: String
    ) {
        let action = app.buttons["endpoint.send"]
        let title = app.staticTexts["endpoint.wifi.unavailable.title"]
        let guidance = app.staticTexts["endpoint.wifi.unavailable.guidance"]
        let rawResponse = app.buttons["endpoint.wifi.rawResponse"]
        let network = app.descendants(matching: .any)["endpoint.wifi.network.3"].firstMatch

        server.setWiFiScanResponse(status: 200, json: #"{"status":"custom response"}"#)
        action.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Network list unavailable")
        XCTAssertTrue(guidance.label.contains("couldn’t read a list of Wi-Fi networks"))
        XCTAssertEqual(action.label, "Scan again")
        XCTAssertEqual(rawResponse.label, "View raw response")
        XCTAssertFalse(network.exists)
        XCTAssertFalse(app.staticTexts["endpoint.wifi.empty.title"].exists)
        XCTAssertFalse(app.buttons["Prepare export file"].exists)
        for element in [title, guidance, action, rawResponse] {
            XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
        }
        XCTAssertGreaterThanOrEqual(action.frame.height.rounded(), 44)
        saveScreenshot("167-iphone-wifi-network-list-unavailable-\(appearance)", app: app)

        let beforeOpening = server.journal.count
        rawResponse.tap()
        XCTAssertTrue(app.buttons["Prepare export file"].exists)
        let contents = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "custom response")).firstMatch
        let expandedReply = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            contents.exists && contents.frame.height >= 35 && app.frame.contains(contents.frame)
        }, object: nil)
        wait(for: [expandedReply], timeout: 5)
        XCTAssertEqual(server.journal.count, beforeOpening)
        saveScreenshot("167-iphone-wifi-network-list-unavailable-expanded-\(appearance)", app: app)

        server.setWiFiScanResponse(status: 200, json: nearbyNetworks)
        action.tap()
        XCTAssertTrue(network.waitForExistence(timeout: 5))
        XCTAssertTrue(network.label.contains("Studio Network"))
        XCTAssertFalse(title.exists)
    }

    private func verifyWiFiScanFailure(
        _ app: XCUIApplication, server: LoopbackMinerServer, nearbyNetworks: String, appearance: String
    ) {
        let action = app.buttons["endpoint.send"]
        let title = app.staticTexts["endpoint.wifi.failure.title"]
        let guidance = app.staticTexts["endpoint.wifi.failure.guidance"]
        let reason = app.staticTexts["endpoint.wifi.failure.error"]
        let network = app.descendants(matching: .any)["endpoint.wifi.network.3"].firstMatch

        server.setWiFiScanResponse(status: 503, json: #"{"error":"Temporarily unavailable"}"#)
        action.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Wi-Fi scan failed")
        XCTAssertTrue(guidance.label.contains("reach the miner"))
        XCTAssertTrue(reason.label.contains("HTTP 503"))
        XCTAssertEqual(action.label, "Retry scan")
        let options = app.buttons["Request options"]
        for element in [title, guidance, reason, action, options] {
            XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
        }
        XCTAssertGreaterThanOrEqual(action.frame.height.rounded(), 44)
        XCTAssertFalse(network.exists)
        XCTAssertFalse(app.staticTexts["endpoint.wifi.results"].exists)
        XCTAssertFalse(app.buttons["endpoint.wifi.rawResponse"].exists)
        saveScreenshot("168-iphone-wifi-scan-failure-\(appearance)", app: app)

        server.setWiFiScanResponse(status: 200, json: nearbyNetworks)
        action.tap()
        XCTAssertTrue(network.waitForExistence(timeout: 5))
        XCTAssertTrue(network.label.contains("Studio Network"))
        XCTAssertEqual(action.label, "Scan again")
        XCTAssertFalse(title.exists)
    }

    func testCurrentASICConfigurationInBothAppearances() throws {
        continueAfterFailure = false
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let configuration = """
            {"ASICModel":"BM1370","deviceModel":"Gamma","asicCount":1,"defaultFrequency":525,
             "frequencyOptions":[450,475,500,525,550],"defaultVoltage":1150,"voltageOptions":[1050,1100,1150,1200]}
            """

        for appearance in ["dark", "light"] {
            server.setASICResponse(status: 200, json: configuration)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentTools(app)
            let asicPath = "/api/system/asic"
            let previousReads = server.journal.filter { $0.path == asicPath }.count
            let destination = app.buttons["settings.tools.asic"]
            reveal(destination, in: app)
            destination.tap()

            XCTAssertTrue(app.staticTexts["endpoint.asic.title"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["No configuration loaded"].exists)
            XCTAssertEqual(server.journal.filter { $0.path == asicPath }.count, previousReads)
            let action = app.buttons["endpoint.send"]
            action.tap()
            let model = app.staticTexts["endpoint.asic.model"]
            XCTAssertTrue(model.waitForExistence(timeout: 5))
            XCTAssertEqual(model.label, "BM1370")
            XCTAssertEqual(app.staticTexts["endpoint.asic.count"].label, "1")
            XCTAssertEqual(app.staticTexts["endpoint.asic.deviceModel"].label, "Gamma")
            XCTAssertEqual(app.staticTexts["endpoint.asic.frequency.default"].label, "525 MHz")
            XCTAssertEqual(app.staticTexts["endpoint.asic.voltage.default"].label, "1150 mV")
            XCTAssertTrue(app.staticTexts["endpoint.asic.frequency.options"].label.contains("550"))
            XCTAssertTrue(app.staticTexts["endpoint.asic.voltage.options"].label.contains("1200"))
            XCTAssertEqual(action.label, "Read again")
            saveScreenshot("55-iphone-\(appearance)", app: app)

            verifyASICConfigurationUnavailable(app, server: server, configuration: configuration, appearance: appearance)
            verifyASICConfigurationReadFailure(app, server: server, configuration: configuration, appearance: appearance)
            if appearance == "dark" {
                verifyASICConfigurationFallbacks(app, server: server)
            }
            let reads = server.journal.filter { $0.path == asicPath }
            XCTAssertEqual(reads.count, previousReads + (appearance == "dark" ? 7 : 5))
            XCTAssertTrue(reads.allSatisfy { $0.method == "GET" && $0.body.isEmpty })
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    private func verifyASICConfigurationUnavailable(
        _ app: XCUIApplication, server: LoopbackMinerServer, configuration: String, appearance: String
    ) {
        let action = app.buttons["endpoint.send"]
        let title = app.staticTexts["endpoint.asic.unavailable.title"]
        let guidance = app.staticTexts["endpoint.asic.unavailable.guidance"]
        let rawResponse = app.buttons["endpoint.asic.rawResponse"]
        let model = app.staticTexts["endpoint.asic.model"]

        server.setASICResponse(status: 200, json: #"{"status":"custom response"}"#)
        action.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Configuration details unavailable")
        XCTAssertTrue(guidance.label.contains("configuration fields in the firmware reply"))
        XCTAssertEqual(rawResponse.label, "View raw response")
        XCTAssertFalse(model.exists)
        for element in [title, guidance, rawResponse, action] {
            XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
        }
        saveScreenshot("160-iphone-asic-configuration-unavailable-\(appearance)", app: app)

        let beforeOpening = server.journal.count
        rawResponse.tap()
        XCTAssertTrue(app.buttons["Prepare export file"].exists)
        let contents = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "custom response")).firstMatch
        let expandedReply = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            contents.exists && contents.frame.height >= 35 && app.frame.contains(contents.frame)
        }, object: nil)
        wait(for: [expandedReply], timeout: 5)
        XCTAssertEqual(server.journal.count, beforeOpening)
        saveScreenshot("160-iphone-asic-configuration-unavailable-expanded-\(appearance)", app: app)

        server.setASICResponse(status: 200, json: configuration)
        action.tap()
        XCTAssertTrue(model.waitForExistence(timeout: 5))
        XCTAssertEqual(model.label, "BM1370")
        XCTAssertFalse(title.exists)
    }

    private func verifyASICConfigurationReadFailure(
        _ app: XCUIApplication, server: LoopbackMinerServer, configuration: String, appearance: String
    ) {
        let action = app.buttons["endpoint.send"]
        let title = app.staticTexts["endpoint.asic.failure.title"]
        let guidance = app.staticTexts["endpoint.asic.failure.guidance"]
        let reason = app.staticTexts["endpoint.asic.failure.error"]
        let model = app.staticTexts["endpoint.asic.model"]

        server.setASICResponse(status: 503, json: #"{"error":"Temporarily unavailable"}"#)
        action.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Configuration read failed")
        XCTAssertTrue(guidance.label.contains("Check the miner’s connection"))
        XCTAssertTrue(reason.label.contains("HTTP 503"))
        XCTAssertEqual(action.label, "Retry read")
        for element in [title, guidance, reason, action, app.buttons["Request options"]] {
            XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
        }
        XCTAssertGreaterThanOrEqual(action.frame.height.rounded(), 44)
        XCTAssertFalse(model.exists)
        XCTAssertFalse(app.staticTexts["Read from this miner"].exists)
        XCTAssertFalse(app.buttons["endpoint.asic.rawResponse"].exists)
        saveScreenshot("169-iphone-asic-configuration-read-failure-\(appearance)", app: app)

        server.setASICResponse(status: 200, json: configuration)
        action.tap()
        XCTAssertTrue(model.waitForExistence(timeout: 5))
        XCTAssertEqual(model.label, "BM1370")
        XCTAssertEqual(action.label, "Read again")
        XCTAssertFalse(title.exists)
    }

    private func verifyASICConfigurationFallbacks(_ app: XCUIApplication, server: LoopbackMinerServer) {
        let action = app.buttons["endpoint.send"]
        server.setASICResponse(status: 200, json: #"{"asicModel":"PartialASIC","chipCount":2,"frequencyOptions":[500]}"#)
        action.tap()
        XCTAssertTrue(app.staticTexts["PartialASIC"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["endpoint.asic.count"].label, "2")
        XCTAssertEqual(app.staticTexts["endpoint.asic.frequency.default"].label, "Not reported")
        XCTAssertEqual(app.staticTexts["endpoint.asic.frequency.options"].label, "500")
        XCTAssertEqual(app.staticTexts["endpoint.asic.voltage.options"].label, "Not reported")

        server.setASICResponse(status: 404, json: #"{"error":"Unsupported endpoint"}"#)
        action.tap()
        XCTAssertTrue(app.staticTexts["endpoint.asic.failure.title"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["endpoint.asic.failure.error"].label.contains("HTTP 404"))
    }

    private func captureBinaryUpdateInBothAppearances(
        route: String, screen: String, screenshot: String, inspect: (XCUIApplication) -> Void = { _ in }
    ) throws {
        continueAfterFailure = false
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
            openCurrentTools(app)
            let destination = app.buttons["settings.tools.\(route)"]
            reveal(destination, in: app)
            destination.tap()

            XCTAssertTrue(app.staticTexts["endpoint.\(screen).title"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["601"].exists)
            XCTAssertTrue(app.staticTexts["v2.13.0"].exists)
            XCTAssertTrue(app.staticTexts["No image selected"].exists)
            let chooseFile = app.buttons["endpoint.\(screen).chooseFile"]
            let review = app.buttons["endpoint.send"]
            XCTAssertTrue(chooseFile.isHittable)
            XCTAssertTrue(review.exists)
            XCTAssertFalse(review.isEnabled)
            inspect(app)
            saveScreenshot("\(screenshot)-iphone-\(appearance)", app: app)

            if appearance == "light" {
                chooseFile.tap()
                let cancel = app.buttons["Cancel"].firstMatch
                XCTAssertTrue(cancel.waitForExistence(timeout: 5))
                cancel.tap()
                XCTAssertTrue(chooseFile.waitForExistence(timeout: 5))
                XCTAssertFalse(review.isEnabled)
            }
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentCompatibilityCheckInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let asic = #"{"ASICModel":"BM1370","deviceModel":"Gamma","asicCount":1}"#
        server.setASICResponse(status: 200, json: asic)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMinerSettings(app)
            let destination = app.buttons["settings.preview.compatibility"]
            reveal(destination, in: app)
            XCTAssertTrue(destination.isHittable)
            let beforeOpening = server.journal.count
            destination.tap()

            XCTAssertTrue(app.staticTexts["compatibility.title"].waitForExistence(timeout: 5))
            let status = app.descendants(matching: .any)["compatibility.status"].firstMatch
            XCTAssertTrue(status.label.contains("Both reads supported"))
            XCTAssertEqual(server.journal.count, beforeOpening)
            let button = app.buttons["compatibility.check"]
            XCTAssertEqual(button.label, "Check again")
            button.tap()
            let checked = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label CONTAINS %@", "Both reads supported"), object: status
            )
            XCTAssertEqual(XCTWaiter.wait(for: [checked], timeout: 10), .completed)
            let requests = server.journal.dropFirst(beforeOpening)
            XCTAssertEqual(requests.map(\.path).sorted(), ["/api/system/asic", "/api/system/info"])
            XCTAssertTrue(requests.allSatisfy { $0.method == "GET" && $0.body.isEmpty })
            XCTAssertTrue(server.writes.isEmpty)
            let stamp = app.descendants(matching: .any)["compatibility.checkedAt"].firstMatch
            XCTAssertTrue(stamp.label.contains("Checked"))
            for id in ["compatibility.infoStatus", "compatibility.asicStatus"] {
                let result = app.descendants(matching: .any)[id].firstMatch
                XCTAssertTrue(result.label.contains("Supported"))
            }
            saveScreenshot("56-iphone-\(appearance)", app: app)

            verifyIncompleteCompatibility(app, server: server, asic: asic, appearance: appearance)
            app.terminate()
        }
    }

    private func verifyIncompleteCompatibility(
        _ app: XCUIApplication, server: LoopbackMinerServer, asic: String, appearance: String
    ) {
        let before = server.journal.count
        let status = app.descendants(matching: .any)["compatibility.status"].firstMatch
        let infoResult = app.descendants(matching: .any)["compatibility.infoStatus"].firstMatch
        let asicResult = app.descendants(matching: .any)["compatibility.asicStatus"].firstMatch
        let retry = app.buttons["compatibility.retry"]
        server.setASICResponse(status: 503, json: #"{"error":"Temporarily unavailable"}"#)
        app.buttons["compatibility.check"].tap()

        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertEqual(retry.label, "Try again")
        XCTAssertTrue(status.label.contains("Check incomplete"))
        XCTAssertTrue(status.label.contains("ASIC configuration couldn’t be read"))
        XCTAssertTrue(infoResult.label.contains("Supported"))
        XCTAssertTrue(asicResult.label.contains("Could not check"))
        XCTAssertTrue(asicResult.label.contains("HTTP 503"))
        for element in [status, retry, infoResult, asicResult] {
            XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
        }
        XCTAssertGreaterThanOrEqual(retry.frame.height.rounded(), 44)
        saveScreenshot("166-iphone-compatibility-check-incomplete-\(appearance)", app: app)

        server.setASICResponse(status: 200, json: asic)
        retry.tap()
        let recovered = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "Both reads supported"),
                                                  object: status)
        wait(for: [recovered], timeout: 5)
        XCTAssertFalse(retry.exists)
        XCTAssertTrue(asicResult.label.contains("Supported"))
        let reads = server.journal.dropFirst(before)
        XCTAssertEqual(reads.map(\.path).sorted(), ["/api/system/asic", "/api/system/asic", "/api/system/info", "/api/system/info"])
        XCTAssertTrue(reads.allSatisfy { $0.method == "GET" && $0.body.isEmpty })
        XCTAssertTrue(server.writes.isEmpty)
    }

    func testCurrentEndpointExplorerInBothAppearances() throws {
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        server.setASICResponse(status: 200, json: #"{"ASICModel":"BM1370","deviceModel":"Gamma","asicCount":1}"#)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let destination = app.buttons["detail.endpointExplorer"]
            reveal(destination, in: app)
            XCTAssertTrue(destination.isHittable)
            let beforeOpening = server.journal.count
            destination.tap()

            XCTAssertTrue(app.staticTexts["endpointCatalog.title"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["endpointCatalog.count"].label, "24 operations")
            XCTAssertTrue(app.staticTexts["Detected: Supported"].firstMatch.exists)
            XCTAssertEqual(server.journal.count, beforeOpening)
            saveScreenshot("57-iphone-\(appearance)", app: app)

            if appearance == "dark" {
                verifyEndpointSearch(app)
                verifyEndpointScopeAndReview(app)
            }
            XCTAssertEqual(server.journal.count, beforeOpening, "Browsing catalog and review screens sends no requests.")
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentEndpointExplorerNoResultsInBothAppearances() throws {
        continueAfterFailure = false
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
            openCurrentMiner(app)
            let destination = app.buttons["detail.endpointExplorer"]
            reveal(destination, in: app)
            let requestCount = server.journal.count
            destination.tap()

            let reads = app.buttons["Reads"]
            XCTAssertTrue(reads.waitForExistence(timeout: 6))
            reads.tap()
            let search = app.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 5))
            search.tap()
            search.typeText("missing route")

            let title = app.staticTexts["endpointCatalog.empty.title"]
            let guidance = app.staticTexts["endpointCatalog.empty.guidance"]
            let clear = app.buttons["endpointCatalog.clear"]
            let count = app.staticTexts["endpointCatalog.count"]
            let info = app.buttons["endpointCatalog.row.GET /api/system/info"]
            XCTAssertTrue(clear.waitForExistence(timeout: 5))
            XCTAssertEqual(title.label, "No matching endpoints")
            XCTAssertEqual(guidance.label, "Try a different method, path, or operation name.")
            XCTAssertEqual(count.label, "0 operations")
            XCTAssertFalse(info.exists)
            XCTAssertEqual(clear.label, "Clear search")
            XCTAssertGreaterThanOrEqual(clear.frame.height, 44)
            XCTAssertTrue(clear.isHittable)

            let submit = app.keyboards.buttons["Search"]
            if submit.isHittable { submit.tap() }
            XCTAssertEqual(search.value as? String, "missing route")
            for element in [title, guidance, clear] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            saveScreenshot("209-iphone-endpoint-search-empty-\(appearance)", app: app)

            clear.tap()
            XCTAssertTrue(info.waitForExistence(timeout: 5))
            XCTAssertEqual(count.label, "12 operations")
            XCTAssertFalse(title.exists)
            XCTAssertEqual(server.journal.count, requestCount)
            app.terminate()
        }
    }

    func testCurrentIdentifyDeviceInBothAppearances() throws {
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        server.enableIdentifyCommand()
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let path = "/api/system/identify"
        let address = "127.0.0.1:\(port)"

        for appearance in ["dark", "light"] {
            let previousWrites = server.writes.count
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let explorer = app.buttons["detail.endpointExplorer"]
            reveal(explorer, in: app)
            explorer.tap()
            let destination = app.buttons["endpointCatalog.row.POST \(path)"]
            reveal(destination, in: app)
            destination.tap()

            let title = app.staticTexts["endpoint.identify.title"]
            let target = app.staticTexts["endpoint.identify.address"]
            let hostname = app.staticTexts["endpoint.identify.hostname"]
            let review = app.buttons["endpoint.send"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(target.label, address)
            XCTAssertEqual(hostname.label, "workshop-gamma")
            XCTAssertEqual(review.label, "Review identify request")
            XCTAssertGreaterThanOrEqual(review.frame.height.rounded(), 44)
            for element in [title, target, hostname, review, app.buttons["Request options"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertEqual(server.writes.count, previousWrites)
            saveScreenshot("181-iphone-identify-device-\(appearance)", app: app)

            review.tap()
            let dialog = app.navigationBars["Review before sending"]
            let method = app.staticTexts["confirmation.methodAndPath"]
            let body = app.staticTexts["confirmation.body"]
            let actionTitle = app.staticTexts["confirmation.actionTitle"]
            let reviewedAddress = app.staticTexts["confirmation.target.address"]
            let acknowledge = app.switches["confirmation.understood"]
            let token = app.textFields["confirmation.token"]
            let apply = app.buttons["confirmation.apply"]
            let cancel = dialog.buttons["confirmation.cancel"]
            XCTAssertTrue(dialog.waitForExistence(timeout: 5))
            XCTAssertEqual(actionTitle.label, "Identify device?")
            XCTAssertEqual(reviewedAddress.label, address)
            XCTAssertEqual(method.label, "POST \(path)")
            XCTAssertEqual(body.label, "No request body")
            XCTAssertEqual(apply.label, "Send identify request")
            XCTAssertFalse(apply.isEnabled)
            for element in [actionTitle, reviewedAddress, method, body, acknowledge, token, apply, cancel] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            saveScreenshot("181-iphone-identify-device-review-\(appearance)", app: app)
            cancel.tap()
            XCTAssertTrue(dialog.waitForNonExistence(timeout: 5))
            XCTAssertEqual(server.writes.count, previousWrites)

            if appearance == "dark" {
                review.tap()
                XCTAssertTrue(dialog.waitForExistence(timeout: 5))
                acknowledge.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
                XCTAssertFalse(apply.isEnabled)
                token.tap()
                token.typeText("APPLY")
                XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
                XCTAssertTrue(apply.isEnabled && apply.isHittable)
                XCTAssertEqual(server.writes.count, previousWrites)

                apply.tap()
                let completion = app.staticTexts["endpoint.result.title"]
                XCTAssertTrue(completion.waitForExistence(timeout: 10))
                XCTAssertEqual(completion.label, "Identify request accepted")
                let message = app.staticTexts["endpoint.result.message"]
                let done = app.buttons["endpoint.result.done"]
                XCTAssertEqual(message.label, "Look for a signal on the selected miner.")
                for element in [completion, message, done] {
                    XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
                }
                done.tap()
                XCTAssertEqual(server.writes.count, previousWrites + 1)
                let sent = try XCTUnwrap(server.writes.last)
                XCTAssertEqual(sent.path, path)
                XCTAssertEqual(sent.method, "POST")
                XCTAssertTrue(sent.body.isEmpty)
            }

            app.terminate()
        }
    }

    func testCurrentAPIPreflightInBothAppearances() throws {
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let path = "/api/system/info"
        let headers = [
            "Allow": "GET, OPTIONS",
            "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Allow-Headers": "Content-Type"
        ]

        for appearance in ["dark", "light"] {
            server.setPreflightResponse(status: 204, headers: headers)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let explorer = app.buttons["detail.endpointExplorer"]
            reveal(explorer, in: app)
            explorer.tap()
            let destination = app.buttons["endpointCatalog.row.OPTIONS \(path)"]
            reveal(destination, in: app)
            let checks = { server.journal.filter { $0.method == "OPTIONS" } }
            let beforeOpening = checks().count
            destination.tap()

            let title = app.staticTexts["endpoint.preflight.title"]
            let request = app.staticTexts["endpoint.preflight.request"]
            let send = app.buttons["endpoint.send"]
            let result = app.staticTexts["endpoint.preflight.result"]
            let status = app.staticTexts["endpoint.preflight.status"]
            let methods = app.staticTexts["endpoint.preflight.header.methods"]
            let crossOrigin = app.staticTexts["endpoint.preflight.header.browserMethods"]
            let origin = app.staticTexts["endpoint.preflight.header.origin"]
            let allowedHeaders = app.staticTexts["endpoint.preflight.header.headers"]
            let noBody = app.staticTexts["endpoint.preflight.noBody"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(request.label, "OPTIONS \(path)")
            XCTAssertEqual(send.label, "Check capabilities")
            XCTAssertFalse(result.exists)
            XCTAssertEqual(checks().count, beforeOpening)
            saveScreenshot("180-iphone-api-preflight-ready-\(appearance)", app: app)

            send.tap()
            XCTAssertTrue(result.waitForExistence(timeout: 5))
            XCTAssertEqual(status.label, "HTTP 204")
            XCTAssertEqual(methods.label, headers["Allow"])
            XCTAssertEqual(crossOrigin.label, headers["Access-Control-Allow-Methods"])
            XCTAssertEqual(origin.label, headers["Access-Control-Allow-Origin"])
            XCTAssertEqual(allowedHeaders.label, headers["Access-Control-Allow-Headers"])
            XCTAssertEqual(send.label, "Check again")
            XCTAssertGreaterThanOrEqual(send.frame.height.rounded(), 44)
            for element in [title, request, send, result, status, methods, crossOrigin, origin, allowedHeaders,
                            noBody, app.buttons["Request options"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertEqual(checks().count, beforeOpening + 1)
            XCTAssertEqual(checks().last?.path, path)
            XCTAssertEqual(checks().last?.body, Data())
            saveScreenshot("180-iphone-api-preflight-\(appearance)", app: app)

            if appearance == "dark" {
                server.setPreflightResponse(status: 204)
                send.tap()
                XCTAssertTrue(app.staticTexts["endpoint.preflight.noHeaders"].waitForExistence(timeout: 5))
                XCTAssertFalse(methods.exists)
                XCTAssertEqual(status.label, "HTTP 204")

                server.setPreflightResponse(status: 405, body: #"{"error":"Preflight unsupported"}"#)
                send.tap()
                let failure = app.staticTexts["endpoint.preflight.failure.title"]
                XCTAssertTrue(failure.waitForExistence(timeout: 5))
                XCTAssertTrue(app.staticTexts["endpoint.preflight.failure.error"].label.contains("HTTP 405"))
                XCTAssertFalse(result.exists)

                server.setPreflightResponse(status: 200, body: #"{"message":"Preflight ready"}"#)
                send.tap()
                let body = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@",
                    "endpoint.preflight.responseBody", "Response body")).firstMatch
                XCTAssertTrue(body.waitForExistence(timeout: 5))
                XCTAssertEqual(status.label, "HTTP 200")
                XCTAssertFalse(noBody.exists)
                body.tap()
                XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Preflight ready"))
                    .firstMatch.waitForExistence(timeout: 5))
                XCTAssertEqual(checks().count, beforeOpening + 4)
            }

            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentRecoveryPageInBothAppearances() throws {
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let path = "/recovery"
        let html = """
            <!doctype html>
            <html lang="en">
            <title>Miner recovery</title>
            <h1>Recovery mode</h1>
            <img src="/recovery-sample.png" alt="">
            </html>
            """

        for appearance in ["dark", "light"] {
            server.setWebPage(html, path: path)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let explorer = app.buttons["detail.endpointExplorer"]
            reveal(explorer, in: app)
            explorer.tap()
            let destination = app.buttons["endpointCatalog.row.GET \(path)"]
            reveal(destination, in: app)
            let reads = { server.journal.filter { $0.path == path } }
            let beforeOpening = reads().count
            destination.tap()

            let title = app.staticTexts["endpoint.recovery.title"]
            let request = app.staticTexts["endpoint.recovery.request"]
            let send = app.buttons["endpoint.send"]
            let result = app.staticTexts["endpoint.recovery.result"]
            let disclosure = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@",
                "endpoint.recovery.sourceDisclosure", "Page source")).firstMatch
            let source = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "<!doctype html>")).firstMatch
            let export = app.buttons["endpoint.recovery.prepareExport"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(request.label, "GET \(path)")
            XCTAssertEqual(send.label, "Read recovery page")
            XCTAssertFalse(result.exists)
            XCTAssertEqual(reads().count, beforeOpening)
            saveScreenshot("179-iphone-recovery-page-ready-\(appearance)", app: app)

            send.tap()
            XCTAssertTrue(result.waitForExistence(timeout: 5))
            XCTAssertEqual(result.label, "Recovery response received")
            XCTAssertTrue(app.staticTexts["endpoint.recovery.byteCount"].label.contains("\(html.utf8.count)"))
            XCTAssertEqual(send.label, "Read again")
            XCTAssertGreaterThanOrEqual(send.frame.height.rounded(), 44)
            disclosure.tap()
            XCTAssertTrue(source.waitForExistence(timeout: 5))
            XCTAssertEqual(source.label, html)
            for element in [title, request, send, result, source, export, app.buttons["Request options"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertFalse(app.webViews.firstMatch.exists)
            XCTAssertEqual(reads().count, beforeOpening + 1)
            XCTAssertEqual(reads().last?.method, "GET")
            XCTAssertFalse(server.journal.contains { $0.path == "/recovery-sample.png" })
            saveScreenshot("179-iphone-recovery-page-\(appearance)", app: app)

            let share = app.buttons["Share complete response"]
            if appearance == "dark" {
                export.tap()
                XCTAssertTrue(share.waitForExistence(timeout: 5))
                XCTAssertEqual(reads().count, beforeOpening + 1)
            }

            server.setWebPage("", path: path)
            send.tap()
            let emptyResult = app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@",
                "endpoint.recovery.result", "No content returned")).firstMatch
            XCTAssertTrue(emptyResult.waitForExistence(timeout: 5))
            XCTAssertFalse(disclosure.exists)
            XCTAssertFalse(share.exists)
            XCTAssertFalse(app.staticTexts["endpoint.recovery.byteCount"].exists)
            XCTAssertFalse(app.webViews.firstMatch.exists)
            XCTAssertEqual(send.label, "Read again")
            XCTAssertEqual(export.label, "Prepare export file")
            XCTAssertGreaterThanOrEqual(export.frame.height.rounded(), 44)
            for element in [title, request, send, emptyResult, export, app.buttons["Request options"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertEqual(reads().count, beforeOpening + 2)
            saveScreenshot("213-iphone-recovery-page-empty-\(appearance)", app: app)

            if appearance == "dark" {
                server.setWebPagesUnavailable(true)
                send.tap()
                XCTAssertTrue(app.staticTexts["endpoint.recovery.failure.title"].waitForExistence(timeout: 10))
                XCTAssertEqual(send.label, "Retry read")
                XCTAssertFalse(result.exists)

                server.setWebPagesUnavailable(false)
            }

            let beforeMissing = reads().count
            server.setWebPage("", path: path, status: 404)
            send.tap()
            let failure = app.staticTexts["endpoint.recovery.failure.title"]
            let guidance = app.staticTexts["endpoint.recovery.failure.guidance"]
            let reason = app.staticTexts["endpoint.recovery.failure.error"]
            let target = app.staticTexts["endpoint.recovery.target"]
            let missing = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label CONTAINS %@", "HTTP 404"), object: reason
            )
            XCTAssertEqual(XCTWaiter.wait(for: [missing], timeout: 8), .completed)
            XCTAssertEqual(failure.label, "Recovery page read failed")
            XCTAssertEqual(guidance.label, "Check the miner connection and whether its firmware provides a recovery page.")
            XCTAssertEqual(request.label, "GET \(path)")
            XCTAssertEqual(target.label, "Target · 127.0.0.1:\(port)")
            XCTAssertEqual(send.label, "Retry read")
            XCTAssertFalse(result.exists)
            XCTAssertFalse(disclosure.exists)
            XCTAssertFalse(export.exists)
            XCTAssertFalse(share.exists)
            XCTAssertGreaterThanOrEqual(send.frame.height.rounded(), 44)
            for element in [failure, guidance, request, target, reason, send, app.buttons["Request options"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertEqual(reads().count, beforeMissing + 1)
            saveScreenshot("214-iphone-recovery-page-read-failure-\(appearance)", app: app)

            server.setWebPage(html, path: path)
            send.tap()
            XCTAssertTrue(disclosure.waitForExistence(timeout: 5))
            XCTAssertFalse(failure.exists)
            XCTAssertEqual(reads().count, beforeMissing + 2)
            XCTAssertFalse(emptyResult.exists)
            XCTAssertTrue(reads().allSatisfy { $0.method == "GET" && $0.body.isEmpty })
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentUpdateThemeInBothAppearances() throws {
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let draft = ##"""
        {
          "colorScheme": "dark",
          "primaryColor": "#8C63F1",
          "customAccent": "outline"
        }
        """##
        let expected = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(draft.utf8)) as? [String: String])

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let explorer = app.buttons["detail.endpointExplorer"]
            reveal(explorer, in: app)
            explorer.tap()
            let destination = app.buttons["endpointCatalog.row.POST /api/theme"]
            reveal(destination, in: app)
            destination.tap()

            let title = app.staticTexts["endpoint.updateTheme.title"]
            let request = app.staticTexts["endpoint.updateTheme.request"]
            let editor = app.textViews["endpoint.json"]
            let review = app.buttons["endpoint.send"]
            let summary = app.staticTexts["endpoint.theme.summary"]
            let scheme = app.staticTexts["endpoint.theme.scheme.value"]
            let primary = app.staticTexts["endpoint.theme.primary.value"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(request.label, "POST /api/theme")
            XCTAssertFalse(summary.exists)
            XCTAssertTrue(review.isEnabled)

            editor.tap()
            editor.typeKey("a", modifierFlags: .command)
            editor.typeText(draft)
            app.buttons["endpoint.keyboardDone"].tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
            XCTAssertTrue(summary.waitForExistence(timeout: 5))
            XCTAssertEqual(summary.label, "Staged appearance")
            XCTAssertEqual(scheme.label, "Dark")
            XCTAssertEqual(primary.label, "#8C63F1")
            XCTAssertEqual(review.label, "Review theme update")
            XCTAssertGreaterThanOrEqual(review.frame.height.rounded(), 44)
            for element in [title, editor, review, summary, scheme, primary, app.buttons["Request options"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertTrue(server.writes.isEmpty)
            saveScreenshot("178-iphone-update-theme-\(appearance)", app: app)

            review.tap()
            let dialog = app.navigationBars["Review before sending"]
            let body = app.staticTexts["confirmation.body"]
            let method = app.staticTexts["confirmation.methodAndPath"]
            let address = app.staticTexts["confirmation.target.address"]
            let acknowledge = app.switches["confirmation.understood"]
            let token = app.textFields["confirmation.token"]
            let apply = app.buttons["confirmation.apply"]
            let cancel = dialog.buttons["confirmation.cancel"]
            XCTAssertTrue(dialog.waitForExistence(timeout: 5))
            XCTAssertTrue(body.exists)
            XCTAssertEqual(try JSONSerialization.jsonObject(with: Data(body.label.utf8)) as? [String: String], expected)
            XCTAssertEqual(method.label, "POST /api/theme")
            XCTAssertEqual(address.label, "127.0.0.1:\(port)")
            XCTAssertFalse(apply.isEnabled)
            for element in [body, method, address, acknowledge, token, apply, cancel] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            saveScreenshot("178-iphone-update-theme-review-\(appearance)", app: app)
            cancel.tap()
            XCTAssertTrue(dialog.waitForNonExistence(timeout: 5))
            XCTAssertEqual(try JSONSerialization.jsonObject(with: Data((editor.value as? String ?? "").utf8)) as? [String: String], expected)
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentReadThemeInBothAppearances() throws {
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let currentTheme = ##"{"colorScheme":"dark","primaryColor":"#8C63F1"}"##
        let path = "/api/theme"

        for appearance in ["dark", "light"] {
            server.setThemeResponse(status: 200, json: currentTheme)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let explorer = app.buttons["detail.endpointExplorer"]
            reveal(explorer, in: app)
            explorer.tap()
            let destination = app.buttons["endpointCatalog.row.GET \(path)"]
            reveal(destination, in: app)
            let reads = { server.journal.filter { $0.path == path } }
            let beforeOpening = reads().count
            destination.tap()

            let title = app.staticTexts["endpoint.theme.title"]
            let request = app.staticTexts["endpoint.theme.request"]
            let send = app.buttons["endpoint.send"]
            let summary = app.staticTexts["endpoint.theme.summary"]
            let scheme = app.staticTexts["endpoint.theme.scheme.value"]
            let primary = app.staticTexts["endpoint.theme.primary.value"]
            let raw = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@",
                "endpoint.theme.rawResponse", "Raw response")).firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(request.label, "GET \(path)")
            XCTAssertEqual(send.label, "Read theme")
            XCTAssertEqual(reads().count, beforeOpening)
            XCTAssertFalse(summary.exists)
            saveScreenshot("177-iphone-read-theme-ready-\(appearance)", app: app)

            send.tap()
            XCTAssertTrue(summary.waitForExistence(timeout: 5))
            XCTAssertEqual(scheme.label, "Dark")
            XCTAssertEqual(primary.label, "#8C63F1")
            XCTAssertEqual(send.label, "Read again")
            XCTAssertGreaterThanOrEqual(send.frame.height.rounded(), 44)
            for element in [title, request, send, summary, scheme, primary, raw, app.buttons["Request options"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            saveScreenshot("177-iphone-read-theme-\(appearance)", app: app)

            raw.tap()
            let rawBody = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "primaryColor")).firstMatch
            XCTAssertTrue(rawBody.waitForExistence(timeout: 5))
            XCTAssertEqual(reads().count, beforeOpening + 1)
            raw.tap()

            if appearance == "dark" {
                server.setThemeResponse(status: 200, json: #"""
                    {"colorScheme":"light","accentColors":{"--primary-color":"#37AF91",
                    "--primary-color-text":"#fff","--highlight-bg":"#11223380","--highlight-text-color":"#abc"}}
                    """#)
                send.tap()
                let legacy = app.staticTexts["endpoint.theme.primaryText.value"]
                XCTAssertTrue(legacy.waitForExistence(timeout: 5))
                XCTAssertEqual(scheme.label, "Light")
                XCTAssertEqual(primary.label, "#37AF91")
                XCTAssertEqual(legacy.label, "#fff")
                XCTAssertEqual(app.staticTexts["endpoint.theme.highlight.value"].label, "#11223380")
                XCTAssertEqual(app.staticTexts["endpoint.theme.highlightText.value"].label, "#abc")

                server.setThemeResponse(status: 200, json: #"{"colorScheme":true,"primaryColor":42}"#)
                send.tap()
                XCTAssertTrue(app.staticTexts["endpoint.theme.unavailable"].waitForExistence(timeout: 5))
                XCTAssertFalse(summary.exists)
                XCTAssertTrue(raw.exists)

                server.setThemeResponse(status: 503, json: #"{"error":"Temporarily unavailable"}"#)
                send.tap()
                XCTAssertTrue(app.staticTexts["endpoint.theme.failure.title"].waitForExistence(timeout: 5))
                XCTAssertEqual(send.label, "Retry read")
                XCTAssertFalse(raw.exists)
                server.setThemeResponse(status: 200, json: currentTheme)
                send.tap()
                XCTAssertTrue(summary.waitForExistence(timeout: 5))
                XCTAssertEqual(reads().count, beforeOpening + 5)
            }
            XCTAssertTrue(reads().allSatisfy { $0.method == "GET" && $0.body.isEmpty })
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentMinerResponseExportFailure() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let logs = "[00:02] INFO  Pool session opened\n[00:08] INFO  Share accepted"
        server.setBufferedLogsResponse(status: 200, text: logs)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion",
                                   "--ui-test-fail-first-miner-export"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let explorer = app.buttons["detail.endpointExplorer"]
            reveal(explorer, in: app)
            explorer.tap()
            let row = app.buttons["endpointCatalog.row.GET /api/system/logs"]
            reveal(row, in: app)
            row.tap()
            let read = app.buttons["endpoint.send"]
            XCTAssertTrue(read.waitForExistence(timeout: 5))
            read.tap()
            let prepare = app.buttons["endpoint.logs.prepareExport"]
            let error = app.staticTexts["endpoint.responseExport.error"]
            let preview = app.descendants(matching: .any)["endpoint.logs.preview"].firstMatch
            let share = app.buttons["Share downloaded logs"]
            XCTAssertTrue(prepare.waitForExistence(timeout: 5))
            let reads = server.journal.filter { $0.path == "/api/system/logs" }.count
            prepare.tap()
            XCTAssertTrue(error.waitForExistence(timeout: 5))
            XCTAssertTrue(error.label.hasPrefix("Device request succeeded, but export could not be prepared:"))
            XCTAssertTrue(app.frame.contains(error.frame) && error.isHittable)
            XCTAssertTrue(prepare.isHittable)
            XCTAssertEqual(preview.label, logs)
            XCTAssertFalse(share.exists)
            saveScreenshot("252-iphone-miner-response-export-failed-\(appearance)", app: app)
            prepare.tap()
            XCTAssertTrue(share.waitForExistence(timeout: 5))
            XCTAssertFalse(error.exists)
            XCTAssertEqual(server.journal.filter { $0.path == "/api/system/logs" }.count, reads)
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentBufferedLogsInBothAppearances() throws {
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let logText = """
        [00:00] INFO  Miner initialized
        [00:02] INFO  Pool session opened
        [00:03] INFO  First job received
        [00:08] INFO  Share accepted
        [00:12] WARN  Pool connection lost
        [00:14] INFO  Pool reconnected
        """
        let path = "/api/system/logs"

        for appearance in ["dark", "light"] {
            server.setBufferedLogsResponse(status: 200, text: logText)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let explorer = app.buttons["detail.endpointExplorer"]
            reveal(explorer, in: app)
            explorer.tap()
            let destination = app.buttons["endpointCatalog.row.GET \(path)"]
            reveal(destination, in: app)
            let reads = { server.journal.filter { $0.path == path } }
            let beforeOpening = reads().count
            destination.tap()

            let title = app.staticTexts["endpoint.logs.title"]
            let request = app.staticTexts["endpoint.logs.request"]
            let send = app.buttons["endpoint.send"]
            let result = app.staticTexts["endpoint.logs.result"]
            let preview = app.descendants(matching: .any)["endpoint.logs.preview"].firstMatch
            let export = app.buttons["endpoint.logs.prepareExport"]
            let share = app.buttons["Share downloaded logs"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(request.label, "GET \(path)")
            XCTAssertEqual(send.label, "Read logs")
            XCTAssertEqual(reads().count, beforeOpening)
            XCTAssertFalse(result.exists)
            saveScreenshot("176-iphone-buffered-logs-ready-\(appearance)", app: app)

            send.tap()
            XCTAssertTrue(result.waitForExistence(timeout: 5))
            XCTAssertEqual(result.label, "Downloaded logs")
            XCTAssertEqual(preview.label, logText)
            XCTAssertEqual(send.label, "Read again")
            XCTAssertGreaterThanOrEqual(send.frame.height.rounded(), 44)
            XCTAssertFalse(share.exists)
            for element in [title, request, send, result, preview, export, app.buttons["Request options"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertEqual(reads().count, beforeOpening + 1)
            saveScreenshot("176-iphone-buffered-logs-\(appearance)", app: app)

            export.tap()
            XCTAssertTrue(share.waitForExistence(timeout: 5))
            XCTAssertEqual(reads().count, beforeOpening + 1)

            // Exercise both a zero-byte and a whitespace-only successful response.
            server.setBufferedLogsResponse(status: 200, text: appearance == "dark" ? " \n\t" : "")
            send.tap()
            let empty = app.staticTexts["endpoint.logs.result"]
            let guidance = app.staticTexts["endpoint.logs.emptyGuidance"]
            XCTAssertTrue(guidance.waitForExistence(timeout: 5))
            XCTAssertEqual(empty.label, "Log buffer is empty")
            XCTAssertEqual(guidance.label, "Read again after the miner records more activity.")
            XCTAssertEqual(send.label, "Read again")
            XCTAssertFalse(preview.exists)
            XCTAssertFalse(share.exists)
            XCTAssertGreaterThanOrEqual(export.frame.height.rounded(), 44)
            for element in [empty, guidance, send, export, app.buttons["Request options"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertLessThanOrEqual(guidance.frame.maxY, app.buttons["Request options"].frame.minY)
            XCTAssertEqual(reads().count, beforeOpening + 2)
            saveScreenshot("211-iphone-buffered-logs-empty-\(appearance)", app: app)

            server.setBufferedLogsResponse(status: 503, text: #"{"error":"Temporarily unavailable"}"#)
            send.tap()
            let failure = app.staticTexts["endpoint.logs.failure.title"]
            let failureGuidance = app.staticTexts["endpoint.logs.failure.guidance"]
            let reason = app.staticTexts["endpoint.logs.failure.error"]
            let target = app.staticTexts["endpoint.logs.target"]
            XCTAssertTrue(failure.waitForExistence(timeout: 5))
            XCTAssertEqual(failure.label, "Log read failed")
            XCTAssertEqual(failureGuidance.label, "Check the miner’s connection, then retry the read.")
            XCTAssertTrue(reason.label.contains("HTTP 503"), reason.label)
            XCTAssertEqual(request.label, "GET \(path)")
            XCTAssertEqual(target.label, "Target · 127.0.0.1:\(port)")
            XCTAssertEqual(send.label, "Retry read")
            XCTAssertFalse(result.exists)
            XCTAssertFalse(export.exists)
            XCTAssertGreaterThanOrEqual(send.frame.height.rounded(), 44)
            for element in [failure, failureGuidance, request, target, reason, send, app.buttons["Request options"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertEqual(reads().count, beforeOpening + 3)
            saveScreenshot("212-iphone-buffered-logs-read-failure-\(appearance)", app: app)

            server.setBufferedLogsResponse(status: 200, text: logText)
            send.tap()
            XCTAssertTrue(preview.waitForExistence(timeout: 5))
            XCTAssertEqual(preview.label, logText)
            XCTAssertFalse(failure.exists)
            XCTAssertEqual(reads().count, beforeOpening + 4)
            XCTAssertTrue(reads().allSatisfy { $0.method == "GET" && $0.body.isEmpty })
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentBestShareScoreboardInBothAppearances() throws {
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let payload = #"""
        [
          {"difficulty":512,"job_id":"low","extranonce2":"00000000","ntime":1760000000,"nonce":"aa55","version_bits":"20000000"},
          {"difficulty":2147483648,"job_id":"high","extranonce2":"00000001","ntime":1760000100,"nonce":"fa00","version_bits":"20000000","coin":"BTC","poolIndex":0},
          {"difficulty":42000000,"job_id":"mid","extranonce2":"00000002","ntime":1760000200,"nonce":"cd11","version_bits":"20000000","coin":"BCH","poolIndex":1}
        ]
        """#
        let path = "/api/system/scoreboard"

        for appearance in ["dark", "light"] {
            server.setScoreboardResponse(status: 404, json: #"{"error":"Fixture is waiting for the scoreboard read"}"#)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let explorer = app.buttons["detail.endpointExplorer"]
            reveal(explorer, in: app)
            explorer.tap()
            let destination = app.buttons["endpointCatalog.row.GET \(path)"]
            reveal(destination, in: app)
            let reads = { server.journal.filter { $0.path == path } }
            let beforeOpening = reads().count
            destination.tap()

            let title = app.staticTexts["endpoint.scoreboard.title"]
            let request = app.staticTexts["endpoint.scoreboard.request"]
            let send = app.buttons["endpoint.send"]
            let results = app.staticTexts["endpoint.scoreboard.results"]
            let status = app.staticTexts["endpoint.scoreboard.status"]
            let raw = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@",
                "endpoint.scoreboard.rawResponse", "Raw response")).firstMatch
            let share = { (rank: Int) in app.descendants(matching: .any)["endpoint.scoreboard.share.\(rank)"].firstMatch }
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(request.label, "GET \(path)")
            XCTAssertEqual(send.label, "Read scoreboard")
            XCTAssertEqual(reads().count, beforeOpening)
            XCTAssertFalse(results.exists)
            saveScreenshot("175-iphone-best-share-scoreboard-ready-\(appearance)", app: app)

            server.setScoreboardResponse(status: 200, json: payload)
            let beforeRead = reads().count
            send.tap()
            XCTAssertTrue(results.waitForExistence(timeout: 5))
            XCTAssertTrue(share(1).label.contains("BTC"))
            XCTAssertTrue(share(1).label.contains("2.15G"), share(1).label)
            XCTAssertTrue(share(2).label.contains("BCH"))
            XCTAssertTrue(share(2).label.contains("42.00M"), share(2).label)
            XCTAssertTrue(share(3).label.contains("512"))
            XCTAssertLessThan(share(1).frame.minY, share(2).frame.minY)
            XCTAssertLessThan(share(2).frame.minY, share(3).frame.minY)
            XCTAssertEqual(send.label, "Read again")
            XCTAssertGreaterThanOrEqual(send.frame.height.rounded(), 44)
            for element in [title, send, results, share(1), share(2), share(3), raw, app.buttons["Request options"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            saveScreenshot("175-iphone-best-share-scoreboard-\(appearance)", app: app)

            raw.tap()
            let rawBody = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "2147483648")).firstMatch
            XCTAssertTrue(rawBody.waitForExistence(timeout: 5))
            XCTAssertEqual(reads().count, beforeRead + 1)
            raw.tap()

            if appearance == "dark" {
                server.setScoreboardResponse(status: 200, json: "[]")
                send.tap()
                XCTAssertTrue(status.waitForExistence(timeout: 5))
                XCTAssertEqual(status.label, "No best shares yet")
                XCTAssertFalse(share(1).exists)

                server.setScoreboardResponse(status: 200, json: #"{"shares":[]}"#)
                send.tap()
                XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", "Scoreboard details unavailable"))
                    .firstMatch.waitForExistence(timeout: 5))
                XCTAssertTrue(raw.exists)

                server.setScoreboardResponse(status: 503, json: #"{"error":"Temporarily unavailable"}"#)
                send.tap()
                let failure = app.staticTexts["endpoint.scoreboard.failure.title"]
                XCTAssertTrue(failure.waitForExistence(timeout: 5))
                XCTAssertEqual(send.label, "Retry read")
                XCTAssertFalse(raw.exists)
                server.setScoreboardResponse(status: 200, json: payload)
                send.tap()
                XCTAssertTrue(results.waitForExistence(timeout: 5))
                XCTAssertEqual(reads().count, beforeRead + 5)
            }
            XCTAssertTrue(reads().allSatisfy { $0.method == "GET" && $0.body.isEmpty })
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentEmptyScoreboardInBothAppearances() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let path = "/api/system/scoreboard"
        let reads = { server.journal.filter { $0.path == path } }

        for appearance in ["light", "dark"] {
            server.setScoreboardResponse(status: 200, json: "[]")
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let explorer = app.buttons["detail.endpointExplorer"]
            reveal(explorer, in: app)
            explorer.tap()
            let destination = app.buttons["endpointCatalog.row.GET \(path)"]
            reveal(destination, in: app)
            destination.tap()

            let send = app.buttons["endpoint.send"]
            let title = app.staticTexts["endpoint.scoreboard.status"]
            let guidance = app.staticTexts["endpoint.scoreboard.statusDetail"]
            let raw = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@",
                "endpoint.scoreboard.rawResponse", "Raw response")).firstMatch
            XCTAssertTrue(send.waitForExistence(timeout: 6))
            XCTAssertEqual(send.label, "Read scoreboard")
            XCTAssertFalse(title.exists)

            let beforeRead = reads().count
            send.tap()
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(title.label, "No best shares yet")
            XCTAssertEqual(guidance.label, "The miner returned an empty scoreboard.")
            XCTAssertEqual(send.label, "Read again")
            XCTAssertFalse(app.staticTexts["endpoint.scoreboard.failure.title"].exists)
            XCTAssertFalse(app.descendants(matching: .any)["endpoint.scoreboard.share.1"].firstMatch.exists)
            XCTAssertEqual(reads().count, beforeRead + 1)
            for element in [title, guidance, send, raw, app.buttons["Request options"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            saveScreenshot("210-iphone-scoreboard-empty-\(appearance)", app: app)

            raw.tap()
            XCTAssertTrue(app.buttons["Prepare export file"].waitForExistence(timeout: 5))
            XCTAssertEqual(reads().count, beforeRead + 1)
            raw.tap()
            server.setScoreboardResponse(status: 200, json: #"{"shares":[]}"#)
            send.tap()
            let unrecognized = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label == %@", "Scoreboard details unavailable"), object: title
            )
            XCTAssertEqual(XCTWaiter.wait(for: [unrecognized], timeout: 5), .completed)
            XCTAssertTrue(raw.exists)
            XCTAssertEqual(reads().count, beforeRead + 2)
            XCTAssertTrue(reads().allSatisfy { $0.method == "GET" && $0.body.isEmpty })
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentDashboardStatisticsInBothAppearances() throws {
        let server = try LoopbackMinerServer()
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        server.setStatisticsResponse(status: 200, json: #"{"columns":["hashrate"],"data":[[1234]]}"#)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let historyPath = "/api/system/statistics"
        let dashboardPath = "\(historyPath)/dashboard"
        let dashboardReads = { server.journal.filter { $0.path == dashboardPath } }
        let historyReads = { server.journal.filter { $0.path == historyPath } }

        for appearance in ["light", "dark"] {
            server.setDashboardStatisticsResponse(status: 404, json: #"{"error":"Dashboard statistics route unavailable"}"#)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let explorer = app.buttons["detail.endpointExplorer"]
            reveal(explorer, in: app)
            explorer.tap()
            let destination = app.buttons["endpointCatalog.row.GET \(dashboardPath)"]
            reveal(destination, in: app)
            let initialDashboardReads = dashboardReads().count
            let initialHistoryReads = historyReads().count
            destination.tap()

            let heading = app.staticTexts["endpoint.dashboardStats.title"]
            let route = app.staticTexts["endpoint.dashboardStats.request"]
            let target = app.staticTexts["endpoint.dashboardStats.target"]
            let send = app.buttons["endpoint.send"]
            let history = app.buttons["endpoint.dashboardStats.openHistory"]
            let compatibility = app.descendants(matching: .any)["endpoint.dashboardStats.compatibility"].firstMatch
            let options = app.buttons["Request options"]
            XCTAssertTrue(heading.waitForExistence(timeout: 5))
            XCTAssertEqual(route.label, "GET \(dashboardPath)")
            XCTAssertTrue(target.label.contains(address))
            XCTAssertEqual(send.label, "Read dashboard statistics")
            XCTAssertEqual(compatibility.label, "Legacy firmware")
            XCTAssertEqual(dashboardReads().count, initialDashboardReads)
            XCTAssertEqual(historyReads().count, initialHistoryReads)
            saveScreenshot("189-iphone-dashboard-statistics-ready-\(appearance)", app: app)

            send.tap()
            let status = app.staticTexts["endpoint.dashboardStats.status"]
            XCTAssertTrue(status.waitForExistence(timeout: 5))
            XCTAssertTrue(status.label.contains("HTTP 404"))
            XCTAssertEqual(compatibility.label, "Dashboard route unavailable")
            XCTAssertEqual(send.label, "Retry read")
            XCTAssertEqual(dashboardReads().count, initialDashboardReads + 1)
            XCTAssertEqual(historyReads().count, initialHistoryReads)
            for element in [heading, route, target, status, send, history, options] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            saveScreenshot("189-iphone-dashboard-statistics-unavailable-\(appearance)", app: app)

            if appearance == "dark" {
                history.tap()
                let historyTitle = app.staticTexts["endpoint.statistics.title"]
                XCTAssertTrue(historyTitle.waitForExistence(timeout: 5))
                XCTAssertEqual(app.staticTexts["endpoint.statistics.request"].label, "GET \(historyPath)")
                XCTAssertEqual(historyReads().count, initialHistoryReads)
                app.buttons["endpoint.send"].tap()
                XCTAssertTrue(app.descendants(matching: .any)["endpoint.statistics.result"].firstMatch.waitForExistence(timeout: 5))
                XCTAssertEqual(historyReads().count, initialHistoryReads + 1)
                app.navigationBars["Statistics history"].buttons.firstMatch.tap()
                XCTAssertTrue(heading.waitForExistence(timeout: 5))

                server.setDashboardStatisticsResponse(status: 503, json: #"{"error":"Temporarily unavailable"}"#)
                send.tap()
                XCTAssertTrue(app.staticTexts["Dashboard statistics read failed"].waitForExistence(timeout: 5))
                XCTAssertFalse(status.exists)
                XCTAssertEqual(dashboardReads().count, initialDashboardReads + 2)
            }

            server.setDashboardStatisticsResponse(status: 200, json: #"{"hashrate":1234,"asicTemp":51,"power":19.5}"#)
            send.tap()
            let result = app.descendants(matching: .any)["endpoint.dashboardStats.result"].firstMatch
            XCTAssertTrue(result.waitForExistence(timeout: 5))
            XCTAssertEqual(result.label, "Dashboard response received")
            XCTAssertEqual(send.label, "Read again")
            XCTAssertFalse(status.exists)
            XCTAssertEqual(dashboardReads().count, initialDashboardReads + (appearance == "dark" ? 3 : 2))
            XCTAssertTrue(dashboardReads().allSatisfy { $0.method == "GET" && $0.body.isEmpty })
            XCTAssertTrue(server.writes.isEmpty)
            saveScreenshot("189-iphone-dashboard-statistics-response-\(appearance)", app: app)

            let raw = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@",
                "endpoint.dashboardStats.rawResponse", "View raw response")).firstMatch
            XCTAssertTrue(raw.isHittable)
            raw.tap()
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "1234")).firstMatch.waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["Prepare export file"].exists)
            app.terminate()
        }
    }

    func testCurrentStatisticsHistoryInBothAppearances() throws {
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let payload = #"{"columns":["hashrate","asicTemp","power"],"data":[[1234,51,19.5]]}"#
        let path = "/api/system/statistics"

        for appearance in ["dark", "light"] {
            server.setStatisticsResponse(status: 200, json: payload)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let explorer = app.buttons["detail.endpointExplorer"]
            reveal(explorer, in: app)
            explorer.tap()
            let destination = app.buttons["endpointCatalog.row.GET \(path)"]
            reveal(destination, in: app)
            let statsReads = { server.journal.filter { $0.path == path } }
            let initialCount = statsReads().count
            destination.tap()

            let heading = app.staticTexts["endpoint.statistics.title"]
            let request = app.staticTexts["endpoint.statistics.request"]
            let target = app.staticTexts["endpoint.statistics.target"]
            let columns = app.textFields["endpoint.columns"]
            let send = app.buttons["endpoint.send"]
            let options = app.buttons["Request options"]
            let result = app.descendants(matching: .any)["endpoint.statistics.result"].firstMatch
            let raw = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@",
                "endpoint.statistics.rawResponse", "View raw response")).firstMatch
            XCTAssertTrue(heading.waitForExistence(timeout: 5))
            XCTAssertEqual(request.label, "GET \(path)")
            XCTAssertTrue(target.label.contains("127.0.0.1:\(port)"))
            XCTAssertEqual(send.label, "Read statistics")
            XCTAssertFalse(raw.exists)
            XCTAssertEqual(statsReads().count, initialCount)
            saveScreenshot("174-iphone-statistics-history-ready-\(appearance)", app: app)

            if appearance == "dark" {
                send.tap()
                XCTAssertTrue(result.waitForExistence(timeout: 5))
                XCTAssertEqual(statsReads().count, initialCount + 1)
                XCTAssertEqual(statsReads().last?.query, [])
            }

            columns.tap()
            columns.typeText("hashrate,asicTemp,power\n")
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
            XCTAssertEqual(columns.value as? String, "hashrate,asicTemp,power")
            options.tap()
            let query = app.textViews["endpoint.query"]
            reveal(query, in: app)
            query.tap()
            query.typeText("limit=2")
            let done = app.buttons["endpoint.keyboardDone"]
            XCTAssertTrue(done.isHittable)
            done.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
            reveal(options, in: app, towardTop: true)
            options.tap()
            reveal(send, in: app, towardTop: true)

            let beforeRead = statsReads().count
            send.tap()
            let readSent = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                statsReads().count == beforeRead + 1 && result.exists && send.isEnabled
            }, object: nil)
            wait(for: [readSent], timeout: 5)
            let expectedQuery = [URLQueryItem(name: "columns", value: "hashrate,asicTemp,power"),
                                 URLQueryItem(name: "limit", value: "2")]
            XCTAssertEqual(statsReads().last?.query, expectedQuery)
            XCTAssertEqual(send.label, "Read again")
            XCTAssertGreaterThanOrEqual(columns.frame.height.rounded(), 44)
            XCTAssertGreaterThanOrEqual(send.frame.height.rounded(), 44)
            for element in [heading, request, target, columns, send, result, raw, options] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            saveScreenshot("174-iphone-statistics-history-\(appearance)", app: app)

            raw.tap()
            let rawBody = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "1234")).firstMatch
            XCTAssertTrue(rawBody.waitForExistence(timeout: 5))
            XCTAssertEqual(statsReads().count, beforeRead + 1)
            raw.tap()

            if appearance == "dark" {
                server.setStatisticsResponse(status: 503, json: #"{"error":"Temporarily unavailable"}"#)
                send.tap()
                let failure = app.staticTexts["endpoint.statistics.failure.title"]
                XCTAssertTrue(failure.waitForExistence(timeout: 5))
                XCTAssertFalse(raw.exists)
                XCTAssertEqual(send.label, "Retry read")
                server.setStatisticsResponse(status: 200, json: payload)
                send.tap()
                XCTAssertTrue(result.waitForExistence(timeout: 5))
                XCTAssertEqual(statsReads().last?.query, expectedQuery)
                XCTAssertEqual(statsReads().count, beforeRead + 3)
            }
            XCTAssertTrue(statsReads().allSatisfy { $0.method == "GET" && $0.body.isEmpty })
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentRemainingEndpointStatesInBothAppearances() throws {
        struct Capture {
            let path: String
            let method: String
            let identifier: String
            let stateID: String
            let stateTitle: String
            let failureTitle: String
            let failureStatus: Int
            let screenshots: (state: String, failure: String)
            let setResponse: (Bool) -> Void

            var route: String { "\(method) \(path)" }
        }

        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let errorJSON = #"{"error":"Temporarily unavailable"}"#
        let captures: [Capture] = [
            .init(path: "/api/system/scoreboard", method: "GET", identifier: "endpoint.scoreboard",
                  stateID: "status", stateTitle: "Scoreboard details unavailable",
                  failureTitle: "Scoreboard read failed", failureStatus: 503,
                  screenshots: ("215-iphone-scoreboard-unrecognized", "216-iphone-scoreboard-read-failure")) {
                server.setScoreboardResponse(status: $0 ? 503 : 200, json: $0 ? errorJSON : #"{"shares":[]}"#)
            },
            .init(path: "/api/theme", method: "GET", identifier: "endpoint.theme",
                  stateID: "unavailable", stateTitle: "Theme details unavailable",
                  failureTitle: "Theme read failed", failureStatus: 503,
                  screenshots: ("217-iphone-theme-unavailable", "218-iphone-theme-read-failure")) {
                server.setThemeResponse(status: $0 ? 503 : 200, json: $0 ? errorJSON : #"{"colorScheme":true,"primaryColor":42}"#)
            },
            .init(path: "/api/system/statistics", method: "GET", identifier: "endpoint.statistics",
                  stateID: "result", stateTitle: "Response received",
                  failureTitle: "Statistics read failed", failureStatus: 503,
                  screenshots: ("219-iphone-statistics-history-empty", "220-iphone-statistics-history-read-failure")) {
                server.setStatisticsResponse(status: $0 ? 503 : 200, json: $0 ? errorJSON : "")
            },
            .init(path: "/api/system/statistics/dashboard", method: "GET", identifier: "endpoint.dashboardStats",
                  stateID: "result", stateTitle: "No content returned",
                  failureTitle: "Dashboard statistics read failed", failureStatus: 503,
                  screenshots: ("221-iphone-dashboard-statistics-empty", "222-iphone-dashboard-statistics-read-failure")) {
                server.setDashboardStatisticsResponse(status: $0 ? 503 : 200, json: $0 ? errorJSON : "")
            },
            .init(path: "/api/system/info", method: "OPTIONS", identifier: "endpoint.preflight",
                  stateID: "noHeaders", stateTitle: "No capability headers reported",
                  failureTitle: "Preflight check failed", failureStatus: 405,
                  screenshots: ("223-iphone-api-preflight-no-headers", "224-iphone-api-preflight-check-failed")) {
                server.setPreflightResponse(status: $0 ? 405 : 204, body: $0 ? errorJSON : "")
            }
        ]

        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        func assertFits(_ elements: [XCUIElement]) {
            for element in elements {
                XCTAssertTrue(element.exists && element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
        }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let explorer = app.buttons["detail.endpointExplorer"]
            reveal(explorer, in: app)
            explorer.tap()

            for capture in captures {
                let destination = app.buttons["endpointCatalog.row.\(capture.route)"]
                reveal(destination, in: app)
                let before = server.journal.count
                destination.tap()
                let heading = app.staticTexts["\(capture.identifier).title"]
                XCTAssertTrue(heading.waitForExistence(timeout: 5))
                let send = app.buttons["endpoint.send"]
                let request = app.staticTexts["\(capture.identifier).request"]
                let target = app.staticTexts["\(capture.identifier).target"]
                let state = app.descendants(matching: .any)["\(capture.identifier).\(capture.stateID)"].firstMatch
                let failure = app.staticTexts["\(capture.identifier).failure.title"]
                let reason = app.staticTexts["\(capture.identifier).failure.error"]
                let options = app.buttons["Request options"]

                capture.setResponse(false)
                send.tap()
                XCTAssertTrue(state.waitForExistence(timeout: 5))
                XCTAssertEqual(state.label, capture.stateTitle)
                XCTAssertEqual(request.label, capture.route)
                XCTAssertEqual(target.label, "Target · \(address)")
                assertFits([heading, request, target, send, state, options])
                if capture.identifier == "endpoint.preflight" {
                    assertFits([app.staticTexts["endpoint.preflight.noBody"]])
                }
                saveScreenshot("\(capture.screenshots.state)-\(appearance)", app: app)

                capture.setResponse(true)
                send.tap()
                XCTAssertTrue(failure.waitForExistence(timeout: 5))
                XCTAssertEqual(failure.label, capture.failureTitle)
                XCTAssertTrue(reason.label.contains("HTTP \(capture.failureStatus)"))
                XCTAssertFalse(state.exists)
                assertFits([heading, request, target, send, failure, reason, options])
                XCTAssertGreaterThanOrEqual(send.frame.height.rounded(), 44)
                if capture.identifier == "endpoint.statistics" {
                    assertFits([app.textFields["endpoint.columns"]])
                }
                saveScreenshot("\(capture.screenshots.failure)-\(appearance)", app: app)

                capture.setResponse(false)
                send.tap()
                XCTAssertTrue(state.waitForExistence(timeout: 5))
                XCTAssertFalse(failure.exists)
                let requests = server.journal.dropFirst(before).filter { $0.path == capture.path && $0.method == capture.method }
                XCTAssertEqual(requests.count, 3)
                XCTAssertTrue(requests.allSatisfy { $0.body.isEmpty })
                XCTAssertTrue(server.writes.isEmpty)
                app.navigationBars.firstMatch.buttons.firstMatch.tap()
                XCTAssertTrue(app.staticTexts["endpointCatalog.title"].waitForExistence(timeout: 5))
            }
            app.terminate()
        }
    }

    func testCurrentEndpointFirmwareFallbacksInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setWebPage(
            #"{"board":"Gamma","asicModel":"BM1370","version":"1.2.0","hashrate":1234,"chipTemp":51,"power":19.5}"#,
            path: "/api/status"
        )
        server.setCgminerReplies([
            "version": #"{"VERSION":[{"PROD":"Avalon A10","CGMiner":"4.11.1"}]}"#,
            "summary": #"{"SUMMARY":[{"MHS 5m":28000000,"Accepted":850,"Elapsed":3600}]}"#,
            "estats": #"{"STATS":[{"ID":"AVA10"}]}"#,
            "pools": #"{"POOLS":[]}"#
        ])
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            for family in ["canaan", "axeForge"] {
                let isCanaan = family == "canaan"
                app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                       "--ui-test-loopback-firmware-family=\(family)",
                                       "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                app.launch()
                openCurrentMiner(app)
                let explorer = app.buttons["detail.endpointExplorer"]
                reveal(explorer, in: app)
                explorer.tap()

                let route = isCanaan ? "GET /api/system/statistics/dashboard" : "OPTIONS /api/system/info"
                let destination = app.buttons["endpointCatalog.row.\(route)"]
                reveal(destination, in: app)
                destination.tap()
                if isCanaan {
                    let status = app.staticTexts["endpoint.dashboardStats.driverUnavailable"]
                    XCTAssertTrue(status.waitForExistence(timeout: 5))
                    XCTAssertEqual(status.label, "Dashboard statistics unavailable")
                    XCTAssertTrue(app.staticTexts["endpoint.dashboardStats.driverUnavailableDetail"].isHittable)
                    XCTAssertFalse(app.buttons["endpoint.send"].exists)
                    saveScreenshot("228-iphone-dashboard-statistics-driver-unavailable-\(appearance)", app: app)
                } else {
                    let before = server.journal.filter { $0.path == "/api/status" }.count
                    app.buttons["endpoint.send"].tap()
                    let status = app.descendants(matching: .any)["endpoint.preflight.firmwareStatus"].firstMatch
                    XCTAssertTrue(status.waitForExistence(timeout: 5))
                    XCTAssertEqual(status.label, "This firmware uses its status API for the check.")
                    let raw = app.buttons.matching(NSPredicate(format: "label == %@", "Response body")).firstMatch
                    for element in [status, raw, app.buttons["endpoint.send"], app.buttons["Request options"]] {
                        XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
                    }
                    XCTAssertEqual(server.journal.filter { $0.method == "GET" && $0.path == "/api/status" }.count, before + 1)
                    XCTAssertFalse(server.journal.contains { $0.method == "OPTIONS" })
                    saveScreenshot("229-iphone-api-preflight-firmware-status-\(appearance)", app: app)
                }
                XCTAssertTrue(server.writes.isEmpty)
                app.terminate()
            }
        }
    }

    func testCurrentSystemInfoReadInBothAppearances() throws {
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setASICResponse(status: 200, json: #"{"ASICModel":"BM1370"}"#)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["dark", "light"] {
            server.setInfoResponse(status: 200, json: toolsFixtureInfo)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let explorer = app.buttons["detail.endpointExplorer"]
            reveal(explorer, in: app)
            explorer.tap()
            let endpoint = app.buttons["endpointCatalog.row.GET /api/system/info"]
            reveal(endpoint, in: app)
            let beforeOpening = server.journal.count
            endpoint.tap()

            XCTAssertTrue(app.staticTexts["endpoint.info.title"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["endpoint.info.request"].label, "GET /api/system/info")
            XCTAssertTrue(app.staticTexts["No response yet"].exists)
            XCTAssertEqual(server.journal.count, beforeOpening)
            let action = app.buttons["endpoint.send"]
            XCTAssertEqual(action.label, "Read system info")
            if appearance == "dark" { server.holdNextInfoRead() }
            action.tap()
            if appearance == "dark" {
                XCTAssertTrue(app.staticTexts["Waiting for the miner"].waitForExistence(timeout: 5))
                XCTAssertFalse(action.isEnabled)
                XCTAssertTrue(server.finishInfoRead(status: 200, json: toolsFixtureInfo))
            }

            let hostname = app.staticTexts["endpoint.info.hostname"]
            XCTAssertTrue(hostname.waitForExistence(timeout: 5))
            XCTAssertEqual(hostname.label, "workshop-gamma")
            XCTAssertEqual(app.staticTexts["endpoint.info.firmware"].label, "v2.13.0")
            XCTAssertEqual(app.staticTexts["endpoint.info.hashrate"].label, "1.23 TH/s")
            XCTAssertEqual(app.staticTexts["endpoint.info.temperature"].label, "51 °C")
            XCTAssertTrue(app.staticTexts["endpoint.info.receivedAt"].label.hasPrefix("Read at"))
            XCTAssertEqual(action.label, "Read again")
            saveScreenshot("58-iphone-\(appearance)", app: app)

            verifySystemInfoFailureAndRetry(app, server: server, appearance: appearance)
            if appearance == "dark" { verifyPartialSystemInfo(app, server: server) }
            verifySystemInfoSummaryUnavailable(app, server: server, appearance: appearance)
            let requests = server.journal.dropFirst(beforeOpening)
            XCTAssertEqual(requests.count, appearance == "dark" ? 6 : 5)
            XCTAssertTrue(requests.allSatisfy { $0.method == "GET" && $0.path == "/api/system/info" && $0.body.isEmpty })
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    private func verifySystemInfoFailureAndRetry(_ app: XCUIApplication, server: LoopbackMinerServer, appearance: String) {
        let action = app.buttons["endpoint.send"]
        let title = app.staticTexts["endpoint.info.failure.title"]
        let guidance = app.staticTexts["endpoint.info.failure.guidance"]
        let reason = app.staticTexts["endpoint.info.failure.error"]
        let request = app.staticTexts["endpoint.info.request"]
        let target = app.staticTexts["endpoint.info.target"]

        server.setInfoResponse(status: 503, json: #"{"error":"Temporarily unavailable"}"#)
        action.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Couldn’t read system info")
        XCTAssertTrue(reason.label.contains("HTTP 503"))
        XCTAssertEqual(request.label, "GET /api/system/info")
        XCTAssertTrue(target.label.contains("127.0.0.1"))
        XCTAssertEqual(action.label, "Retry read")
        for element in [title, guidance, reason, request, target, action] {
            XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
        }
        XCTAssertGreaterThanOrEqual(action.frame.height.rounded(), 44)
        XCTAssertFalse(app.staticTexts["endpoint.info.hostname"].exists)
        XCTAssertFalse(app.buttons["endpoint.info.rawResponse"].exists)
        saveScreenshot("158-iphone-system-info-failure-\(appearance)", app: app)

        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        action.tap()
        let hostname = app.staticTexts["endpoint.info.hostname"]
        XCTAssertTrue(hostname.waitForExistence(timeout: 5))
        XCTAssertEqual(hostname.label, "workshop-gamma")
        XCTAssertFalse(title.exists)
        XCTAssertEqual(action.label, "Read again")
    }

    private func verifyPartialSystemInfo(_ app: XCUIApplication, server: LoopbackMinerServer) {
        let action = app.buttons["endpoint.send"]
        server.setInfoResponse(status: 200, json: #"{"mdnsHostname":"bench-partial","hashRate":0,"power":0,"temp":-1}"#)
        action.tap()
        XCTAssertTrue(app.staticTexts["bench-partial"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["endpoint.info.power"].label, "0.0 W")
        XCTAssertTrue(app.staticTexts["endpoint.info.hashrate"].label.hasPrefix("0"))
        XCTAssertEqual(app.staticTexts["endpoint.info.temperature"].label, "Not reported")
        XCTAssertEqual(app.staticTexts["endpoint.info.firmware"].label, "Not reported")
    }

    private func verifySystemInfoSummaryUnavailable(_ app: XCUIApplication, server: LoopbackMinerServer, appearance: String) {
        let action = app.buttons["endpoint.send"]
        let title = app.staticTexts["endpoint.info.unavailable.title"]
        let guidance = app.staticTexts["endpoint.info.unavailable.guidance"]
        let request = app.staticTexts["endpoint.info.request"]
        let target = app.staticTexts["endpoint.info.target"]
        let raw = app.buttons["endpoint.info.rawResponse"]
        let hostname = app.staticTexts["endpoint.info.hostname"]
        let prepareExport = app.buttons["Prepare export file"]

        server.setInfoResponse(status: 200, json: #"{"status":"custom response"}"#)
        action.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Summary unavailable")
        XCTAssertTrue(guidance.label.contains("couldn’t summarize"))
        XCTAssertEqual(request.label, "GET /api/system/info")
        XCTAssertTrue(target.label.contains("127.0.0.1"))
        XCTAssertEqual(action.label, "Read again")
        XCTAssertEqual(raw.label, "View raw response")
        XCTAssertFalse(hostname.exists)
        XCTAssertFalse(app.staticTexts["endpoint.info.failure.title"].exists)
        XCTAssertFalse(prepareExport.exists)
        for element in [title, guidance, request, target, action, raw, app.buttons["Request options"]] {
            XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
        }
        XCTAssertGreaterThanOrEqual(action.frame.height.rounded(), 44)
        saveScreenshot("170-iphone-system-info-summary-unavailable-\(appearance)", app: app)

        let beforeOpening = server.journal.count
        raw.tap()
        XCTAssertTrue(prepareExport.isHittable)
        let contents = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "custom response")).firstMatch
        let expandedReply = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            contents.exists && contents.frame.height >= 35 && app.frame.contains(contents.frame)
        }, object: nil)
        wait(for: [expandedReply], timeout: 5)
        saveScreenshot("170-iphone-system-info-summary-unavailable-expanded-\(appearance)", app: app)
        if appearance == "dark" {
            prepareExport.tap()
            XCTAssertTrue(app.buttons["Share complete response"].exists)
        }
        XCTAssertEqual(server.journal.count, beforeOpening)

        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        action.tap()
        XCTAssertTrue(hostname.waitForExistence(timeout: 5))
        XCTAssertEqual(hostname.label, "workshop-gamma")
        XCTAssertFalse(title.exists)
        XCTAssertFalse(app.buttons["Share complete response"].exists)
    }

    private func verifyEndpointSearch(_ app: XCUIApplication) {
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        let query = "gEt /api/system/asic"
        search.typeText(query)
        let asic = app.buttons["endpointCatalog.row.GET /api/system/asic"]
        XCTAssertTrue(asic.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["endpointCatalog.count"].label, "1 operation")

        search.typeText(" no-match")
        let clear = app.buttons["endpointCatalog.clear"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
        clear.tap()
        XCTAssertTrue(app.buttons["endpointCatalog.row.GET /api/system/info"].waitForExistence(timeout: 5))
        let cancel = app.buttons["Cancel"].firstMatch
        if cancel.exists { cancel.tap() }
    }

    private func verifyEndpointScopeAndReview(_ app: XCUIApplication) {
        let writes = app.buttons["Writes"]
        XCTAssertTrue(writes.waitForExistence(timeout: 5))
        writes.tap()
        XCTAssertFalse(app.buttons["endpointCatalog.row.GET /api/system/info"].exists)
        XCTAssertTrue(app.staticTexts["Writes always require exact review."].exists)
        let restart = app.buttons["endpointCatalog.row.POST /api/system/restart"]
        reveal(restart, in: app)
        restart.tap()
        let review = app.buttons["endpoint.send"]
        reveal(review, in: app)
        XCTAssertTrue(review.isEnabled)
        review.tap()
        let reviewBar = app.navigationBars["Review before sending"]
        XCTAssertTrue(reviewBar.waitForExistence(timeout: 5))
        let method = app.descendants(matching: .any)["confirmation.methodAndPath"].firstMatch
        reveal(method, in: app)
        XCTAssertEqual(method.label, "POST /api/system/restart")
        let apply = app.buttons["confirmation.apply"]
        reveal(apply, in: app)
        XCTAssertTrue(apply.exists)
        XCTAssertFalse(apply.isEnabled)
        reviewBar.buttons["confirmation.cancel"].tap()
    }

    private func openCurrentMinerSettings(_ app: XCUIApplication) {
        openCurrentMiner(app)
        let settings = app.buttons["detail.previewControls.settings"]
        reveal(settings, in: app)
        settings.tap()
    }

    func openCurrentMiner(_ app: XCUIApplication) {
        let miner = minerCard(named: "Loopback review fixture", in: app)
        XCTAssertTrue(miner.waitForExistence(timeout: 10))
        let connected = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS[c] 'online'"), object: miner
        )
        XCTAssertEqual(XCTWaiter.wait(for: [connected], timeout: 10), .completed)
        reveal(miner, in: app)
        miner.tap()
    }

    private func openCurrentTools(_ app: XCUIApplication) {
        openCurrentMinerSettings(app)
        let tools = app.buttons["settings.preview.tools"]
        reveal(tools, in: app)
        XCTAssertTrue(tools.isHittable)
        tools.tap()
        XCTAssertTrue(app.staticTexts["settings.tools.title"].waitForExistence(timeout: 6))
    }

    private func verifyToolsDestination(
        _ app: XCUIApplication, id: String, title: String, inspect: () -> Void
    ) {
        let link = app.buttons[id]
        reveal(link, in: app, towardTop: id == "settings.customJSON")
        link.tap()
        let navigation = app.navigationBars[title]
        XCTAssertTrue(navigation.waitForExistence(timeout: 5))
        inspect()
        navigation.buttons["BackButton"].tap()
        XCTAssertTrue(app.staticTexts["settings.tools.title"].waitForExistence(timeout: 5))
    }
}
