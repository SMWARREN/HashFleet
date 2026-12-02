import XCTest

extension FleetPageCaptureUITests {
    func testCurrentPoolNetworkDataWithExternalDataOffInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-dashboard-essentials", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()

            openNetworkInsightsFromFleetMenu(in: app)
            let poolNetwork = app.buttons["insights.poolNetworks"]
            reveal(poolNetwork, in: app)
            poolNetwork.tap()

            let bar = app.navigationBars["Pool network data"]
            let status = app.staticTexts["insights.poolNetwork.externalDataOff"]
            let preferences = app.buttons["insights.poolNetwork.externalDataPreferences"]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            for element in [status, preferences, app.staticTexts["Public data · no wallet required"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertGreaterThanOrEqual(preferences.frame.height.rounded(), 44)
            XCTAssertFalse(app.buttons["insights.poolNetwork.refresh"].exists)
            XCTAssertFalse(app.descendants(matching: .any)["insights.poolNetwork.BTC.counts"].firstMatch.exists)
            saveScreenshot("155-iphone-pool-network-data-off-\(appearance)", app: app)

            preferences.tap()
            let prefs = app.navigationBars["Preferences"]
            XCTAssertTrue(prefs.waitForExistence(timeout: 5))
            let toggle = app.switches["preferences.externalData"]
            XCTAssertTrue(toggle.waitForExistence(timeout: 5))
            XCTAssertTrue(toggle.isHittable)
            XCTAssertEqual(toggle.value as? String, "0")
            prefs.buttons["BackButton"].tap()
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            XCTAssertTrue(preferences.isHittable)
            app.terminate()
        }
    }

    func testCurrentPoolNetworkDataInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            let route = app.buttons["dashboard.networkDetails"]
            reveal(route, in: app)
            route.tap()
            let network = app.buttons["insights.poolNetworks"]
            reveal(network, in: app)
            network.tap()

