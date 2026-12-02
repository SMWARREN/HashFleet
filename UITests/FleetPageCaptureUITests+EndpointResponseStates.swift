import XCTest

extension FleetPageCaptureUITests {
    private struct EndpointStateCapture {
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

    private func endpointStateCaptures(using server: LoopbackMinerServer) -> [EndpointStateCapture] {
        let errorJSON = #"{"error":"Temporarily unavailable"}"#
        return [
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
    }

    func testCurrentRemainingEndpointStatesInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let captures = endpointStateCaptures(using: server)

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

    func verifySystemInfoFailureAndRetry(_ app: XCUIApplication, server: LoopbackMinerServer, appearance: String) {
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

    func verifyPartialSystemInfo(_ app: XCUIApplication, server: LoopbackMinerServer) {
        let action = app.buttons["endpoint.send"]
        server.setInfoResponse(status: 200, json: #"{"mdnsHostname":"bench-partial","hashRate":0,"power":0,"temp":-1}"#)
        action.tap()
        XCTAssertTrue(app.staticTexts["bench-partial"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["endpoint.info.power"].label, "0.0 W")
        XCTAssertTrue(app.staticTexts["endpoint.info.hashrate"].label.hasPrefix("0"))
        XCTAssertEqual(app.staticTexts["endpoint.info.temperature"].label, "Not reported")
        XCTAssertEqual(app.staticTexts["endpoint.info.firmware"].label, "Not reported")
    }

    func verifySystemInfoSummaryUnavailable(_ app: XCUIApplication, server: LoopbackMinerServer, appearance: String) {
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

    func verifyEndpointSearch(_ app: XCUIApplication) {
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

    func verifyEndpointScopeAndReview(_ app: XCUIApplication) {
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

    func openCurrentMinerSettings(_ app: XCUIApplication) {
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

    func openCurrentTools(_ app: XCUIApplication) {
        openCurrentMinerSettings(app)
        let tools = app.buttons["settings.preview.tools"]
        reveal(tools, in: app)
        XCTAssertTrue(tools.isHittable)
        tools.tap()
        XCTAssertTrue(app.staticTexts["settings.tools.title"].waitForExistence(timeout: 6))
    }

    func verifyToolsDestination(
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
