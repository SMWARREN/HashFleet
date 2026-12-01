import XCTest

extension FleetPageCaptureUITests {
    func testCurrentTuningReviewInBothAppearances() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.enableTuningWrites(frequency: 550, coreVoltage: 1120)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openTuningCapture(app)

            let frequency = app.buttons["tuning.preview.frequency.increase"]
            reveal(frequency, in: app)
            frequency.tap()
            let voltage = app.buttons["tuning.preview.coreVoltage.increase"]
            reveal(voltage, in: app)
            voltage.tap()
            let review = app.buttons["tuning.preview.review"]
            reveal(review, in: app)
            review.tap()

            let target = app.staticTexts["tuning.preview.target"]
            XCTAssertTrue(target.waitForExistence(timeout: 5))
            XCTAssertTrue(target.label.contains("127.0.0.1:\(port)"))
            let frequencyChange = app.descendants(matching: .any)["tuning.preview.change.frequency"].firstMatch
            XCTAssertTrue(frequencyChange.label.contains("550 MHz"))
            XCTAssertTrue(frequencyChange.label.contains("551 MHz"))
            let voltageChange = app.descendants(matching: .any)["tuning.preview.change.coreVoltage"].firstMatch
            XCTAssertTrue(voltageChange.label.contains("1120 mV"))
            XCTAssertTrue(voltageChange.label.contains("1125 mV"))
            let expected = ["frequency": 551, "coreVoltage": 1125]
            let json = app.staticTexts["tuning.preview.json"]
            XCTAssertEqual(try JSONSerialization.jsonObject(with: Data(json.label.utf8)) as? [String: Int], expected)
            let confirm = app.buttons["tuning.preview.confirm"]
            XCTAssertTrue(confirm.isHittable)
            XCTAssertFalse(confirm.isEnabled)
            let acknowledge = app.switches["tuning.preview.acknowledge"]
            reveal(acknowledge, in: app)
            acknowledge.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            XCTAssertTrue(confirm.isEnabled)
            XCTAssertTrue(server.writes.isEmpty)
            saveScreenshot("107-iphone-review-tuning-\(appearance)", app: app)

