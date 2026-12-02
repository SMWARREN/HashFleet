import XCTest

extension FleetPageCaptureUITests {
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

            verifyBufferedLogRetry(in: app, server: server, target: (port, path),
                                   response: (logText, beforeOpening), appearance: appearance)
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

    private func verifyBufferedLogRetry(in app: XCUIApplication, server: LoopbackMinerServer,
                                        target: (Substring, String), response: (String, Int), appearance: String) {
        let (port, path) = target
        let (logText, beforeOpening) = response
        let reads = { server.journal.filter { $0.path == path } }
        let request = app.staticTexts["endpoint.logs.request"]
        let send = app.buttons["endpoint.send"]
        let result = app.staticTexts["endpoint.logs.result"]
        let preview = app.descendants(matching: .any)["endpoint.logs.preview"].firstMatch
        let export = app.buttons["endpoint.logs.prepareExport"]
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
    }
}
