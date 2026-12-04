import XCTest

extension FleetPageCaptureUITests {
    func verifyEmptyWiFiScan(
        _ app: XCUIApplication, server: LoopbackMinerServer, nearbyNetworks: String, appearance: String
    ) {
        let action = app.buttons["endpoint.send"]
        let heading = app.staticTexts["endpoint.wifi.empty.title"]
        let guidance = app.staticTexts["endpoint.wifi.empty.guidance"]
        let network = app.descendants(matching: .any)["endpoint.wifi.network.3"].firstMatch
        let rawResponse = app.buttons["endpoint.wifi.rawResponse"]

        server.setWiFiScanResponse(status: 200, json: #"{"networks":[]}"#)
        action.tap()
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        XCTAssertEqual(heading.label, "No networks found")
        XCTAssertTrue(guidance.label.contains("finished scanning"))
        XCTAssertEqual(action.label, "Scan again")
        XCTAssertFalse(network.exists)
        for element in [heading, guidance, action, rawResponse] {
            XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
        }
        XCTAssertGreaterThanOrEqual(action.frame.height.rounded(), 44)
        saveScreenshot("159-iphone-wifi-scan-empty-\(appearance)", app: app)

        server.setWiFiScanResponse(status: 200, json: nearbyNetworks)
        action.tap()
        XCTAssertTrue(network.waitForExistence(timeout: 5))
        XCTAssertTrue(network.label.contains("Studio Network"))
        XCTAssertFalse(heading.exists)
    }

    func verifyUnrecognizedWiFiScan(
        _ app: XCUIApplication, server: LoopbackMinerServer, nearbyNetworks: String, appearance: String
    ) {
        let action = app.buttons["endpoint.send"]
        let title = app.staticTexts["endpoint.wifi.unavailable.title"]
        let guidance = app.staticTexts["endpoint.wifi.unavailable.guidance"]
        let rawResponse = app.buttons["endpoint.wifi.rawResponse"]
        let network = app.descendants(matching: .any)["endpoint.wifi.network.3"].firstMatch

        server.setWiFiScanResponse(status: 200, json: #"{"status":"custom response"}"#)
        action.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Network list unavailable")
        XCTAssertTrue(guidance.label.contains("couldn’t read a list of Wi-Fi networks"))
        XCTAssertEqual(action.label, "Scan again")
        XCTAssertEqual(rawResponse.label, "View raw response")
        XCTAssertFalse(network.exists)
        XCTAssertFalse(app.staticTexts["endpoint.wifi.empty.title"].exists)
        XCTAssertFalse(app.buttons["Prepare export file"].exists)
        for element in [title, guidance, action, rawResponse] {
            XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
        }
        XCTAssertGreaterThanOrEqual(action.frame.height.rounded(), 44)
        saveScreenshot("167-iphone-wifi-network-list-unavailable-\(appearance)", app: app)

        let beforeOpening = server.journal.count
        rawResponse.tap()
        XCTAssertTrue(app.buttons["Prepare export file"].exists)
        let contents = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "custom response")).firstMatch
        let expandedReply = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            contents.exists && contents.frame.height >= 35 && app.frame.contains(contents.frame)
        }, object: nil)
        wait(for: [expandedReply], timeout: 5)
        XCTAssertEqual(server.journal.count, beforeOpening)
        saveScreenshot("167-iphone-wifi-network-list-unavailable-expanded-\(appearance)", app: app)

        server.setWiFiScanResponse(status: 200, json: nearbyNetworks)
        action.tap()
        XCTAssertTrue(network.waitForExistence(timeout: 5))
        XCTAssertTrue(network.label.contains("Studio Network"))
        XCTAssertFalse(title.exists)
    }

    func verifyWiFiScanFailure(
        _ app: XCUIApplication, server: LoopbackMinerServer, nearbyNetworks: String, appearance: String
    ) {
        let action = app.buttons["endpoint.send"]
        let title = app.staticTexts["endpoint.wifi.failure.title"]
        let guidance = app.staticTexts["endpoint.wifi.failure.guidance"]
        let reason = app.staticTexts["endpoint.wifi.failure.error"]
        let network = app.descendants(matching: .any)["endpoint.wifi.network.3"].firstMatch

        server.setWiFiScanResponse(status: 503, json: #"{"error":"Temporarily unavailable"}"#)
        action.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Wi-Fi scan failed")
        XCTAssertTrue(guidance.label.contains("reach the miner"))
        XCTAssertTrue(reason.label.contains("HTTP 503"))
        XCTAssertEqual(action.label, "Retry scan")
        let options = app.buttons["Request options"]
        for element in [title, guidance, reason, action, options] {
            XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
        }
        XCTAssertGreaterThanOrEqual(action.frame.height.rounded(), 44)
        XCTAssertFalse(network.exists)
        XCTAssertFalse(app.staticTexts["endpoint.wifi.results"].exists)
        XCTAssertFalse(app.buttons["endpoint.wifi.rawResponse"].exists)
        saveScreenshot("168-iphone-wifi-scan-failure-\(appearance)", app: app)

        server.setWiFiScanResponse(status: 200, json: nearbyNetworks)
        action.tap()
        XCTAssertTrue(network.waitForExistence(timeout: 5))
        XCTAssertTrue(network.label.contains("Studio Network"))
        XCTAssertEqual(action.label, "Scan again")
        XCTAssertFalse(title.exists)
    }

    func testCurrentASICConfigurationInBothAppearances() throws {
        continueAfterFailure = false
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let configuration = """
            {"ASICModel":"BM1370","deviceModel":"Gamma","asicCount":1,"defaultFrequency":525,
             "frequencyOptions":[450,475,500,525,550],"defaultVoltage":1150,"voltageOptions":[1050,1100,1150,1200]}
            """

        for appearance in ["dark", "light"] {
            server.setASICResponse(status: 200, json: configuration)
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentTools(app)
            let asicPath = "/api/system/asic"
            let previousReads = server.journal.filter { $0.path == asicPath }.count
            let destination = app.buttons["settings.tools.asic"]
            reveal(destination, in: app)
            destination.tap()

            XCTAssertTrue(app.staticTexts["endpoint.asic.title"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["No configuration loaded"].exists)
            XCTAssertEqual(server.journal.filter { $0.path == asicPath }.count, previousReads)
            let action = app.buttons["endpoint.send"]
            action.tap()
            let model = app.staticTexts["endpoint.asic.model"]
            XCTAssertTrue(model.waitForExistence(timeout: 5))
            XCTAssertEqual(model.label, "BM1370")
            XCTAssertEqual(app.staticTexts["endpoint.asic.count"].label, "1")
            XCTAssertEqual(app.staticTexts["endpoint.asic.deviceModel"].label, "Gamma")
            XCTAssertEqual(app.staticTexts["endpoint.asic.frequency.default"].label, "525 MHz")
            XCTAssertEqual(app.staticTexts["endpoint.asic.voltage.default"].label, "1150 mV")
            XCTAssertTrue(app.staticTexts["endpoint.asic.frequency.options"].label.contains("550"))
            XCTAssertTrue(app.staticTexts["endpoint.asic.voltage.options"].label.contains("1200"))
            XCTAssertEqual(action.label, "Read again")
            saveScreenshot("55-iphone-\(appearance)", app: app)

            verifyASICConfigurationUnavailable(app, server: server, configuration: configuration, appearance: appearance)
            verifyASICConfigurationReadFailure(app, server: server, configuration: configuration, appearance: appearance)
            if appearance == "dark" {
                verifyASICConfigurationFallbacks(app, server: server)
            }
            let reads = server.journal.filter { $0.path == asicPath }
            XCTAssertEqual(reads.count, previousReads + (appearance == "dark" ? 7 : 5))
            XCTAssertTrue(reads.allSatisfy { $0.method == "GET" && $0.body.isEmpty })
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func verifyASICConfigurationUnavailable(
        _ app: XCUIApplication, server: LoopbackMinerServer, configuration: String, appearance: String
    ) {
        let action = app.buttons["endpoint.send"]
        let title = app.staticTexts["endpoint.asic.unavailable.title"]
        let guidance = app.staticTexts["endpoint.asic.unavailable.guidance"]
        let rawResponse = app.buttons["endpoint.asic.rawResponse"]
        let model = app.staticTexts["endpoint.asic.model"]

        server.setASICResponse(status: 200, json: #"{"status":"custom response"}"#)
        action.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Configuration details unavailable")
        XCTAssertTrue(guidance.label.contains("configuration fields in the firmware reply"))
        XCTAssertEqual(rawResponse.label, "View raw response")
        XCTAssertFalse(model.exists)
        for element in [title, guidance, rawResponse, action] {
            XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
        }
        saveScreenshot("160-iphone-asic-configuration-unavailable-\(appearance)", app: app)

        let beforeOpening = server.journal.count
        rawResponse.tap()
        XCTAssertTrue(app.buttons["Prepare export file"].exists)
        let contents = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "custom response")).firstMatch
        let expandedReply = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            contents.exists && contents.frame.height >= 35 && app.frame.contains(contents.frame)
        }, object: nil)
        wait(for: [expandedReply], timeout: 5)
        XCTAssertEqual(server.journal.count, beforeOpening)
        saveScreenshot("160-iphone-asic-configuration-unavailable-expanded-\(appearance)", app: app)

        server.setASICResponse(status: 200, json: configuration)
        action.tap()
        XCTAssertTrue(model.waitForExistence(timeout: 5))
        XCTAssertEqual(model.label, "BM1370")
        XCTAssertFalse(title.exists)
    }

    func verifyASICConfigurationReadFailure(
        _ app: XCUIApplication, server: LoopbackMinerServer, configuration: String, appearance: String
    ) {
        let action = app.buttons["endpoint.send"]
        let title = app.staticTexts["endpoint.asic.failure.title"]
        let guidance = app.staticTexts["endpoint.asic.failure.guidance"]
        let reason = app.staticTexts["endpoint.asic.failure.error"]
        let model = app.staticTexts["endpoint.asic.model"]

        server.setASICResponse(status: 503, json: #"{"error":"Temporarily unavailable"}"#)
        action.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Configuration read failed")
        XCTAssertTrue(guidance.label.contains("Check the miner’s connection"))
        XCTAssertTrue(reason.label.contains("HTTP 503"))
        XCTAssertEqual(action.label, "Retry read")
        for element in [title, guidance, reason, action, app.buttons["Request options"]] {
            XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
        }
        XCTAssertGreaterThanOrEqual(action.frame.height.rounded(), 44)
        XCTAssertFalse(model.exists)
        XCTAssertFalse(app.staticTexts["Read from this miner"].exists)
        XCTAssertFalse(app.buttons["endpoint.asic.rawResponse"].exists)
        saveScreenshot("169-iphone-asic-configuration-read-failure-\(appearance)", app: app)

        server.setASICResponse(status: 200, json: configuration)
        action.tap()
        XCTAssertTrue(model.waitForExistence(timeout: 5))
        XCTAssertEqual(model.label, "BM1370")
        XCTAssertEqual(action.label, "Read again")
        XCTAssertFalse(title.exists)
    }

    func verifyASICConfigurationFallbacks(_ app: XCUIApplication, server: LoopbackMinerServer) {
        let action = app.buttons["endpoint.send"]
        server.setASICResponse(status: 200, json: #"{"asicModel":"PartialASIC","chipCount":2,"frequencyOptions":[500]}"#)
        action.tap()
        XCTAssertTrue(app.staticTexts["PartialASIC"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["endpoint.asic.count"].label, "2")
        XCTAssertEqual(app.staticTexts["endpoint.asic.frequency.default"].label, "Not reported")
        XCTAssertEqual(app.staticTexts["endpoint.asic.frequency.options"].label, "500")
        XCTAssertEqual(app.staticTexts["endpoint.asic.voltage.options"].label, "Not reported")

        server.setASICResponse(status: 404, json: #"{"error":"Unsupported endpoint"}"#)
        action.tap()
        XCTAssertTrue(app.staticTexts["endpoint.asic.failure.title"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["endpoint.asic.failure.error"].label.contains("HTTP 404"))
    }

    func captureBinaryUpdateInBothAppearances(
        route: String, screen: String, screenshot: String, inspect: (XCUIApplication) -> Void = { _ in }
    ) throws {
        continueAfterFailure = false
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentTools(app)
            let destination = app.buttons["settings.tools.\(route)"]
            reveal(destination, in: app)
            destination.tap()

            XCTAssertTrue(app.staticTexts["endpoint.\(screen).title"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["601"].exists)
            XCTAssertTrue(app.staticTexts["v2.13.0"].exists)
            XCTAssertTrue(app.staticTexts["No image selected"].exists)
            let chooseFile = app.buttons["endpoint.\(screen).chooseFile"]
            let review = app.buttons["endpoint.send"]
            XCTAssertTrue(chooseFile.isHittable)
            XCTAssertTrue(review.exists)
            XCTAssertFalse(review.isEnabled)
            inspect(app)
            saveScreenshot("\(screenshot)-iphone-\(appearance)", app: app)

            if appearance == "light" {
                chooseFile.tap()
                let cancel = app.buttons["Cancel"].firstMatch
                XCTAssertTrue(cancel.waitForExistence(timeout: 5))
                cancel.tap()
                XCTAssertTrue(chooseFile.waitForExistence(timeout: 5))
                XCTAssertFalse(review.isEnabled)
            }
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentCompatibilityCheckInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let asic = #"{"ASICModel":"BM1370","deviceModel":"Gamma","asicCount":1}"#
        server.setASICResponse(status: 200, json: asic)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMinerSettings(app)
            let destination = app.buttons["settings.preview.compatibility"]
            reveal(destination, in: app)
            XCTAssertTrue(destination.isHittable)
            let beforeOpening = server.journal.count
            destination.tap()

            XCTAssertTrue(app.staticTexts["compatibility.title"].waitForExistence(timeout: 5))
            let status = app.descendants(matching: .any)["compatibility.status"].firstMatch
            XCTAssertTrue(status.label.contains("Both reads supported"))
            XCTAssertEqual(server.journal.count, beforeOpening)
            let button = app.buttons["compatibility.check"]
            XCTAssertEqual(button.label, "Check again")
            button.tap()
            let checked = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label CONTAINS %@", "Both reads supported"), object: status
            )
            XCTAssertEqual(XCTWaiter.wait(for: [checked], timeout: 10), .completed)
            let requests = server.journal.dropFirst(beforeOpening)
            XCTAssertEqual(requests.map(\.path).sorted(), ["/api/system/asic", "/api/system/info"])
            XCTAssertTrue(requests.allSatisfy { $0.method == "GET" && $0.body.isEmpty })
            XCTAssertTrue(server.writes.isEmpty)
            let stamp = app.descendants(matching: .any)["compatibility.checkedAt"].firstMatch
            XCTAssertTrue(stamp.label.contains("Checked"))
            for id in ["compatibility.infoStatus", "compatibility.asicStatus"] {
                let result = app.descendants(matching: .any)[id].firstMatch
                XCTAssertTrue(result.label.contains("Supported"))
            }
            saveScreenshot("56-iphone-\(appearance)", app: app)

            verifyIncompleteCompatibility(app, server: server, asic: asic, appearance: appearance)
            app.terminate()
        }
    }

    func verifyIncompleteCompatibility(
        _ app: XCUIApplication, server: LoopbackMinerServer, asic: String, appearance: String
    ) {
        let before = server.journal.count
        let status = app.descendants(matching: .any)["compatibility.status"].firstMatch
        let infoResult = app.descendants(matching: .any)["compatibility.infoStatus"].firstMatch
        let asicResult = app.descendants(matching: .any)["compatibility.asicStatus"].firstMatch
        let retry = app.buttons["compatibility.retry"]
        server.setASICResponse(status: 503, json: #"{"error":"Temporarily unavailable"}"#)
        app.buttons["compatibility.check"].tap()

        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertEqual(retry.label, "Try again")
        XCTAssertTrue(status.label.contains("Check incomplete"))
        XCTAssertTrue(status.label.contains("ASIC configuration couldn’t be read"))
        XCTAssertTrue(infoResult.label.contains("Supported"))
        XCTAssertTrue(asicResult.label.contains("Could not check"))
        XCTAssertTrue(asicResult.label.contains("HTTP 503"))
        for element in [status, retry, infoResult, asicResult] {
            XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
        }
        XCTAssertGreaterThanOrEqual(retry.frame.height.rounded(), 44)
        saveScreenshot("166-iphone-compatibility-check-incomplete-\(appearance)", app: app)

        server.setASICResponse(status: 200, json: asic)
        retry.tap()
        let recovered = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "Both reads supported"),
                                                  object: status)
        wait(for: [recovered], timeout: 5)
        XCTAssertFalse(retry.exists)
        XCTAssertTrue(asicResult.label.contains("Supported"))
        let reads = server.journal.dropFirst(before)
        XCTAssertEqual(reads.map(\.path).sorted(), ["/api/system/asic", "/api/system/asic", "/api/system/info", "/api/system/info"])
        XCTAssertTrue(reads.allSatisfy { $0.method == "GET" && $0.body.isEmpty })
        XCTAssertTrue(server.writes.isEmpty)
    }

    func testCurrentEndpointExplorerInBothAppearances() throws {
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        server.setASICResponse(status: 200, json: #"{"ASICModel":"BM1370","deviceModel":"Gamma","asicCount":1}"#)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let destination = app.buttons["detail.endpointExplorer"]
            reveal(destination, in: app)
            XCTAssertTrue(destination.isHittable)
            let beforeOpening = server.journal.count
            destination.tap()

            XCTAssertTrue(app.staticTexts["endpointCatalog.title"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["endpointCatalog.count"].label, "24 operations")
            XCTAssertTrue(app.staticTexts["Detected: Supported"].firstMatch.exists)
            XCTAssertEqual(server.journal.count, beforeOpening)
            saveScreenshot("57-iphone-\(appearance)", app: app)

            if appearance == "dark" {
                verifyEndpointSearch(app)
                verifyEndpointScopeAndReview(app)
            }
            XCTAssertEqual(server.journal.count, beforeOpening, "Browsing catalog and review screens sends no requests.")
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentEndpointExplorerNoResultsInBothAppearances() throws {
        continueAfterFailure = false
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
            let destination = app.buttons["detail.endpointExplorer"]
            reveal(destination, in: app)
            let requestCount = server.journal.count
            destination.tap()

            let reads = app.buttons["Reads"]
            XCTAssertTrue(reads.waitForExistence(timeout: 6))
            reads.tap()
            let search = app.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 5))
            search.tap()
            search.typeText("missing route")

            let title = app.staticTexts["endpointCatalog.empty.title"]
            let guidance = app.staticTexts["endpointCatalog.empty.guidance"]
            let clear = app.buttons["endpointCatalog.clear"]
            let count = app.staticTexts["endpointCatalog.count"]
            let info = app.buttons["endpointCatalog.row.GET /api/system/info"]
            XCTAssertTrue(clear.waitForExistence(timeout: 5))
            XCTAssertEqual(title.label, "No matching endpoints")
            XCTAssertEqual(guidance.label, "Try a different method, path, or operation name.")
            XCTAssertEqual(count.label, "0 operations")
            XCTAssertFalse(info.exists)
            XCTAssertEqual(clear.label, "Clear search")
            XCTAssertGreaterThanOrEqual(clear.frame.height, 44)
            XCTAssertTrue(clear.isHittable)

            let submit = app.keyboards.buttons["Search"]
            if submit.isHittable { submit.tap() }
            XCTAssertEqual(search.value as? String, "missing route")
            for element in [title, guidance, clear] {
                XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
            }
            saveScreenshot("209-iphone-endpoint-search-empty-\(appearance)", app: app)

            clear.tap()
            XCTAssertTrue(info.waitForExistence(timeout: 5))
            XCTAssertEqual(count.label, "12 operations")
            XCTAssertFalse(title.exists)
            XCTAssertEqual(server.journal.count, requestCount)
            app.terminate()
        }
    }
}