            if appearance == "light" {
                app.buttons["tuning.preview.cancel"].tap()
                XCTAssertTrue(target.waitForNonExistence(timeout: 5))
                XCTAssertTrue(review.isEnabled)
                XCTAssertTrue(server.writes.isEmpty)
            } else {
                confirm.tap()
                XCTAssertTrue(target.waitForNonExistence(timeout: 10), app.debugDescription)
                let result = app.staticTexts["tuning.preview.result"]
                XCTAssertTrue(result.waitForExistence(timeout: 5))
                XCTAssertTrue(result.label.contains("Fresh readback verified"))
                XCTAssertEqual(server.writes.count, 1)
                let write = try XCTUnwrap(server.writes.first)
                XCTAssertEqual(try JSONSerialization.jsonObject(with: write.body) as? [String: Int], expected)
            }
            app.terminate()
        }
    }

    func testCurrentTuningSettingsInBothViewsAndAppearances() throws {
        continueAfterFailure = false
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: """
        {"hostname":"workshop-gamma","version":"v2.13.0","macAddr":"02:00:00:00:00:01","ASICModel":"BM1370",
         "hashRate":1234,"power":19.5,"temp":51,"fanspeed":65,"fanrpm":4200,"voltage":5000,
         "frequency":550,"actualFrequency":547,"coreVoltage":1120,"coreVoltageActual":1108,
         "uptimeSeconds":1200,"stratumURL":"stratum.ckpool.org"}
        """)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["dark", "light"] {
            for mode in ["full", "essentials"] {
                app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                       "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
                if mode == "essentials" { app.launchArguments.append("--ui-test-dashboard-essentials") }
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                app.launch()
                openTuningCapture(app)

                let action = app.buttons[mode == "essentials" ? "tuning.preview.apply" : "tuning.preview.review"]
                XCTAssertFalse(action.isEnabled)
                app.buttons["tuning.preview.frequency.increase"].tap()
                XCTAssertEqual(app.textFields["tuning.preview.frequency.input"].value as? String, "551")
                XCTAssertEqual(app.staticTexts["tuning.preview.frequency.configured"].label, "Configured 550 MHz")
                XCTAssertEqual(app.staticTexts["tuning.preview.readings.clock"].label, "547 MHz")
                XCTAssertEqual(app.staticTexts["tuning.preview.readings.voltage"].label, "1108 mV")
                XCTAssertEqual(app.textFields["tuning.preview.coreVoltage.input"].value as? String, "1120")
                XCTAssertTrue(action.isEnabled)
                XCTAssertTrue(server.writes.isEmpty)
                saveScreenshot("31-iphone-\(mode)-\(appearance)", app: app)

                if mode == "full" {
                    verifyTuningReviewCanBeCanceled(app, action: action, server: server)
                }
                app.terminate()
            }
        }
    }

    func testCurrentAdvancedTuningWorkspaceInBothViewsAndAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        server.setInfoResponse(status: 200, json: """
        {"hostname":"workshop-gamma","version":"v2.13.0","macAddr":"02:00:00:00:00:01","ASICModel":"BM1370",
         "hashRate":1234,"power":19.5,"temp":51,"fanspeed":65,"fanrpm":4200,"voltage":5000,
         "frequency":550,"actualFrequency":547,"coreVoltage":1120,"coreVoltageActual":1108,
         "uptimeSeconds":1200,"stratumURL":"stratum.ckpool.org"}
        """)
        server.setASICResponse(status: 200, json: #"{"ASICModel":"BM1370","asicCount":1,"defaultFrequency":550,"defaultVoltage":1120,"frequencyOptions":[550,560],"voltageOptions":[1120,1145]}"#)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for (mode, appearance) in [("full", "light"), ("full", "dark"), ("essentials", "light"), ("essentials", "dark")] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if mode == "essentials" { app.launchArguments.append("--ui-test-dashboard-essentials") }
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openTuningCapture(app)

            let toggle = app.switches["tuningSession.advancedToggle"]
            let safety = app.staticTexts["tuningSession.safetyTitle"]
            let risk = app.switches["tuningSession.riskAcknowledgement"]
            let frequency = app.buttons["tuningSession.master.plus10"]
            let voltage = app.buttons["tuningSession.voltage.plusCoarse"]
            let jump = app.buttons["tuningSession.jump.apply"]
            let apply = app.buttons["tuningSession.apply"]
            let payload = app.staticTexts["tuningSession.payload"]
            func tapSwitch(_ control: XCUIElement) {
                control.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
            }
            func fits(_ elements: [XCUIElement]) {
                for element in elements {
                    XCTAssertTrue(element.isHittable && app.frame.contains(element.frame), element.identifier)
                }
            }

            tapSwitch(toggle)
            XCTAssertTrue(safety.waitForExistence(timeout: 5))
            XCTAssertEqual(safety.label, "Safety gate")
            XCTAssertTrue(risk.label.contains("I understand the hardware and overheating risks"))
            if risk.value as? String == "1" { tapSwitch(risk) }
            XCTAssertEqual(risk.value as? String, "0")
            fits([toggle, safety, risk, frequency])
            XCTAssertGreaterThanOrEqual(frequency.frame.height.rounded(), 44)
            saveScreenshot("231-iphone-advanced-tuning-\(mode)-\(appearance)", app: app)

            tapSwitch(risk)
            XCTAssertEqual(risk.value as? String, "1")
            frequency.tap()
            let gutterStart = app.coordinate(withNormalizedOffset: CGVector(dx: 0.10, dy: 0.79))
            let gutterEnd = app.coordinate(withNormalizedOffset: CGVector(dx: 0.10, dy: 0.51))
            for _ in 0..<4 where !voltage.isHittable {
                gutterStart.press(forDuration: 0.01, thenDragTo: gutterEnd)
            }
            XCTAssertTrue(voltage.isHittable)
            voltage.tap()
            XCTAssertTrue(server.writes.isEmpty)

            XCTAssertTrue(jump.isHittable)
            jump.tap()
            XCTAssertTrue(payload.waitForExistence(timeout: 5))
            fits([apply, payload])
            XCTAssertTrue(apply.isEnabled)
            let expected = ["frequency": 560, "coreVoltage": 1145]
            XCTAssertEqual(try JSONSerialization.jsonObject(with: Data(payload.label.utf8)) as? [String: Int], expected)
            saveScreenshot("231-iphone-advanced-tuning-staged-\(mode)-\(appearance)", app: app)

            apply.tap()
            let confirmation = app.staticTexts["tuningSession.confirmation.title"]
            let cancel = app.buttons["tuningSession.confirmation.cancel"]
            let confirm = app.buttons["tuningSession.confirmation.apply"]
            let json = app.staticTexts["tuningSession.confirmation.json"]
            XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
            fits([confirmation, app.staticTexts["tuningSession.confirmation.address"],
                  app.staticTexts["tuningSession.confirmation.summary"], json, cancel, confirm])
            XCTAssertEqual(try JSONSerialization.jsonObject(with: Data(json.label.utf8)) as? [String: Int], expected)
            XCTAssertTrue(server.writes.isEmpty)
            saveScreenshot("231-iphone-advanced-tuning-confirmation-\(mode)-\(appearance)", app: app)
            cancel.tap()
            XCTAssertTrue(confirmation.waitForNonExistence(timeout: 5))
            XCTAssertTrue(apply.isEnabled)
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    private func openTuningCapture(_ app: XCUIApplication) {
        let miner = minerCard(named: "Loopback review fixture", in: app)
        XCTAssertTrue(miner.waitForExistence(timeout: 10))
        let connected = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS[c] 'online'"), object: miner
        )
        XCTAssertEqual(XCTWaiter.wait(for: [connected], timeout: 10), .completed)
        reveal(miner, in: app)
        miner.tap()

        let settings = app.buttons["detail.previewControls.settings"]
        reveal(settings, in: app)
        XCTAssertTrue(settings.isHittable)
        settings.tap()
        let tuning = app.buttons["settings.preview.tuning"]
        reveal(tuning, in: app)
        XCTAssertTrue(tuning.isHittable)
        tuning.tap()
        XCTAssertTrue(app.staticTexts["tuning.preview.readings"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.textFields["tuning.preview.frequency.input"].exists)
    }

    private func verifyTuningReviewCanBeCanceled(_ app: XCUIApplication, action: XCUIElement, server: LoopbackMinerServer) {
        reveal(action, in: app)
        action.tap()
        let json = app.staticTexts["tuning.preview.json"]
        XCTAssertTrue(json.waitForExistence(timeout: 5))
        XCTAssertEqual(try? JSONSerialization.jsonObject(with: Data(json.label.utf8)) as? [String: Int],
                       ["frequency": 551])
        XCTAssertFalse(app.buttons["tuning.preview.confirm"].isEnabled)
        app.buttons["tuning.preview.cancel"].tap()
        XCTAssertTrue(action.waitForExistence(timeout: 5))
        XCTAssertTrue(server.writes.isEmpty)
    }
}
