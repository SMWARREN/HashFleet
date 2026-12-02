import XCTest

extension FleetPageCaptureUITests {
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
                try verifySettingsUpdate(app, server: server, context: (path, previousWrites))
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
        server.setInfoResponse(status: 200, json: (String(bytes: try JSONSerialization.data(withJSONObject: info), encoding: .utf8) ?? ""))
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
        server.setInfoResponse(status: 200, json: (String(bytes: fixture, encoding: .utf8) ?? ""))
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
                try verifyPoolDeletion(app, server: server, context: (path, previousWrites), fixture: (info, fixture))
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
        server.setInfoResponse(status: 200, json: (String(bytes: fixture, encoding: .utf8) ?? ""))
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
            openPoolReplacement(in: app, port: port, appearance: appearance, path: path)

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
                try verifyPoolReplacement(app, server: server, context: (path, previousWrites), draft: draft)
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

    func verifySharedWriteAuthorization(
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

    func sendReviewedWrite(_ app: XCUIApplication, server: LoopbackMinerServer, previousWrites: Int) {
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

    private func verifySettingsUpdate(_ app: XCUIApplication, server: LoopbackMinerServer,
                                      context: (path: String, previousWrites: Int)) throws {
        let review = app.buttons["endpoint.send"]
        let bar = app.navigationBars["Review before sending"]
        let (path, previousWrites) = context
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

    private func verifyPoolDeletion(_ app: XCUIApplication, server: LoopbackMinerServer,
                                    context: (path: String, previousWrites: Int), fixture: (info: [String: Any], data: Data)) throws {
        let review = app.buttons["endpoint.send"]
        let bar = app.navigationBars["Review before sending"]
        let (path, previousWrites) = context
        let (info, fixture) = fixture
        review.tap()
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        var reassigned = info
        reassigned["secondaryPoolIndex"] = 4
        let reassignedData = try JSONSerialization.data(withJSONObject: reassigned)
        server.setInfoResponse(status: 200, json: (String(bytes: reassignedData, encoding: .utf8) ?? ""))
        sendReviewedWrite(app, server: server, previousWrites: previousWrites)
        let completion = app.staticTexts["endpoint.result.title"]
        XCTAssertTrue(completion.waitForExistence(timeout: 10))
        XCTAssertEqual(completion.label, "Pool deletion unconfirmed")
        XCTAssertEqual(server.writes.count, previousWrites)
        app.buttons["endpoint.result.done"].tap()

        server.setInfoResponse(status: 200, json: (String(bytes: fixture, encoding: .utf8) ?? ""))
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

    private func verifyPoolReplacement(_ app: XCUIApplication, server: LoopbackMinerServer,
                                       context: (path: String, previousWrites: Int), draft: String) throws {
        let review = app.buttons["endpoint.send"]
        let bar = app.navigationBars["Review before sending"]
        let (path, previousWrites) = context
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
    private func openPoolReplacement(in app: XCUIApplication, port: Substring, appearance: String, path: String) {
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
    }
}
