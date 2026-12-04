import XCTest

extension FleetPageCaptureUITests {
    func testCurrentEndpointExplorerLiveLogsInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let logs = [
            "[INFO] Pool connection ready",
            "[INFO] Share accepted",
            "W (4821) stratum: Pool response was slow",
            "[INFO] Next job received"
        ]
        let latestLog = try XCTUnwrap(logs.last)
        server.setLiveConsoleStreamsEnabled(true, logFrames: logs)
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
            let destination = app.buttons["endpointCatalog.row.GET /api/ws"]
            reveal(destination, in: app)
            let previous = socketRequests(server).count
            destination.tap()

            let title = app.staticTexts["liveConsole.title"]
            let heading = app.staticTexts["liveConsole.logs.heading"]
            let path = app.staticTexts["liveConsole.path"]
            let status = app.descendants(matching: .any)["liveConsole.status"].firstMatch
            let connect = app.buttons["liveConsole.connect"]
            let clear = app.buttons["liveConsole.clear"]
            let count = app.staticTexts["liveConsole.frameCount"]
            let messages = app.staticTexts.matching(identifier: "liveConsole.logs.message")
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(title.label, "Live logs")
            XCTAssertEqual(path.label, "/api/ws")
            XCTAssertEqual(status.label, "Disconnected")
            XCTAssertEqual(heading.label, "Recent logs")
            XCTAssertTrue(app.staticTexts["No logs yet"].exists)
            XCTAssertFalse(clear.isEnabled)
            XCTAssertEqual(socketRequests(server).count, previous)
            saveScreenshot("190-iphone-live-logs-ready-\(appearance)", app: app)

