import XCTest

extension FleetPageCaptureUITests {
    func testCurrentQuickCommandFailureInBothAppearances() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        server.holdMiningActions()
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-dashboard-essentials",
                                   "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let pause = app.buttons["detail.quick.pause"]
            let resume = app.buttons["detail.quick.resume"]
            reveal(pause, in: app)
            XCTAssertTrue(pause.isHittable && pause.isEnabled)
            let before = server.writes.count
            pause.tap()
            let received = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in server.hasPendingMiningAction }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [received], timeout: 5), .completed)

            let title = app.staticTexts["detail.commandFailure.title"]
            XCTAssertFalse(title.exists)
            XCTAssertTrue(server.finishMiningAction(accept: false))
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(title.label, "Miner command not confirmed")
            let device = app.descendants(matching: .any)["detail.commandFailure.device"].firstMatch
            let target = app.staticTexts["detail.commandFailure.address"]
            let message = app.staticTexts["detail.commandFailure.message"]
            let done = app.buttons["detail.commandFailure.done"]
            XCTAssertTrue(device.label.contains("Loopback review fixture"))
            XCTAssertEqual(target.label, address)
            XCTAssertTrue(message.label.contains("pause mining"))
            XCTAssertTrue(message.label.contains("HTTP 404"))
            XCTAssertTrue(done.isHittable)
            XCTAssertLessThanOrEqual(done.frame.maxY, app.frame.maxY)
            for element in [title, device, target, message] {
                XCTAssertGreaterThan(element.frame.height, 0)
                XCTAssertLessThanOrEqual(element.frame.maxY, done.frame.minY)
            }
            saveScreenshot("133-iphone-quick-command-failure-\(appearance)", app: app)
            done.tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5))
            XCTAssertFalse(pause.isEnabled)
            XCTAssertTrue(resume.isEnabled)
            let writes = Array(server.writes.dropFirst(before))
            XCTAssertEqual(writes.map(\.method), ["POST"])
            XCTAssertEqual(writes.map(\.path), ["/api/system/pause"])
            XCTAssertTrue(writes.allSatisfy { $0.body.isEmpty })
            app.terminate()
        }
    }

    func testCurrentSharedWriteReviewInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        server.setASICResponse(status: 200, json: #"{"ASICModel":"BM1370"}"#)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let explorer = app.buttons["detail.endpointExplorer"]
            reveal(explorer, in: app)
            explorer.tap()
            let writes = app.buttons["Writes"]
            XCTAssertTrue(writes.waitForExistence(timeout: 5))
            writes.tap()
            let pause = app.buttons["endpointCatalog.row.POST /api/system/pause"]
            reveal(pause, in: app)
            pause.tap()
            let title = app.staticTexts["endpoint.pause.title"]
            let target = app.staticTexts["endpoint.pause.address"]
            let hostname = app.staticTexts["endpoint.pause.hostname"]
            let review = app.buttons["endpoint.send"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(target.label, address)
            XCTAssertEqual(hostname.label, "workshop-gamma")
            XCTAssertEqual(review.label, "Review pause request")
            XCTAssertGreaterThanOrEqual(review.frame.height.rounded(), 44)
            for element in [title, target, hostname, review, app.staticTexts["Hashing will stop"], app.buttons["Request options"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            let previousWrites = server.writes.count
            saveScreenshot("182-iphone-pause-mining-\(appearance)", app: app)
            review.tap()

            let bar = app.navigationBars["Review before sending"]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Pause mining?"].exists)
            XCTAssertEqual(app.staticTexts["confirmation.target.name"].label, "Loopback review fixture")
            XCTAssertEqual(app.staticTexts["confirmation.target.address"].label, address)
            XCTAssertFalse(review.isHittable)
            let send = app.buttons["confirmation.apply"]
            XCTAssertEqual(send.label, "Send pause request")
            XCTAssertFalse(send.isEnabled)
            let method = app.staticTexts["confirmation.methodAndPath"]
            XCTAssertTrue(method.waitForExistence(timeout: 5))
            XCTAssertEqual(method.label, "POST /api/system/pause")
            let body = app.staticTexts["confirmation.body"]
            let cancel = bar.buttons["confirmation.cancel"]
            XCTAssertEqual(body.label, "No request body")
            for element in [app.staticTexts["confirmation.actionTitle"], app.staticTexts["confirmation.target.address"],
                            method, body, app.switches["confirmation.understood"], app.textFields["confirmation.token"], send, cancel] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertEqual(server.writes.count, previousWrites)
            saveScreenshot("119-iphone-write-review-\(appearance)", app: app)
            saveScreenshot("182-iphone-pause-mining-review-\(appearance)", app: app)

            cancel.tap()
            XCTAssertTrue(bar.waitForNonExistence(timeout: 5))
            XCTAssertEqual(server.writes.count, previousWrites)
            if appearance == "dark" {
                reveal(review, in: app)
                review.tap()
                XCTAssertTrue(bar.waitForExistence(timeout: 5))
                try verifySharedWriteAuthorization(app, server: server, previousWrites: previousWrites)
            }
            app.terminate()
        }
    }

    func testCurrentResumeMiningInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        var info = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(toolsFixtureInfo.utf8)) as? [String: Any])
        info["miningPaused"] = true
        let pausedInfo = (String(bytes: try JSONSerialization.data(withJSONObject: info), encoding: .utf8) ?? "")
        server.setInfoResponse(status: 200, json: pausedInfo)
        server.holdMiningActions()
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let explorer = app.buttons["detail.endpointExplorer"]
            reveal(explorer, in: app)
            explorer.tap()
            let writes = app.buttons["Writes"]
            XCTAssertTrue(writes.waitForExistence(timeout: 5))
            writes.tap()
            let resume = app.buttons["endpointCatalog.row.POST /api/system/resume"]
            reveal(resume, in: app)
            resume.tap()

            let title = app.staticTexts["endpoint.resume.title"]
            let target = app.staticTexts["endpoint.resume.address"]
            let reportedState = app.staticTexts["endpoint.resume.paused"]
            let review = app.buttons["endpoint.send"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(target.label, address)
            XCTAssertEqual(app.staticTexts["endpoint.resume.hostname"].label, "workshop-gamma")
            XCTAssertEqual(reportedState.label, "Miner reports mining paused")
            XCTAssertEqual(review.label, "Review resume request")
            XCTAssertGreaterThanOrEqual(review.frame.height.rounded(), 44)
            for element in [title, target, reportedState, review, app.buttons["Request options"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            let previousWrites = server.writes.count
            saveScreenshot("183-iphone-resume-mining-\(appearance)", app: app)
            review.tap()

            let bar = app.navigationBars["Review before sending"]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            let action = app.staticTexts["confirmation.actionTitle"]
            let reviewedAddress = app.staticTexts["confirmation.target.address"]
            let method = app.staticTexts["confirmation.methodAndPath"]
            let body = app.staticTexts["confirmation.body"]
            let send = app.buttons["confirmation.apply"]
            let cancel = bar.buttons["confirmation.cancel"]
            XCTAssertEqual(action.label, "Resume mining?")
            XCTAssertEqual(reviewedAddress.label, address)
            XCTAssertEqual(method.label, "POST /api/system/resume")
            XCTAssertEqual(body.label, "No request body")
            XCTAssertEqual(send.label, "Send resume request")
            XCTAssertFalse(send.isEnabled)
            for element in [action, reviewedAddress, method, body, app.switches["confirmation.understood"],
                            app.textFields["confirmation.token"], send, cancel] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertEqual(server.writes.count, previousWrites)
            saveScreenshot("183-iphone-resume-mining-review-\(appearance)", app: app)
            cancel.tap()
            XCTAssertTrue(bar.waitForNonExistence(timeout: 5))
            XCTAssertEqual(server.writes.count, previousWrites)

            if appearance == "dark" {
                review.tap()
                XCTAssertTrue(bar.waitForExistence(timeout: 5))
                sendReviewedWrite(app, server: server, previousWrites: previousWrites)
                let pending = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in server.hasPendingMiningAction }, object: nil)
                XCTAssertEqual(XCTWaiter.wait(for: [pending], timeout: 5), .completed)
                let sent = try XCTUnwrap(server.writes.last)
                XCTAssertEqual(server.writes.count, previousWrites + 1)
                XCTAssertEqual(sent.method, "POST")
                XCTAssertEqual(sent.path, "/api/system/resume")
                XCTAssertTrue(sent.body.isEmpty)

                info["miningPaused"] = false
                let activeInfo = (String(bytes: try JSONSerialization.data(withJSONObject: info), encoding: .utf8) ?? "")
                server.setInfoResponse(status: 200, json: activeInfo)
                XCTAssertTrue(server.finishMiningAction())
                let completion = app.staticTexts["endpoint.result.title"]
                XCTAssertTrue(completion.waitForExistence(timeout: 10))
                XCTAssertEqual(completion.label, "Request accepted")
                XCTAssertEqual(app.staticTexts["endpoint.result.message"].label,
                               "Check this miner’s hashrate to confirm it has started hashing again.")
                app.buttons["endpoint.result.done"].tap()
                XCTAssertTrue(reportedState.waitForNonExistence(timeout: 5))
                XCTAssertEqual(server.writes.count, previousWrites + 1)
            }
            app.terminate()
        }
    }

    func testCurrentDismissBlockFoundInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        server.enableBlockFoundAlert(count: 3)
        server.setASICResponse(status: 200, json: #"{"ASICModel":"BM1370"}"#)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let path = "/api/system/blockFound/dismiss"

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let explorer = app.buttons["detail.endpointExplorer"]
            reveal(explorer, in: app)
            explorer.tap()
            let writes = app.buttons["Writes"]
            XCTAssertTrue(writes.waitForExistence(timeout: 5))
            writes.tap()
            let destination = app.buttons["endpointCatalog.row.POST \(path)"]
            reveal(destination, in: app)
            destination.tap()

            let title = app.staticTexts["endpoint.dismissBlockFound.title"]
            let target = app.staticTexts["endpoint.dismissBlockFound.address"]
            let state = app.staticTexts["endpoint.dismissBlockFound.status"]
            let count = app.staticTexts["endpoint.dismissBlockFound.count"]
            let review = app.buttons["endpoint.send"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(target.label, address)
            XCTAssertEqual(state.label, "Active")
            XCTAssertEqual(count.label, "3")
            XCTAssertEqual(review.label, "Review dismissal")
            XCTAssertGreaterThanOrEqual(review.frame.height.rounded(), 44)
            for element in [title, target, state, count, review, app.buttons["Request options"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            let previousWrites = server.writes.count
            saveScreenshot("184-iphone-dismiss-block-found-\(appearance)", app: app)
            review.tap()

            let bar = app.navigationBars["Review before sending"]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            let action = app.staticTexts["confirmation.actionTitle"]
            let reviewedAddress = app.staticTexts["confirmation.target.address"]
            let method = app.staticTexts["confirmation.methodAndPath"]
            let body = app.staticTexts["confirmation.body"]
            let send = app.buttons["confirmation.apply"]
            let cancel = bar.buttons["confirmation.cancel"]
            XCTAssertEqual(action.label, "Dismiss block-found alert?")
            XCTAssertTrue(app.staticTexts["This clears the miner’s block-found alert and preserves its block count."].exists)
            XCTAssertEqual(reviewedAddress.label, address)
            XCTAssertEqual(method.label, "POST \(path)")
            XCTAssertEqual(body.label, "No request body")
            XCTAssertEqual(send.label, "Send dismissal request")
            XCTAssertFalse(send.isEnabled)
            for element in [action, reviewedAddress, method, body, app.switches["confirmation.understood"],
                            app.textFields["confirmation.token"], send, cancel] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertEqual(server.writes.count, previousWrites)
            saveScreenshot("184-iphone-dismiss-block-found-review-\(appearance)", app: app)
            cancel.tap()
            XCTAssertTrue(bar.waitForNonExistence(timeout: 5))
            XCTAssertEqual(server.writes.count, previousWrites)
            XCTAssertEqual(state.label, "Active")

            if appearance == "dark" {
                review.tap()
                XCTAssertTrue(bar.waitForExistence(timeout: 5))
                sendReviewedWrite(app, server: server, previousWrites: previousWrites)
                let completion = app.staticTexts["endpoint.result.title"]
                XCTAssertTrue(completion.waitForExistence(timeout: 10))
                XCTAssertEqual(completion.label, "Request accepted")
                app.buttons["endpoint.result.done"].tap()
                XCTAssertEqual(state.label, "Inactive")
                XCTAssertEqual(count.label, "3")
                let sent = try XCTUnwrap(server.writes.last)
                XCTAssertEqual(server.writes.count, previousWrites + 1)
                XCTAssertEqual(sent.method, "POST")
                XCTAssertEqual(sent.path, path)
                XCTAssertTrue(sent.body.isEmpty)
            }
            app.terminate()
        }
    }

    func testCurrentBootPartitionListUnavailableInBothAppearances() throws {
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
            let explorer = app.buttons["detail.endpointExplorer"]
            reveal(explorer, in: app)
            explorer.tap()
            let writes = app.buttons["Writes"]
            XCTAssertTrue(writes.waitForExistence(timeout: 5))
            writes.tap()
            let destination = app.buttons["endpointCatalog.row.POST /api/system/boot"]
            reveal(destination, in: app)
            destination.tap()

            let title = app.staticTexts["endpoint.boot.title"]
            let message = app.staticTexts["endpoint.boot.partitionsUnavailable"]
            let jsonDisclosure = app.buttons["Request JSON"]
            let review = app.buttons["endpoint.send"]
            XCTAssertTrue(title.waitForExistence(timeout: 6))
            XCTAssertEqual(message.label, "Partition list unavailable. Enter the label in Request JSON.")
            XCTAssertEqual(app.staticTexts["endpoint.boot.selection"].label, "Choose a partition")
            XCTAssertFalse(review.isEnabled)
            XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "endpoint.boot.partition.")).count, 0)
            for element in [title, message, jsonDisclosure, review] {
                XCTAssertTrue(app.frame.contains(element.frame) && !element.frame.isEmpty, element.debugDescription)
            }
            XCTAssertTrue(jsonDisclosure.isHittable)
            XCTAssertLessThan(message.frame.maxY, jsonDisclosure.frame.minY)
            saveScreenshot("237-iphone-boot-partition-list-unavailable-\(appearance)", app: app)

            jsonDisclosure.tap()
            XCTAssertTrue(app.textViews["endpoint.json"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Use the exact partition label supplied by your firmware."].exists)
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentSelectBootPartitionInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        var info = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(toolsFixtureInfo.utf8)) as? [String: Any])
        info["partitions"] = [
            ["label": "ota_0", "version": "v2.13.0", "isCurrent": true, "isFactory": false],
            ["label": "ota_1", "version": "v2.14.0", "isCurrent": false, "isFactory": false],
            ["label": "factory", "version": "v2.11.0", "isCurrent": false, "isFactory": true]
        ]
        server.setInfoResponse(status: 200, json: (String(bytes: try JSONSerialization.data(withJSONObject: info), encoding: .utf8) ?? ""))
        server.enableBootSelection()
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let path = "/api/system/boot"

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let explorer = app.buttons["detail.endpointExplorer"]
            reveal(explorer, in: app)
            explorer.tap()
            let writes = app.buttons["Writes"]
            XCTAssertTrue(writes.waitForExistence(timeout: 5))
            writes.tap()
            let destination = app.buttons["endpointCatalog.row.POST \(path)"]
            reveal(destination, in: app)
            destination.tap()

            let title = app.staticTexts["endpoint.boot.title"]
            let request = app.staticTexts["endpoint.boot.request"]
            let current = app.buttons["endpoint.boot.partition.ota_0"]
            let alternate = app.buttons["endpoint.boot.partition.ota_1"]
            let factory = app.buttons["endpoint.boot.partition.factory"]
            let selected = app.staticTexts["endpoint.boot.selection"]
            let review = app.buttons["endpoint.send"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(request.label, "POST \(path)")
            XCTAssertEqual(current.value as? String, "v2.13.0, Running")
            XCTAssertEqual(factory.value as? String, "v2.11.0, Factory")
            XCTAssertEqual(selected.label, "Choose a partition")
            XCTAssertFalse(review.isEnabled)
            let previousWrites = server.writes.count
            alternate.tap()
            XCTAssertEqual(selected.label, "ota_1")
            XCTAssertTrue(alternate.isSelected)
            XCTAssertEqual(review.label, "Review boot selection")
            for element in [title, request, current, alternate, factory, selected, review,
                            app.buttons["Request JSON"], app.buttons["Request options"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertEqual(server.writes.count, previousWrites)
            saveScreenshot("186-iphone-select-boot-partition-\(appearance)", app: app)

            review.tap()
            let bar = app.navigationBars["Review before sending"]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            let action = app.staticTexts["confirmation.actionTitle"]
            let reviewedAddress = app.staticTexts["confirmation.target.address"]
            let method = app.staticTexts["confirmation.methodAndPath"]
            let body = app.staticTexts["confirmation.body"]
            let risk = app.staticTexts["High-risk device change"]
            let impact = app.staticTexts["The miner may reboot immediately and restore its embedded web interface. Keep it powered until it reconnects."]
            let send = app.buttons["confirmation.apply"]
            let cancel = bar.buttons["confirmation.cancel"]
            XCTAssertEqual(action.label, "Select boot partition")
            XCTAssertEqual(reviewedAddress.label, address)
            XCTAssertEqual(method.label, "POST \(path)")
            XCTAssertEqual(try JSONSerialization.jsonObject(with: Data(body.label.utf8)) as? [String: String], ["partition": "ota_1"])
            XCTAssertEqual(send.label, "Send boot request")
            XCTAssertFalse(send.isEnabled)
            for element in [action, risk, impact, reviewedAddress, method, body, app.switches["confirmation.understood"],
                            app.textFields["confirmation.token"], send, cancel] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            saveScreenshot("186-iphone-select-boot-partition-review-\(appearance)", app: app)
            cancel.tap()
            XCTAssertTrue(bar.waitForNonExistence(timeout: 5))
            XCTAssertEqual(selected.label, "ota_1")
            XCTAssertEqual(server.writes.count, previousWrites)

            if appearance == "dark" {
                review.tap()
                XCTAssertTrue(bar.waitForExistence(timeout: 5))
                sendReviewedWrite(app, server: server, previousWrites: previousWrites)
                let completion = app.staticTexts["endpoint.result.title"]
                XCTAssertTrue(completion.waitForExistence(timeout: 10))
                XCTAssertEqual(completion.label, "Request accepted")
                XCTAssertEqual(app.staticTexts["endpoint.result.message"].label,
                               "Wait for the miner to reconnect, then check its running partition.")
                app.buttons["endpoint.result.done"].tap()
                let sent = try XCTUnwrap(server.writes.last)
                XCTAssertEqual(server.writes.count, previousWrites + 1)
                XCTAssertEqual(sent.path, path)
                XCTAssertEqual(sent.method, "POST")
                XCTAssertEqual(try JSONSerialization.jsonObject(with: sent.body) as? [String: String], ["partition": "ota_1"])
            }
            app.terminate()
        }
    }
}
