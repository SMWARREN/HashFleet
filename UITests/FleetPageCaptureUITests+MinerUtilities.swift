import XCTest

extension FleetPageCaptureUITests {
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

    func openRenameSheet(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["detail.manageMiner"].tap()
        app.buttons["detail.rename.menu"].firstMatch.tap()
        let name = app.textFields["minerRename.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        return name
    }

    func replaceRenameDraft(_ draft: String, in name: XCUIElement) {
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
        server.setInfoResponse(status: 200, json: (String(bytes: fixture, encoding: .utf8) ?? ""))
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
}