            connect.tap()
            XCTAssertTrue(messages.matching(NSPredicate(format: "label == %@", latestLog)).firstMatch.waitForExistence(timeout: 5))
            XCTAssertEqual(messages.allElementsBoundByIndex.map(\.label), Array(logs.reversed()))
            XCTAssertEqual(status.label, "Receiving")
            XCTAssertEqual(connect.label, "Disconnect")
            XCTAssertEqual(count.label, "4 / 200")
            XCTAssertEqual(clear.label, "Clear logs")
            XCTAssertFalse(app.staticTexts["No logs yet"].exists)
            XCTAssertFalse(app.staticTexts["liveConsole.telemetry.hashrate"].exists)
            for element in [heading, path, connect, clear] + messages.allElementsBoundByIndex {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.debugDescription)
            }
            XCTAssertGreaterThanOrEqual(clear.frame.height.rounded(), 44)
            saveScreenshot("190-iphone-live-logs-\(appearance)", app: app)

            connect.tap()
            XCTAssertEqual(status.label, "Disconnected")
            XCTAssertEqual(messages.count, logs.count)
            clear.tap()
            XCTAssertTrue(app.staticTexts["No logs yet"].exists)
            XCTAssertEqual(count.label, "0 / 200")
            XCTAssertFalse(clear.isEnabled)
            let upgrades = socketRequests(server).dropFirst(previous)
            XCTAssertEqual(upgrades.map(\.path), ["/api/ws"])
            XCTAssertTrue(upgrades.allSatisfy { $0.method == "GET" && $0.body.isEmpty })
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentLiveConsoleInBothAppearances() throws {
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        server.setASICResponse(status: 200, json: #"{"ASICModel":"BM1370"}"#)
        server.setLiveConsoleStreamsEnabled(true)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let console = app.buttons["detail.liveConsole"]
            reveal(console, in: app)
            let previous = socketRequests(server).count
            console.tap()

            XCTAssertTrue(app.staticTexts["liveConsole.title"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["liveConsole.path"].label, "/api/ws/live")
            XCTAssertTrue(app.staticTexts["No frames yet"].exists)
            XCTAssertEqual(socketRequests(server).count, previous)
            let connect = app.buttons["liveConsole.connect"]
            connect.tap()
            let hashrate = app.staticTexts["liveConsole.telemetry.hashrate"]
            XCTAssertTrue(hashrate.waitForExistence(timeout: 5))
            XCTAssertEqual(hashrate.label, "1.23 TH/s")
            XCTAssertEqual(app.staticTexts["liveConsole.telemetry.temperature"].label, "51 °C")
            XCTAssertTrue(app.staticTexts["liveConsole.telemetry.shares"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["liveConsole.frameCount"].label, "2 / 200")
            XCTAssertEqual(connect.label, "Disconnect")
            saveScreenshot("61-iphone-\(appearance)", app: app)

            if appearance == "dark" {
                verifyConsoleLogStream(app)
            } else {
                connect.tap()
                XCTAssertEqual(connect.label, "Connect")
            }
            let upgrades = socketRequests(server).dropFirst(previous)
            XCTAssertEqual(upgrades.map(\.path), appearance == "dark" ? ["/api/ws/live", "/api/ws"] : ["/api/ws/live"])
            XCTAssertTrue(upgrades.allSatisfy { $0.method == "GET" && $0.body.isEmpty })
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentLiveConsoleConnectionFailureInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        server.setASICResponse(status: 200, json: #"{"ASICModel":"BM1370"}"#)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            server.setLiveConsoleStreamsEnabled(false)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let console = app.buttons["detail.liveConsole"]
            reveal(console, in: app)
            let previous = socketRequests(server).count
            console.tap()

            let connect = app.buttons["liveConsole.connect"]
            let status = app.descendants(matching: .any)["liveConsole.status"].firstMatch
            let title = app.staticTexts["liveConsole.failure.title"]
            let guidance = app.staticTexts["liveConsole.failure.guidance"]
            let detail = app.staticTexts["liveConsole.failure.detail"]
            let path = app.staticTexts["liveConsole.path"]
            XCTAssertTrue(connect.waitForExistence(timeout: 5))
            XCTAssertEqual(socketRequests(server).count, previous)
            connect.tap()

            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(title.label, "Live stream unavailable")
            XCTAssertEqual(status.label, "Connection failed", status.debugDescription)
            XCTAssertTrue(guidance.label.contains("local network"))
            XCTAssertFalse(detail.label.isEmpty)
            XCTAssertEqual(path.label, "/api/ws/live")
            XCTAssertEqual(connect.label, "Retry connection")
            for element in [title, guidance, detail, path, connect] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            XCTAssertGreaterThanOrEqual(connect.frame.height.rounded(), 44)
            XCTAssertFalse(app.staticTexts["liveConsole.frameCount"].exists)
            XCTAssertEqual(socketRequests(server).count, previous + 1)
            saveScreenshot("165-iphone-live-console-connection-failure-\(appearance)", app: app)

            server.setLiveConsoleStreamsEnabled(true)
            connect.tap()
            let hashrate = app.staticTexts["liveConsole.telemetry.hashrate"]
            XCTAssertTrue(hashrate.waitForExistence(timeout: 5))
            XCTAssertEqual(hashrate.label, "1.23 TH/s")
            XCTAssertEqual(connect.label, "Disconnect")
            XCTAssertFalse(title.exists)
            connect.tap()
            let upgrades = socketRequests(server).dropFirst(previous)
            XCTAssertEqual(upgrades.map(\.path), ["/api/ws/live", "/api/ws/live"])
            XCTAssertTrue(upgrades.allSatisfy { $0.method == "GET" && $0.body.isEmpty })
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    private func verifyConsoleLogStream(_ app: XCUIApplication) {
        app.buttons["Logs"].tap()
        let connect = app.buttons["liveConsole.connect"]
        XCTAssertEqual(connect.label, "Connect")
        XCTAssertEqual(app.staticTexts["liveConsole.path"].label, "/api/ws")
        XCTAssertTrue(app.staticTexts["No logs yet"].exists)
        XCTAssertFalse(app.staticTexts["liveConsole.telemetry.hashrate"].exists)

        connect.tap()
        XCTAssertTrue(app.staticTexts["[INFO] Share accepted"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["liveConsole.frameCount"].label, "2 / 200")
        connect.tap()
        app.buttons["liveConsole.clear"].tap()
        XCTAssertTrue(app.staticTexts["No logs yet"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["liveConsole.frameCount"].label, "0 / 200")
        app.buttons["Telemetry"].tap()
        XCTAssertTrue(app.staticTexts["Last received telemetry"].exists)
        XCTAssertEqual(app.staticTexts["liveConsole.frameCount"].label, "2 / 200")
    }

    private func socketRequests(_ server: LoopbackMinerServer) -> [LoopbackMinerServer.Request] {
        server.journal.filter { $0.headers["upgrade"]?.lowercased() == "websocket" }
    }
}