            XCTAssertTrue(app.navigationBars["Pool network data"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["SoloFury network data"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Demo · not live"].exists)
            let refresh = app.buttons["insights.poolNetwork.refresh"]
            XCTAssertTrue(refresh.isEnabled)
            refresh.tap()

            let readings = app.descendants(matching: .any)
            let bitcoin = readings["insights.poolNetwork.BTC.counts"].firstMatch
            XCTAssertTrue(bitcoin.waitForExistence(timeout: 5))
            XCTAssertTrue(bitcoin.label.contains("10 / 20"), bitcoin.debugDescription)
            XCTAssertTrue(readings["insights.poolNetwork.BTC.height"].firstMatch.isHittable)
            XCTAssertFalse(readings["insights.poolNetwork.externalDataOff"].firstMatch.exists)
            saveScreenshot("77-iphone-\(appearance)", app: app)

            let ecash = readings["insights.poolNetwork.XEC.hashrate"].firstMatch
            reveal(ecash, in: app)
            XCTAssertTrue(ecash.isHittable)
            XCTAssertTrue(ecash.label.contains("PH/s"), ecash.debugDescription)
            saveScreenshot("77-iphone-\(appearance)-more", app: app)
            app.terminate()
        }
    }

    func testCurrentCKPoolLookupWithExternalDataOffInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-dashboard-essentials", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openNetworkInsightsFromFleetMenu(in: app)
            let lookup = app.buttons["insights.lookup"]
            reveal(lookup, in: app)
            lookup.tap()

            let bar = app.navigationBars["CKPool lookup"]
            let status = app.staticTexts["poolLookup.externalDataOff"]
            let privacy = app.descendants(matching: .any)["poolLookup.externalDataPrivacy"].firstMatch
            let preferences = app.buttons["poolLookup.externalDataPreferences"]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            for element in [status, privacy, preferences] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertTrue(privacy.label.contains("public Bitcoin payout address") && privacy.label.contains("public IP"))
            XCTAssertGreaterThanOrEqual(preferences.frame.height.rounded(), 44)
            XCTAssertFalse(app.textFields["poolLookup.address"].exists)
            XCTAssertFalse(app.buttons["poolLookup.submit"].exists)
            saveScreenshot("156-iphone-ckpool-data-off-\(appearance)", app: app)

            preferences.tap()
            let prefs = app.navigationBars["Preferences"]
            XCTAssertTrue(prefs.waitForExistence(timeout: 5))
            let toggle = app.switches["preferences.externalData"]
            XCTAssertTrue(toggle.waitForExistence(timeout: 5))
            XCTAssertTrue(toggle.isHittable)
            XCTAssertEqual(toggle.value as? String, "0")
            prefs.buttons["BackButton"].tap()
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            XCTAssertTrue(preferences.isHittable)
            app.terminate()
        }
    }

    func testCurrentEmptyConnectedPoolStatsInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-dashboard-essentials", "--ui-test-reduce-motion",
                                   "--ui-test-empty-connected-pools", "--ui-test-discovery=empty"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openNetworkInsightsFromFleetMenu(in: app)
            let poolStats = app.buttons["insights.poolHub"]
            reveal(poolStats, in: app)
            poolStats.tap()

            let heading = app.staticTexts["poolHub.empty.title"]
            let providers = app.descendants(matching: .any)["poolHub.empty.providers"].firstMatch
            let add = app.buttons["poolHub.empty.addMiner"]
            XCTAssertTrue(heading.waitForExistence(timeout: 5))
            XCTAssertEqual(heading.label, "No pools to show yet")
            for element in [heading, providers, add] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertTrue(providers.label.contains("CKPool, SoloFury, and SoloPool"))
            XCTAssertGreaterThanOrEqual(add.frame.height.rounded(), 44)
            saveScreenshot("157-iphone-empty-connected-pools-\(appearance)", app: app)

            add.tap()
            let addPage = app.navigationBars["Add a miner"]
            XCTAssertTrue(addPage.waitForExistence(timeout: 5))
            app.buttons["addMiner.dismiss"].tap()
            XCTAssertTrue(addPage.waitForNonExistence(timeout: 5))
            XCTAssertTrue(add.isHittable)
            app.terminate()
        }
    }

    private func openNetworkInsightsFromFleetMenu(in app: XCUIApplication) {
        let menu = app.buttons["dashboard.headerLogoButton"]
        XCTAssertTrue(menu.waitForExistence(timeout: 8))
        menu.tap()
        let tools = app.buttons["sidebar.moreTools"]
        reveal(tools, in: app)
        tools.tap()
        let network = app.buttons["sidebar.destination.network"]
        reveal(network, in: app)
        network.tap()
    }

    func testCurrentCKPoolLookupInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            let route = app.buttons["dashboard.networkDetails"]
            reveal(route, in: app)
            route.tap()
            let lookup = app.buttons["insights.lookup"]
            reveal(lookup, in: app)
            lookup.tap()

            let bar = app.navigationBars["CKPool lookup"]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            let field = app.textFields["poolLookup.address"]
            XCTAssertTrue(field.isHittable)
            let submit = app.buttons["poolLookup.submit"]
            XCTAssertFalse(submit.isEnabled)
            XCTAssertTrue(app.staticTexts["Address lookup is disabled in demo. No address is sent."].exists)
            XCTAssertTrue(app.descendants(matching: .any)["poolLookup.privacy"].firstMatch.exists)
            saveScreenshot("76-iphone-\(appearance)", app: app)

            field.tap()
            field.typeText("sample-payout-address\n")
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
            XCTAssertEqual(field.value as? String, "sample-payout-address")
            XCTAssertFalse(submit.isEnabled)
            XCTAssertFalse(app.descendants(matching: .any)["poolLookup.result"].exists)

            bar.buttons["BackButton"].tap()
            reveal(lookup, in: app)
            lookup.tap()
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            XCTAssertNotNil(field.placeholderValue)
            XCTAssertEqual(field.value as? String, field.placeholderValue)
            app.terminate()
        }
    }

    func testCurrentCKPoolLookupResultsInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }
        let scenarios = [
            ("found", "CKPool account", "225"),
            ("not-found", "No CKPool statistics found for this address.", "226"),
            ("unavailable", "Lookup unavailable", "227")
        ]

        for appearance in ["light", "dark"] {
            for (scenario, title, number) in scenarios {
                app.launchArguments = ["--ui-testing", "--ui-test-dashboard-essentials", "--ui-test-reduce-motion",
                                       "--ui-test-ckpool-lookup=\(scenario)"]
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                app.launch()

                openNetworkInsightsFromFleetMenu(in: app)
                let lookup = app.buttons["insights.lookup"]
                reveal(lookup, in: app)
                lookup.tap()
                let bar = app.navigationBars["CKPool lookup"]
                XCTAssertTrue(bar.waitForExistence(timeout: 5))

                let field = app.textFields["poolLookup.address"]
                let submit = app.buttons["poolLookup.submit"]
                let result = app.staticTexts[title]
                XCTAssertFalse(submit.isEnabled)
                XCTAssertFalse(result.exists)
                field.tap()
                // The genesis address is a public test vector. This fixture intercepts all lookups.
                field.typeText("1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa\n")
                XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
                XCTAssertTrue(submit.isEnabled)
                submit.tap()
                XCTAssertTrue(result.waitForExistence(timeout: 5))
                XCTAssertTrue(result.isHittable && app.frame.contains(result.frame))
                XCTAssertFalse(submit.isEnabled)
                if scenario == "found" {
                    XCTAssertTrue(app.staticTexts["Rolling hashrate"].isHittable)
                    XCTAssertTrue(app.staticTexts["Workers & shares"].isHittable)
                }
                saveScreenshot("\(number)-iphone-ckpool-\(scenario)-\(appearance)", app: app)

                bar.buttons["BackButton"].tap()
                reveal(lookup, in: app)
                lookup.tap()
                XCTAssertTrue(field.waitForExistence(timeout: 5))
                XCTAssertEqual(field.value as? String, field.placeholderValue)
                XCTAssertFalse(result.exists)
                app.terminate()
            }
        }
    }

    func testCurrentPoolsSettingsInBothViewsAndAppearances() throws {
        continueAfterFailure = false
        let server = try LoopbackMinerServer()
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        server.setInfoResponse(status: 200, json: try capturePoolsFixture(primaryPort: 3333))
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["dark", "light"] {
            for mode in ["full", "essentials"] {
                let essentials = mode == "essentials"
                app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                       "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
                if essentials { app.launchArguments.append("--ui-test-dashboard-essentials") }
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                app.launch()
                openPoolsCapture(app)

                for (role, endpoint) in [("primary", "stratum.ckpool.org:3333"), ("fallback", "bch.solofury.com:7070")] {
                    let id = essentials ? "settings.pools.\(role)" : "settings.pools.overview.\(role)"
                    let card = essentials ? app.buttons[id] : app.descendants(matching: .any)[id].firstMatch
                    XCTAssertTrue(card.waitForExistence(timeout: 5))
                    XCTAssertTrue(card.label.contains(endpoint), card.label)
                    XCTAssertTrue(card.isHittable)
                }
                if essentials {
                    XCTAssertFalse(app.buttons["settings.pools.guidedSetup"].exists)
                } else {
                    XCTAssertTrue(app.buttons["settings.pools.guidedSetup"].isHittable)
                    XCTAssertFalse(app.buttons["settings.pools.review"].isEnabled)
                }
                saveScreenshot("28-iphone-\(mode)-\(appearance)", app: app)
                if essentials {
                    try capturePoolEditors(app, server: server, appearance: appearance)
                } else if appearance == "light" {
                    app.buttons["settings.pools.guidedSetup"].tap()
                    XCTAssertTrue(app.navigationBars["Guided Pool Setup"].waitForExistence(timeout: 5))
                    XCTAssertTrue(server.writes.isEmpty)
                }
                app.terminate()
            }
        }
    }

    func testCurrentGuidedPoolSetupInBothAppearances() throws {
        continueAfterFailure = false
        let server = try LoopbackMinerServer()
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        server.setInfoResponse(status: 200, json: try capturePoolsFixture(primaryPort: 3333))
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openPoolsCapture(app)
            let guided = app.buttons["settings.pools.guidedSetup"]
            reveal(guided, in: app)
            guided.tap()

            let title = app.staticTexts["miningSetup.title"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["miningSetup.usePreset.solo.ckpool.btc"].isHittable)
            saveScreenshot("29-iphone-solo-\(appearance)", app: app)

            let mode = app.segmentedControls["miningSetup.modePicker"]
            mode.buttons["Shared"].tap()
            let ocean = app.buttons["miningSetup.usePreset.shared.ocean.btc"]
            XCTAssertTrue(ocean.waitForExistence(timeout: 5) && ocean.isHittable)
            XCTAssertFalse(app.buttons["miningSetup.usePreset.solo.ckpool.btc"].exists)
            saveScreenshot("29-iphone-shared-\(appearance)", app: app)

            verifyGuidedPoolFilteringAndDraft(app, ocean: ocean, server: server, appearance: appearance)
            app.terminate()
        }
    }

    private func verifyGuidedPoolFilteringAndDraft(
        _ app: XCUIApplication, ocean: XCUIElement, server: LoopbackMinerServer, appearance: String
    ) {
        let picker = app.buttons["miningSetup.coinPicker"]
        picker.tap()
        app.buttons["DGB · DigiByte"].tap()
        let empty = app.staticTexts["No shared presets for DGB"]
        XCTAssertTrue(empty.waitForExistence(timeout: 5))
        XCTAssertFalse(ocean.exists)
        let guidance = app.staticTexts["Enter a Stratum V1 endpoint manually in the Pools connection form."]
        XCTAssertTrue(app.frame.contains(empty.frame))
        XCTAssertTrue(guidance.isHittable && app.frame.contains(guidance.frame))
        XCTAssertFalse(app.scrollViews.containing(.staticText, identifier: empty.label).firstMatch.exists)
        saveScreenshot("iphone-guided-pool-no-shared-presets-\(appearance)", app: app)
        app.segmentedControls["miningSetup.modePicker"].buttons["Solo"].tap()
        let digiByte = app.buttons["miningSetup.usePreset.solo.solopool.dgb"]
        XCTAssertTrue(digiByte.waitForExistence(timeout: 5))
        reveal(digiByte, in: app)
        digiByte.tap()

        let pools = app.staticTexts["settings.pools.title"]
        XCTAssertTrue(pools.waitForExistence(timeout: 5))
        let host = app.textFields["settings.pools.server"]
        reveal(host, in: app)
        XCTAssertEqual(host.value as? String, "us1.solopool.org")
        XCTAssertEqual(app.textFields["settings.pools.port"].value as? String, "8004")
        let review = app.buttons["settings.pools.review"]
        reveal(review, in: app)
        XCTAssertFalse(review.isEnabled)
        XCTAssertTrue(server.writes.isEmpty)
    }

    private func openPoolsCapture(_ app: XCUIApplication) {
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
        let pools = app.buttons["settings.preview.pools"]
        XCTAssertTrue(pools.waitForExistence(timeout: 6))
        pools.tap()
        XCTAssertTrue(app.staticTexts["settings.pools.title"].waitForExistence(timeout: 6))
    }

    private func capturePoolEditors(_ app: XCUIApplication, server: LoopbackMinerServer, appearance: String) throws {
        let review = app.buttons["settings.pool.review"]
        let port = app.textFields["settings.pool.port"]
        let password = app.secureTextFields["settings.pool.password"]
        let fallback = app.buttons["settings.pools.fallback"]
        fallback.tap()
        let backupBar = app.navigationBars["Fallback pool"]
        XCTAssertTrue(backupBar.waitForExistence(timeout: 6))
        XCTAssertEqual(app.textFields["settings.pool.server"].value as? String, "bch.solofury.com")
        XCTAssertEqual(password.placeholderValue, "Leave blank to keep it")
        XCTAssertFalse(review.isEnabled)
        stagePoolPort(port, in: app, from: "7070", to: "7071")
        XCTAssertTrue(review.isHittable && review.isEnabled)
        saveScreenshot("109-iphone-pool-editor-backup-\(appearance)", app: app)
        XCTAssertTrue(server.writes.isEmpty)
        password.tap()
        let testPassword = "loopback-review-secret"
        password.typeText(testPassword)
        app.buttons["settings.pool.keyboardDone"].tap()
        openPoolReview(app, role: "Fallback pool", current: "bch.solofury.com:7070",
                       requested: "bch.solofury.com:7071", passwordAction: "Replace saved password")
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", testPassword)).firstMatch.exists)
        saveScreenshot("110-iphone-pool-review-backup-\(appearance)", app: app)
        cancelPoolReview(app)
        XCTAssertTrue(server.writes.isEmpty)
        backupBar.buttons["BackButton"].tap()
        let skipPasswordSave = app.sheets["Save Password?"].buttons["Not Now"]
        if skipPasswordSave.waitForExistence(timeout: 2) { skipPasswordSave.tap() }
        let primary = app.buttons["settings.pools.primary"]
        XCTAssertTrue(primary.wait(for: \.isHittable, toEqual: true, timeout: 6))
        primary.tap()

        stagePoolPort(port, in: app, from: "3333", to: "4444")
        XCTAssertTrue(review.isHittable && review.isEnabled)
        saveScreenshot("109-iphone-pool-editor-primary-\(appearance)", app: app)
        openPoolReview(app, role: "Primary pool", current: "stratum.ckpool.org:3333",
                       requested: "stratum.ckpool.org:4444", passwordAction: "Keep saved password")
        saveScreenshot("110-iphone-pool-review-primary-\(appearance)", app: app)
        XCTAssertTrue(server.writes.isEmpty)
        cancelPoolReview(app)
        XCTAssertEqual(port.value as? String, "4444")
        XCTAssertTrue(server.writes.isEmpty)

        if appearance == "dark" {
            review.tap()
            XCTAssertTrue(app.navigationBars["Review pool changes"].waitForExistence(timeout: 5))
            server.setInfoResponse(status: 200, json: try capturePoolsFixture(primaryPort: 5555))
            let confirm = app.buttons["settings.pool.confirm"]
            confirm.tap()
            let failure = app.descendants(matching: .any)["settings.pool.reviewError"].firstMatch
            XCTAssertTrue(failure.waitForExistence(timeout: 8))
            XCTAssertTrue(failure.label.contains("Nothing was sent"))
            XCTAssertFalse(confirm.isEnabled)
            XCTAssertTrue(server.writes.isEmpty)
            cancelPoolReview(app)
            server.setInfoResponse(status: 200, json: try capturePoolsFixture(primaryPort: 3333))
            return
        }
        server.acceptPoolWrite(readbackJSON: try capturePoolsFixture(primaryPort: 4444))
        review.tap()
        app.buttons["settings.pool.confirm"].tap()
        let receipt = app.descendants(matching: .any)["settings.pool.saved"].firstMatch
        XCTAssertTrue(receipt.waitForExistence(timeout: 10))
        XCTAssertEqual(server.writes.count, 1)
        let write = try XCTUnwrap(server.writes.first)
        XCTAssertEqual(write.method, "PATCH")
        XCTAssertEqual(write.path, "/api/system")
        let payload = try XCTUnwrap(JSONSerialization.jsonObject(with: write.body) as? [String: Any])
        XCTAssertEqual(Set(payload.keys), ["pools"])
        let records = try XCTUnwrap(payload["pools"] as? [[String: Any]])
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records.first?["id"] as? Int, 0)
        XCTAssertEqual(records.first?["stratumPort"] as? Int, 4444)
    }

    private func openPoolReview(
        _ app: XCUIApplication, role: String, current: String, requested: String, passwordAction: String
    ) {
        app.buttons["settings.pool.review"].tap()
        XCTAssertTrue(app.navigationBars["Review pool changes"].waitForExistence(timeout: 6))
        XCTAssertEqual(app.staticTexts["settings.pool.reviewRole"].label, role)
        XCTAssertEqual(app.staticTexts["settings.pool.reviewTarget"].label, "Loopback review fixture")
        XCTAssertTrue(app.descendants(matching: .any)["settings.pool.currentAddress"].firstMatch.label.contains(current))
        XCTAssertTrue(app.descendants(matching: .any)["settings.pool.requestedAddress"].firstMatch.label.contains(requested))
        XCTAssertTrue(app.descendants(matching: .any)["settings.pool.passwordChange"].firstMatch.label.contains(passwordAction))
        XCTAssertTrue(app.buttons["settings.pool.confirm"].isHittable)
    }

    private func cancelPoolReview(_ app: XCUIApplication) {
        app.buttons["settings.pool.cancelReview"].tap()
        XCTAssertTrue(app.navigationBars["Review pool changes"].waitForNonExistence(timeout: 5))
    }

    private func stagePoolPort(_ port: XCUIElement, in app: XCUIApplication, from old: String, to new: String) {
        XCTAssertTrue(port.waitForExistence(timeout: 6))
        XCTAssertEqual(port.value as? String, old)
        port.tap()
        port.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + new)
        XCTAssertEqual(port.value as? String, new)
        app.buttons["settings.pool.keyboardDone"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
    }

    private func capturePoolsFixture(primaryPort: Int) throws -> String {
        func pool(id: Int, host: String, port: Int) -> [String: Any] {
            ["id": id, "stratumURL": host, "stratumPort": port, "stratumUser": "sample.worker",
             "stratumPassword": "*****", "stratumProtocol": "SV1", "stratumSuggestedDifficulty": 32,
             "stratumExtranonceSubscribe": true, "stratumTLS": 1, "stratumCert": "",
             "stratumDecodeCoinbase": true, "stratumShareWarning": false, "stratumV2ChannelType": "extended",
             "stratumV2AuthorityPubkey": "", "stratumV2RequireAuth": false, "rotationEnabled": false, "rotationWeight": 7]
        }
        let info: [String: Any] = [
            "hostname": "workshop-gamma", "version": "v2.13.0", "macAddr": "02:00:00:00:00:01",
            "ASICModel": "BM1370", "hashRate": 1234, "power": 19.5, "temp": 51, "fanspeed": 65, "fanrpm": 4200,
            "voltage": 5000, "coreVoltage": 1100, "frequency": 500, "uptimeSeconds": 1200,
            "isUsingFallbackStratum": false, "primaryPoolIndex": 0, "secondaryPoolIndex": 1,
            "stratumURL": "stratum.ckpool.org", "fallbackStratumURL": "bch.solofury.com",
            "pools": [pool(id: 0, host: "stratum.ckpool.org", port: primaryPort),
                      pool(id: 1, host: "bch.solofury.com", port: 7070)]
        ]
        return try XCTUnwrap(String(bytes: JSONSerialization.data(withJSONObject: info), encoding: .utf8))
    }
}
