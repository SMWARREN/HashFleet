import XCTest

extension FleetPageCaptureUITests {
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

    func openRestartReview(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["endpoint.send"].tap()
        let review = app.navigationBars["Review before sending"]
        XCTAssertTrue(review.waitForExistence(timeout: 5))
        let request = app.descendants(matching: .any)["confirmation.methodAndPath"].firstMatch
        reveal(request, in: app)
        XCTAssertEqual(request.label, "POST /api/system/restart")
        return review
    }

    func verifyRestartAcknowledgement(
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
