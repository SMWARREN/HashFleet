import XCTest

extension FleetPageCaptureUITests {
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

            verifyRecoveryRetry(in: app, server: server, target: (port, path), html: html, appearance: appearance)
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

    private func verifyRecoveryRetry(in app: XCUIApplication, server: LoopbackMinerServer,
                                     target: (Substring, String), html: String, appearance: String) {
        let (port, path) = target
        let reads = { server.journal.filter { $0.path == path } }
        let request = app.staticTexts["endpoint.recovery.request"]
        let result = app.staticTexts["endpoint.recovery.result"]
        let send = app.buttons["endpoint.send"]
        let export = app.buttons["endpoint.recovery.prepareExport"]
        let share = app.buttons["Share complete response"]
        let disclosure = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@",
                "endpoint.recovery.sourceDisclosure", "Page source")).firstMatch
        let emptyResult = app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@",
                                                               "endpoint.recovery.result", "No content returned")).firstMatch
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
    }
}
