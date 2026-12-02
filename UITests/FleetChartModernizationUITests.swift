import XCTest

/// UI tests verifying native chart selection, legend scrubbing, deselection, and window paging.
@MainActor
final class FleetChartModernizationUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testChartTapSelectionAndClearLifecycle() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo"]
        app.launch()
        defer { app.terminate() }

        XCTAssertTrue(app.navigationBars["Hash Fleet"].waitForExistence(timeout: 10))

        XCTAssertFalse(app.buttons["dashboard.historyDisclosure"].exists)
        XCTAssertTrue(app.buttons["dashboard.historyRange.oneMinute"].waitForExistence(timeout: 5))
        showIndividualHistory(in: app)

        // Reveal the history section content
        let dailyHeader = app.staticTexts.containing(NSPredicate(format: "label CONTAINS '1-minute average'")).firstMatch
        reveal(dailyHeader, in: app)
        XCTAssertTrue(dailyHeader.waitForExistence(timeout: 5))

        let chart = historyChart(in: app)
        reveal(chart, in: app)
        XCTAssertEqual(chart.label, "Simulated hashrate history by miner")
        let unselectedValue = try XCTUnwrap(chart.value as? String)
        XCTAssertTrue(unselectedValue.contains("Last minute"), unselectedValue)
        XCTAssertTrue(unselectedValue.contains("Comparing 3 miners"), unselectedValue)

        // Tap on the chart plot area (inset from margins) to select nearest valid point
        let chartPoint = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.5))
        chartPoint.tap()

        // Verify selected rate and timestamp appear
        let selectionRate = app.staticTexts["dashboard.historySelection.rate"]
        XCTAssertTrue(selectionRate.waitForExistence(timeout: 4))
        let selectionTime = app.staticTexts["dashboard.historySelection.timestamp"]
        XCTAssertTrue(selectionTime.exists)
        waitForValue(chart, containing: "Last minute. Selected reading at")

        let selectedScreenshot = XCTAttachment(screenshot: app.screenshot())
        selectedScreenshot.name = "Interactive chart selected reading"
        selectedScreenshot.lifetime = .keepAlways
        add(selectedScreenshot)

        // Clear selection
        let clearBtn = app.buttons["dashboard.historySelection.clear"]
        XCTAssertTrue(clearBtn.waitForExistence(timeout: 3))
        XCTAssertGreaterThanOrEqual(clearBtn.frame.width, 44)
        XCTAssertGreaterThanOrEqual(clearBtn.frame.height, 44)
        let dailyControl = app.buttons["dashboard.historyRange.oneMinute"]
        let legend = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "dashboard.historyLegend.item."
        )).firstMatch
        reveal(legend, in: app)
        XCTAssertFalse(legend.label.isEmpty)
        XCTAssertTrue(dailyControl.exists)
        XCTAssertLessThanOrEqual(dailyControl.frame.maxY, legend.frame.minY,
                                 "Range controls must stay above, not overlap selected miner readings")
        let legendScreenshot = XCTAttachment(screenshot: app.screenshot())
        legendScreenshot.name = "Selected legend and separate page controls"
        legendScreenshot.lifetime = .keepAlways
        add(legendScreenshot)
        reveal(clearBtn, in: app)
        clearBtn.tap()

        // Verify unselected summary returns
        XCTAssertFalse(clearBtn.exists)
        waitForValue(chart, containing: unselectedValue)
        XCTAssertTrue(staticText(containing: "1-minute average", in: app).waitForExistence(timeout: 3))
    }

    func testChartPagingAcrossWindowsWorksUnselected() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo"]
        app.launch()
        defer { app.terminate() }

        XCTAssertTrue(app.navigationBars["Hash Fleet"].waitForExistence(timeout: 10))

        XCTAssertFalse(app.buttons["dashboard.historyDisclosure"].exists)
        XCTAssertTrue(app.buttons["dashboard.historyRange.oneMinute"].waitForExistence(timeout: 5))
        showIndividualHistory(in: app)

        let dailyHeader = app.staticTexts.containing(NSPredicate(format: "label CONTAINS '1-minute average'")).firstMatch
        reveal(dailyHeader, in: app)
        waitForValue(historyChart(in: app), containing: "Last minute")

        // Start the swipe in the summary header, outside the chart plot's tap/selection
        // gesture. This exercises the parent timeframe pager without colliding with scrub.
        let dailyPage = app.descendants(matching: .any)["dashboard.historyWindow.daily"].firstMatch
        XCTAssertTrue(dailyPage.waitForExistence(timeout: 5), app.debugDescription)
        let headerY = (dailyHeader.frame.midY - dailyPage.frame.minY) / dailyPage.frame.height
        XCTAssertTrue((0...1).contains(headerY))
        let start = dailyPage.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: headerY))
        let end = dailyPage.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: headerY))
        start.press(forDuration: 0.01, thenDragTo: end)
        expectEmptyHistoryWindow("savedDay", caption: "· Last day ·", in: app)

        app.chooseSavedHistoryWindow("weekly")
        expectEmptyHistoryWindow("weekly", caption: "· Last 7 days ·", in: app)

        app.chooseSavedHistoryWindow("monthly")
        expectEmptyHistoryWindow("monthly", caption: "· Last 30 days ·", in: app)
    }

    func testChartScrubbingUpdatesSelection() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--demo"]
        app.launch()
        defer { app.terminate() }

        XCTAssertTrue(app.navigationBars["Hash Fleet"].waitForExistence(timeout: 10))

        XCTAssertFalse(app.buttons["dashboard.historyDisclosure"].exists)
        XCTAssertTrue(app.buttons["dashboard.historyRange.oneMinute"].waitForExistence(timeout: 5))
        showIndividualHistory(in: app)

        let dailyHeader = app.staticTexts.containing(NSPredicate(format: "label CONTAINS '1-minute average'")).firstMatch
        reveal(dailyHeader, in: app)
        XCTAssertTrue(dailyHeader.waitForExistence(timeout: 5))

        let chart = historyChart(in: app)
        reveal(chart, in: app)
        XCTAssertTrue(chart.waitForExistence(timeout: 5))

        // Tap at 35% across the plot area
        let startCoord = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5))
        startCoord.tap()

        let clearBtn = app.buttons["dashboard.historySelection.clear"]
        XCTAssertTrue(clearBtn.waitForExistence(timeout: 4))

        let initialTime = app.staticTexts["dashboard.historySelection.timestamp"].label
        XCTAssertFalse(initialTime.isEmpty)

        // Drag/scrub to 75% across the plot area
        let endCoord = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5))
        startCoord.press(forDuration: 0.2, thenDragTo: endCoord)

        // Verify selection is still visible
        XCTAssertTrue(clearBtn.exists)
        let newTimeLabel = app.staticTexts["dashboard.historySelection.timestamp"]
        XCTAssertTrue(newTimeLabel.waitForExistence(timeout: 3))

        // Verify timestamp updated from scrubbing
        let newTime = newTimeLabel.label
        XCTAssertNotEqual(newTime, initialTime,
                          "Scrubbing should update selected timestamp from \(initialTime) to a new sample")

        // Verify parent TabView did NOT swipe to weekly: heading must remain on the selected 1m range
        waitForValue(chart, containing: "Last minute. Selected reading at")
    }

    func testRecordedChartUpdatesInPlaceAfterReadOnlyRefresh() throws {
        let server = try LoopbackMinerServer()
        func publish(_ rate: Int) {
            server.setInfoResponse(status: 200, json: """
                {"ASICModel":"BM1370","hostname":"chart-check","hashRate":\(rate),
                 "temp":51,"power":20,"uptimeSeconds":1200,"version":"v2.13.0"}
                """)
        }
        publish(650)
        let address = try server.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        app.launchArguments = ["--ui-testing", "--ui-test-discovery=empty",
                               "--ui-test-loopback-review-port=\(port)", "--ui-test-loopback-manual-refresh"]
        app.launch()

        let chart = historyChart(in: app)
        reveal(chart, in: app)
        XCTAssertEqual(chart.label, "Recorded fleet hashrate history")
        waitForValue(chart, containing: "650 GH/s")
        let initialValue = chart.value as? String
        let firstReads = server.journal.filter { $0.method == "GET" && $0.path == "/api/system/info" }.count
        XCTAssertGreaterThan(firstReads, 0)

        publish(1350)
        app.buttons["dashboard.settingsMenu"].tap()
        let refresh = app.buttons["Refresh fleet"]
        XCTAssertTrue(refresh.waitForExistence(timeout: 5), app.debugDescription)
        refresh.tap()

        waitForValue(chart, containing: "First reading: 650 GH/s. Latest reading: 1.35 TH/s.")
        XCTAssertNotEqual(chart.value as? String, initialValue)
        XCTAssertEqual(chart.label, "Recorded fleet hashrate history")
        XCTAssertGreaterThan(server.journal.filter { $0.method == "GET" && $0.path == "/api/system/info" }.count,
                             firstReads)
        XCTAssertTrue(server.writes.isEmpty)

        reveal(chart, in: app)
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Recorded chart after read-only loopback refresh"
        capture.lifetime = .keepAlways
        add(capture)
    }

    private func historyChart(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "dashboard.historyChart").firstMatch
    }

    private func waitForValue(_ element: XCUIElement, containing text: String, file: StaticString = #filePath,
                              line: UInt = #line) {
        let valueMatches = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND value CONTAINS %@", text),
                                                     object: element)
        let result = XCTWaiter.wait(for: [valueMatches], timeout: 8)
        XCTAssertEqual(result, .completed, "Expected chart value containing \(text), got \(element.debugDescription)",
                       file: file, line: line)
    }

    private func expectEmptyHistoryWindow(_ window: String, caption: String, in app: XCUIApplication) {
        XCTAssertTrue(staticText(containing: caption, in: app).waitForExistence(timeout: 5), app.debugDescription)
        let page = app.descendants(matching: .any).matching(identifier: "dashboard.historyWindow.\(window)").firstMatch
        let empty = page.staticTexts["dashboard.historyEmpty.title"].firstMatch
        XCTAssertTrue(empty.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(empty.isHittable)
        XCTAssertEqual(empty.label, "No readings in this time window yet.")
        XCTAssertFalse(app.buttons["dashboard.historySelection.clear"].exists)
    }

    private func showIndividualHistory(in app: XCUIApplication) {
        let daily = app.buttons["dashboard.historyRange.oneMinute"]
        reveal(daily, in: app)
        daily.tap()
        let mode = app.buttons["dashboard.historyDisplay"]
        reveal(mode, in: app)
        mode.tap()
        let individual = app.buttons["Individual miners"].firstMatch
        XCTAssertTrue(individual.waitForExistence(timeout: 5))
        individual.tap()
        XCTAssertEqual(mode.value as? String, "Individual miners")
    }

    private func staticText(containing fragment: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", fragment)).firstMatch
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<24 {
            if element.exists && element.isHittable { return }
            let isAboveViewport = element.exists && element.frame.maxY < app.navigationBars.firstMatch.frame.maxY
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: isAboveViewport ? 0.35 : 0.65))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: isAboveViewport ? 0.65 : 0.35))
            start.press(forDuration: 0.01, thenDragTo: end)
        }
        XCTAssertTrue(element.exists && element.isHittable, "Expected reachable card control: \(element)")
    }
}
