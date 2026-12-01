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
        let pausedInfo = String(decoding: try JSONSerialization.data(withJSONObject: info), as: UTF8.self)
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
                let activeInfo = String(decoding: try JSONSerialization.data(withJSONObject: info), as: UTF8.self)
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
        server.setInfoResponse(status: 200, json: String(decoding: try JSONSerialization.data(withJSONObject: info), as: UTF8.self))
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

    func testCurrentExplorerUpdateSettingsInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let path = "/api/system"
        let draft = """
            {
              "hostname": "workshop-beta",
              "statsFrequency": 30,
              "stratumPassword": "fixture-only"
            }
            """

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
            let destination = app.buttons["endpointCatalog.row.PATCH \(path)"]
            reveal(destination, in: app)
            destination.tap()

            let title = app.staticTexts["endpoint.updateSettings.title"]
            let request = app.staticTexts["endpoint.updateSettings.request"]
            let target = app.staticTexts["endpoint.updateSettings.target"]
            let editor = app.textViews["endpoint.json"]
            let review = app.buttons["endpoint.send"]
            let validation = app.staticTexts["endpoint.updateSettings.error"]
            let bar = app.navigationBars["Review before sending"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(request.label, "PATCH \(path)")
            XCTAssertTrue(target.label.contains(address))
            let previousWrites = server.writes.count

            review.tap()
            XCTAssertTrue(validation.waitForExistence(timeout: 5))
            XCTAssertTrue(validation.label.contains("non-empty JSON object"))
            XCTAssertFalse(bar.exists)
            editor.tap()
            editor.typeKey("a", modifierFlags: .command)
            editor.typeText(draft)
            app.buttons["endpoint.keyboardDone"].tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
            XCTAssertFalse(validation.exists)
            XCTAssertEqual(editor.value as? String, draft)
            XCTAssertEqual(review.label, "Review settings update")
            XCTAssertGreaterThanOrEqual(review.frame.height.rounded(), 44)
            for element in [title, request, target, editor, review, app.buttons["All upstream PATCH fields"],
                            app.buttons["Request options"]] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertEqual(server.writes.count, previousWrites)
            saveScreenshot("185-iphone-update-settings-\(appearance)", app: app)

            review.tap()
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            let action = app.staticTexts["confirmation.actionTitle"]
            let reviewedAddress = app.staticTexts["confirmation.target.address"]
            let method = app.staticTexts["confirmation.methodAndPath"]
            let body = app.staticTexts["confirmation.body"]
            let send = app.buttons["confirmation.apply"]
            let cancel = bar.buttons["confirmation.cancel"]
            XCTAssertEqual(action.label, "Update settings")
            XCTAssertEqual(reviewedAddress.label, address)
            XCTAssertEqual(method.label, "PATCH \(path)")
            let redacted = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(body.label.utf8)) as? [String: Any])
            XCTAssertEqual(redacted["hostname"] as? String, "workshop-beta")
            XCTAssertEqual(redacted["statsFrequency"] as? Int, 30)
            XCTAssertEqual(redacted["stratumPassword"] as? String, "•••••• (will be sent)")
            XCTAssertEqual(send.label, "Send settings update")
            XCTAssertFalse(send.isEnabled)
            for element in [action, reviewedAddress, method, body, app.switches["confirmation.understood"],
                            app.textFields["confirmation.token"], send, cancel] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            saveScreenshot("185-iphone-update-settings-review-\(appearance)", app: app)
            cancel.tap()
            XCTAssertTrue(bar.waitForNonExistence(timeout: 5))
            XCTAssertEqual(editor.value as? String, draft)
            XCTAssertEqual(server.writes.count, previousWrites)

            if appearance == "dark" {
                review.tap()
                XCTAssertTrue(bar.waitForExistence(timeout: 5))
                sendReviewedWrite(app, server: server, previousWrites: previousWrites)
                let completion = app.staticTexts["endpoint.result.title"]
                XCTAssertTrue(completion.waitForExistence(timeout: 10))
                XCTAssertEqual(completion.label, "Request accepted")
                app.buttons["endpoint.result.done"].tap()
                XCTAssertEqual(server.writes.count, previousWrites + 1)
                let sent = try XCTUnwrap(server.writes.last)
                XCTAssertEqual(sent.method, "PATCH")
                XCTAssertEqual(sent.path, path)
                let payload = try XCTUnwrap(JSONSerialization.jsonObject(with: sent.body) as? [String: Any])
                XCTAssertEqual(Set(payload.keys), ["hostname", "statsFrequency", "stratumPassword"])
                XCTAssertEqual(payload["hostname"] as? String, "workshop-beta")
                XCTAssertEqual(payload["statsFrequency"] as? Int, 30)
                XCTAssertEqual(payload["stratumPassword"] as? String, "fixture-only")
            }
            app.terminate()
        }
    }

    func testCurrentUnreportedAndAssignedPoolSlots() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        var info = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(toolsFixtureInfo.utf8)) as? [String: Any])
        info["pools"] = [
            ["id": 0, "stratumURL": "primary.pool.invalid", "stratumPort": 3333],
            ["id": 3, "stratumURL": "fallback.pool.invalid", "stratumPort": 3333]
        ]
        info["primaryPoolIndex"] = 0
        info["secondaryPoolIndex"] = 3
        info["isUsingFallbackStratum"] = false
        server.setInfoResponse(status: 200, json: String(decoding: try JSONSerialization.data(withJSONObject: info), as: UTF8.self))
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

            let update = app.buttons["endpointCatalog.row.PUT /api/system/pools/0"]
            reveal(update, in: app)
            update.tap()
            let slot = app.buttons["endpoint.updatePool.slot.7"]
            XCTAssertTrue(slot.waitForExistence(timeout: 5))
            slot.tap()
            let unreported = app.staticTexts["endpoint.updatePool.reportedSlot"]
            let review = app.buttons["endpoint.send"]
            XCTAssertEqual(unreported.label, "Slot 7 · Configuration unavailable")
            XCTAssertTrue(slot.isSelected)
            XCTAssertTrue(app.textViews["endpoint.json"].isHittable)
            XCTAssertTrue(app.frame.contains(unreported.frame) && app.frame.contains(review.frame))
            saveScreenshot("244-iphone-unreported-pool-slot-\(appearance)", app: app)
            app.navigationBars.firstMatch.buttons.firstMatch.tap()

            let deletion = app.buttons["endpointCatalog.row.DELETE /api/system/pools/0"]
            reveal(deletion, in: app)
            deletion.tap()
            let restriction = app.staticTexts["endpoint.deletePool.effect"]
            XCTAssertTrue(restriction.waitForExistence(timeout: 5))
            XCTAssertEqual(restriction.label, "Reassign the Primary or Fallback pool before deleting this slot.")
            XCTAssertTrue(app.staticTexts["endpoint.deletePool.reportedSlot"].label.contains("Primary"))
            XCTAssertFalse(review.isEnabled)
            XCTAssertTrue(app.frame.contains(restriction.frame) && app.frame.contains(review.frame))
            saveScreenshot("245-iphone-assigned-pool-slot-\(appearance)", app: app)
            app.buttons["endpoint.deletePool.slot.3"].tap()
            XCTAssertTrue(app.staticTexts["endpoint.deletePool.reportedSlot"].label.contains("Fallback"))
            XCTAssertFalse(review.isEnabled)
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentExplorerDeletePoolSlotInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        var info = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(toolsFixtureInfo.utf8)) as? [String: Any])
        info["pools"] = [
            ["id": 4, "stratumURL": "archive.pool.invalid", "stratumPort": 3333, "stratumUser": "saved.worker"],
            ["id": 0, "stratumURL": "primary.pool.invalid", "stratumPort": 3333],
            ["id": 3, "stratumURL": "fallback.pool.invalid", "stratumPort": 3333]
        ]
        info["primaryPoolIndex"] = 0
        info["secondaryPoolIndex"] = 3
        info["isUsingFallbackStratum"] = false
        let fixture = try JSONSerialization.data(withJSONObject: info)
        server.setInfoResponse(status: 200, json: String(decoding: fixture, as: UTF8.self))
        server.enablePoolSlotDeletion()
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let path = "/api/system/pools"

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
            let destination = app.buttons["endpointCatalog.row.DELETE \(path)/0"]
            reveal(destination, in: app)
            destination.tap()

            let title = app.staticTexts["endpoint.deletePool.title"]
            let request = app.staticTexts["endpoint.deletePool.request"]
            let reportedSlot = app.staticTexts["endpoint.deletePool.reportedSlot"]
            let effect = app.staticTexts["endpoint.deletePool.effect"]
            let slot3 = app.buttons["endpoint.deletePool.slot.3"]
            let slot4 = app.buttons["endpoint.deletePool.slot.4"]
            let review = app.buttons["endpoint.send"]
            let bar = app.navigationBars["Review before sending"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(request.label, "DELETE \(path)/0")
            XCTAssertTrue(reportedSlot.label.contains("Primary"))
            let previousWrites = server.writes.count
            XCTAssertFalse(review.isEnabled)
            XCTAssertTrue(effect.label.contains("Reassign the Primary or Fallback pool"))
            slot3.tap()
            XCTAssertTrue(reportedSlot.label.contains("Fallback"))
            XCTAssertFalse(review.isEnabled)
            slot4.tap()
            XCTAssertTrue(slot4.isSelected)
            XCTAssertEqual(request.label, "DELETE \(path)/4")
            XCTAssertTrue(reportedSlot.label.contains("archive.pool.invalid"))
            XCTAssertEqual(review.label, "Review slot deletion")
            XCTAssertTrue(review.isEnabled)
            XCTAssertGreaterThanOrEqual(review.frame.height.rounded(), 44)
            for element in [title, slot4, reportedSlot, request, effect, review] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertEqual(server.writes.count, previousWrites)
            saveScreenshot("188-iphone-delete-pool-slot-\(appearance)", app: app)

            review.tap()
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            let action = app.staticTexts["confirmation.actionTitle"]
            let reviewedAddress = app.staticTexts["confirmation.target.address"]
            let reviewedSlot = app.staticTexts["confirmation.target.poolSlot"]
            let method = app.staticTexts["confirmation.methodAndPath"]
            let body = app.staticTexts["confirmation.body"]
            let send = app.buttons["confirmation.apply"]
            let cancel = bar.buttons["confirmation.cancel"]
            XCTAssertEqual(action.label, "Delete pool slot 4?")
            XCTAssertEqual(reviewedAddress.label, address)
            XCTAssertTrue(reviewedSlot.label.contains("archive.pool.invalid"))
            XCTAssertEqual(method.label, "DELETE \(path)/4")
            XCTAssertEqual(body.label, "No request body")
            XCTAssertEqual(send.label, "Delete pool slot")
            XCTAssertFalse(send.isEnabled)
            for element in [action, reviewedAddress, reviewedSlot, method, body, app.switches["confirmation.understood"],
                            app.textFields["confirmation.token"], send, cancel] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            saveScreenshot("188-iphone-delete-pool-slot-review-\(appearance)", app: app)
            cancel.tap()
            XCTAssertTrue(bar.waitForNonExistence(timeout: 5))
            XCTAssertTrue(slot4.isSelected)
            XCTAssertEqual(server.writes.count, previousWrites)

            if appearance == "dark" {
                review.tap()
                XCTAssertTrue(bar.waitForExistence(timeout: 5))
                var reassigned = info
                reassigned["secondaryPoolIndex"] = 4
                let reassignedData = try JSONSerialization.data(withJSONObject: reassigned)
                server.setInfoResponse(status: 200, json: String(decoding: reassignedData, as: UTF8.self))
                sendReviewedWrite(app, server: server, previousWrites: previousWrites)
                let completion = app.staticTexts["endpoint.result.title"]
                XCTAssertTrue(completion.waitForExistence(timeout: 10))
                XCTAssertEqual(completion.label, "Pool deletion unconfirmed")
                XCTAssertEqual(server.writes.count, previousWrites)
                app.buttons["endpoint.result.done"].tap()

                server.setInfoResponse(status: 200, json: String(decoding: fixture, as: UTF8.self))
                review.tap()
                XCTAssertTrue(bar.waitForExistence(timeout: 5))
                sendReviewedWrite(app, server: server, previousWrites: previousWrites)
                XCTAssertTrue(completion.waitForExistence(timeout: 10))
                XCTAssertEqual(completion.label, "Request accepted")
                app.buttons["endpoint.result.done"].tap()
                XCTAssertEqual(server.writes.count, previousWrites + 1)
                let sent = try XCTUnwrap(server.writes.last)
                XCTAssertEqual(sent.method, "DELETE")
                XCTAssertEqual(sent.path, "\(path)/4")
                XCTAssertTrue(sent.body.isEmpty)
            }
            app.terminate()
        }
    }

    func testCurrentExplorerUpdatePoolSlotInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        var info = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(toolsFixtureInfo.utf8)) as? [String: Any])
        info["pools"] = [
            ["id": 3, "stratumURL": "fallback.pool.invalid", "stratumPort": 3333, "stratumUser": "old.worker"],
            ["id": 0, "stratumURL": "primary.pool.invalid", "stratumPort": 3333, "stratumUser": "old.worker"]
        ]
        info["primaryPoolIndex"] = 0
        info["secondaryPoolIndex"] = 3
        info["isUsingFallbackStratum"] = false
        let fixture = try JSONSerialization.data(withJSONObject: info)
        server.setInfoResponse(status: 200, json: String(decoding: fixture, as: UTF8.self))
        server.enablePoolSlotUpdate()
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let path = "/api/system/pools"
        let draft = """
            {
              "stratumURL": "new.pool.invalid",
              "stratumPort": 3333,
              "stratumUser": "gamma.worker",
              "stratumPassword": "fixture-only"
            }
            """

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
            let destination = app.buttons["endpointCatalog.row.PUT \(path)/0"]
            reveal(destination, in: app)
            destination.tap()

            let title = app.staticTexts["endpoint.updatePool.title"]
            let request = app.staticTexts["endpoint.updatePool.request"]
            let reportedSlot = app.staticTexts["endpoint.updatePool.reportedSlot"]
            let slot3 = app.buttons["endpoint.updatePool.slot.3"]
            let slot7 = app.buttons["endpoint.updatePool.slot.7"]
            let editor = app.textViews["endpoint.json"]
            let review = app.buttons["endpoint.send"]
            let bar = app.navigationBars["Review before sending"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(request.label, "PUT \(path)/0")
            XCTAssertTrue(reportedSlot.label.contains("Primary"))
            let previousWrites = server.writes.count

            editor.tap()
            editor.typeKey("a", modifierFlags: .command)
            editor.typeText(draft)
            app.buttons["endpoint.keyboardDone"].tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
            slot7.tap()
            XCTAssertTrue(reportedSlot.label.contains("Configuration unavailable"))
            slot3.tap()
            XCTAssertTrue(slot3.isSelected)
            XCTAssertEqual(request.label, "PUT \(path)/3")
            XCTAssertTrue(reportedSlot.label.contains("Fallback"))
            XCTAssertTrue(reportedSlot.label.contains("fallback.pool.invalid"))
            XCTAssertEqual(editor.value as? String, draft)
            XCTAssertEqual(review.label, "Review slot replacement")
            for element in [title, slot3, slot7, reportedSlot, request, editor, review] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertEqual(server.writes.count, previousWrites)
            saveScreenshot("187-iphone-update-pool-slot-\(appearance)", app: app)

            review.tap()
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            let action = app.staticTexts["confirmation.actionTitle"]
            let reviewedAddress = app.staticTexts["confirmation.target.address"]
            let method = app.staticTexts["confirmation.methodAndPath"]
            let body = app.staticTexts["confirmation.body"]
            let effect = app.scrollViews["confirmation.standard"].staticTexts[
                "This replaces the entire slot. Omitted fields use firmware defaults."
            ]
            let send = app.buttons["confirmation.apply"]
            let cancel = bar.buttons["confirmation.cancel"]
            XCTAssertEqual(action.label, "Update pool slot 3")
            XCTAssertEqual(reviewedAddress.label, address)
            XCTAssertEqual(method.label, "PUT \(path)/3")
            let redacted = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(body.label.utf8)) as? [String: Any])
            XCTAssertEqual(redacted["stratumURL"] as? String, "new.pool.invalid")
            XCTAssertEqual(redacted["stratumPort"] as? Int, 3333)
            XCTAssertEqual(redacted["stratumUser"] as? String, "gamma.worker")
            XCTAssertEqual(redacted["stratumPassword"] as? String, "•••••• (will be sent)")
            XCTAssertEqual(send.label, "Send pool replacement")
            XCTAssertFalse(send.isEnabled)
            for element in [action, reviewedAddress, method, body, effect, app.switches["confirmation.understood"],
                            app.textFields["confirmation.token"], send, cancel] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            saveScreenshot("187-iphone-update-pool-slot-review-\(appearance)", app: app)
            cancel.tap()
            XCTAssertTrue(bar.waitForNonExistence(timeout: 5))
            XCTAssertEqual(editor.value as? String, draft)
            XCTAssertTrue(slot3.isSelected)
            XCTAssertEqual(server.writes.count, previousWrites)

            if appearance == "dark" {
                review.tap()
                XCTAssertTrue(bar.waitForExistence(timeout: 5))
                sendReviewedWrite(app, server: server, previousWrites: previousWrites)
                let completion = app.staticTexts["endpoint.result.title"]
                XCTAssertTrue(completion.waitForExistence(timeout: 10))
                XCTAssertEqual(completion.label, "Request accepted")
                app.buttons["endpoint.result.done"].tap()
                XCTAssertEqual(server.writes.count, previousWrites + 1)
                let sent = try XCTUnwrap(server.writes.last)
                XCTAssertEqual(sent.method, "PUT")
                XCTAssertEqual(sent.path, "\(path)/3")
                let draftObject = try JSONSerialization.jsonObject(with: Data(draft.utf8))
                XCTAssertEqual(sent.body, try JSONSerialization.data(withJSONObject: draftObject, options: [.sortedKeys]))
            }
            app.terminate()
        }
    }

    func testCurrentSharedSettingsWriteReviewInBothAppearances() throws {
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
            for id in ["detail.previewControls.settings", "settings.preview.tools", "settings.customJSON"] {
                let link = app.buttons[id]
                reveal(link, in: app)
                link.tap()
            }
            let editor = app.textViews["custom_json.editor"]
            XCTAssertTrue(editor.waitForExistence(timeout: 5))
            editor.tap()
            editor.typeKey("a", modifierFlags: .command)
            editor.typeText(XCUIKeyboardKey.delete.rawValue)
            if let remaining = editor.value as? String, !remaining.isEmpty {
                editor.press(forDuration: 1.2)
                let selectAll = app.menuItems["Select All"]
                XCTAssertTrue(selectAll.waitForExistence(timeout: 4))
                selectAll.tap()
                editor.typeText(XCUIKeyboardKey.delete.rawValue)
            }
            let draft = #"{"hostname":"workshop-gamma","wifiPassword":"sample-password"}"#
            editor.typeText(draft)
            XCTAssertEqual(editor.value as? String, draft)
            let jsonBar = app.navigationBars["Custom JSON"]
            jsonBar.buttons["custom_json.done"].tap()
            let stage = app.buttons["custom_json.stage_review"]
            reveal(stage, in: app)
            stage.tap()
            let review = app.buttons["endpoint.send"]
            reveal(review, in: app)
            review.tap()

            let bar = app.navigationBars["Review before sending"]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["confirmation.methodAndPath"].label, "PATCH /api/system")
            let body = app.staticTexts["confirmation.body"].label
            XCTAssertTrue(body.contains("workshop-gamma"))
            XCTAssertTrue(body.contains("•••••• (will be sent)"))
            XCTAssertFalse(body.contains("sample-password"))
            XCTAssertFalse(app.buttons["confirmation.apply"].isEnabled)
            saveScreenshot("119-iphone-write-review-json-\(appearance)", app: app)
            bar.buttons["confirmation.cancel"].tap()
            XCTAssertTrue(bar.waitForNonExistence(timeout: 5))
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    private func verifySharedWriteAuthorization(
        _ app: XCUIApplication, server: LoopbackMinerServer, previousWrites: Int
    ) throws {
        sendReviewedWrite(app, server: server, previousWrites: previousWrites)
        let completion = app.staticTexts["endpoint.result.title"]
        XCTAssertTrue(completion.waitForExistence(timeout: 10))
        XCTAssertEqual(completion.label, "Request accepted")
        XCTAssertEqual(app.staticTexts["endpoint.result.message"].label,
                       "Use Resume Mining when you’re ready to start hashing again.")
        app.buttons["endpoint.result.done"].tap()

        XCTAssertEqual(server.writes.count, previousWrites + 1)
        let sent = try XCTUnwrap(server.writes.last)
        XCTAssertEqual(sent.method, "POST")
        XCTAssertEqual(sent.path, "/api/system/pause")
        XCTAssertTrue(sent.body.isEmpty)
    }

    private func sendReviewedWrite(_ app: XCUIApplication, server: LoopbackMinerServer, previousWrites: Int) {
        let apply = app.buttons["confirmation.apply"]
        let acknowledgement = app.switches["confirmation.understood"]
        reveal(acknowledgement, in: app)
        acknowledgement.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
        XCTAssertEqual(acknowledgement.value as? String, "1")
        XCTAssertFalse(apply.isEnabled)

        let token = app.textFields["confirmation.token"]
        reveal(token, in: app)
        token.tap()
        token.typeText("APP")
        XCTAssertFalse(apply.isEnabled)
        token.typeText("LY")
        reveal(apply, in: app)
        XCTAssertTrue(apply.isEnabled)
        XCTAssertEqual(server.writes.count, previousWrites)
        apply.tap()
    }

    func testCurrentRestartDeviceInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        server.setASICResponse(status: 200, json: #"{"ASICModel":"BM1370"}"#)
        server.holdDisplayWrites() // The fixture acknowledges a restart without controlling any physical hardware.
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["dark", "light"] {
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
            let restart = app.buttons["endpointCatalog.row.POST /api/system/restart"]
            reveal(restart, in: app)
            let beforeOpening = server.writes.count
            restart.tap()

            XCTAssertTrue(app.staticTexts["endpoint.restart.title"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["endpoint.restart.request"].label, "POST /api/system/restart")
            XCTAssertTrue(app.staticTexts["Restart impact"].exists)
            XCTAssertTrue(app.staticTexts["No request body"].exists)
            let review = app.buttons["endpoint.send"]
            XCTAssertTrue(review.isHittable)
            XCTAssertEqual(review.label, "Review restart…")
            saveScreenshot("59-iphone-\(appearance)", app: app)
            XCTAssertEqual(server.writes.count, beforeOpening)

            let stage = openRestartReview(app)
            XCTAssertEqual(app.staticTexts["confirmation.restart.device"].label, "Loopback review fixture")
            XCTAssertTrue(app.staticTexts["confirmation.restart.address"].label.contains("127.0.0.1"))
            let send = app.buttons["confirmation.apply"]
            XCTAssertTrue(send.isHittable)
            XCTAssertFalse(send.isEnabled)
            XCTAssertEqual(send.label, "Send restart request")
            saveScreenshot("60-iphone-\(appearance)", app: app)
            stage.buttons["confirmation.cancel"].tap()
            XCTAssertTrue(stage.waitForNonExistence(timeout: 5))
            XCTAssertEqual(server.writes.count, beforeOpening)
            try verifyRestartAcknowledgement(app, server: server, previousWrites: beforeOpening, appearance: appearance)
            app.terminate()
        }
    }

    private func openRestartReview(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["endpoint.send"].tap()
        let review = app.navigationBars["Review before sending"]
        XCTAssertTrue(review.waitForExistence(timeout: 5))
        let request = app.descendants(matching: .any)["confirmation.methodAndPath"].firstMatch
        reveal(request, in: app)
        XCTAssertEqual(request.label, "POST /api/system/restart")
        return review
    }

    private func verifyRestartAcknowledgement(
        _ app: XCUIApplication, server: LoopbackMinerServer, previousWrites: Int, appearance: String
    ) throws {
        let stage = openRestartReview(app)
        let acknowledge = app.switches["confirmation.understood"]
        reveal(acknowledge, in: app)
        acknowledge.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
        let apply = app.buttons["confirmation.apply"]
        reveal(apply, in: app)
        XCTAssertTrue(apply.exists)
        XCTAssertFalse(apply.isEnabled)

        let token = app.textFields["confirmation.token"]
        reveal(token, in: app, towardTop: true)
        token.tap()
        token.typeText("APPLY")
        reveal(apply, in: app)
        XCTAssertTrue(apply.isEnabled)
        XCTAssertEqual(server.writes.count, previousWrites)
        apply.tap()
        XCTAssertTrue(stage.waitForNonExistence(timeout: 5))
        let completion = app.staticTexts["endpoint.result.title"]
        XCTAssertTrue(completion.waitForExistence(timeout: 10))
        XCTAssertEqual(completion.label, "Request accepted")
        let done = app.buttons["endpoint.result.done"]
        let target = app.descendants(matching: .any)["endpoint.result.device"].firstMatch
        XCTAssertTrue(target.label.contains("Loopback review fixture"))
        let address = app.staticTexts["endpoint.result.address"]
        let message = app.staticTexts["endpoint.result.message"]
        XCTAssertTrue(address.label.contains("127.0.0.1"))
        XCTAssertTrue(message.label.contains("reconnects"))
        for element in [completion, target, address, message] {
            XCTAssertTrue(app.frame.contains(element.frame))
            XCTAssertLessThan(element.frame.maxY, done.frame.minY)
        }
        XCTAssertTrue(done.isHittable)
        saveScreenshot("127-iphone-miner-request-result-\(appearance)", app: app)
        done.tap()
        XCTAssertTrue(completion.waitForNonExistence(timeout: 5))
        let accepted = app.descendants(matching: .any)["endpoint.restart.accepted"].firstMatch
        reveal(accepted, in: app)
        XCTAssertTrue(accepted.exists)

        XCTAssertEqual(server.writes.count, previousWrites + 1)
        let sent = try XCTUnwrap(server.writes.last)
        XCTAssertEqual(sent.method, "POST")
        XCTAssertEqual(sent.path, "/api/system/restart")
        XCTAssertTrue(sent.body.isEmpty)
    }
}
