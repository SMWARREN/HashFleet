import XCTest

extension FleetPageCaptureUITests {
    func testCurrentMinerWebPageInBothAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let outside = try LoopbackMinerServer()
        let address = try server.start()
        let outsideAddress = try outside.start()
        let port = try XCTUnwrap(address.split(separator: ":").last)
        outside.enableWebPage()
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        server.setWebPage(minerWebFixture(externalAddress: outsideAddress))
        server.setWebPage("<!doctype html><h1>Miner readings</h1>", path: "/readings")
        let app = XCUIApplication()
        defer { app.terminate(); outside.stop(); server.stop() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMiner(app)
            let status = app.buttons["detail.statusDisclosure"]
            reveal(status, in: app)
            status.tap()
            let link = app.buttons["detail.address"]
            reveal(link, in: app)
            link.tap()

            let navigation = app.navigationBars["Miner web page"]
            XCTAssertTrue(navigation.waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["minerWeb.address"].label, "http://\(address)")
            let homepage = app.webViews.staticTexts["Workshop Gamma"]
            XCTAssertTrue(homepage.waitForExistence(timeout: 10))
            let reload = app.buttons["minerWeb.reload"]
            XCTAssertTrue(reload.isHittable)
            saveScreenshot("117-iphone-miner-web-\(appearance)", app: app)

            if appearance == "light" {
                app.webViews.links["Firmware reference"].tap()
                XCTAssertTrue(homepage.isHittable)
                app.webViews.links["View readings"].tap()
                XCTAssertTrue(app.webViews.staticTexts["Miner readings"].waitForExistence(timeout: 5))
                XCTAssertTrue(server.journal.contains { $0.method == "GET" && $0.path == "/readings" })
            }

            server.setWebPagesUnavailable(true)
            reload.tap()
            let retry = app.buttons["minerWeb.retry"]
            XCTAssertTrue(retry.waitForExistence(timeout: 10))
            XCTAssertFalse(homepage.isHittable)
            saveScreenshot("117-iphone-miner-web-unavailable-\(appearance)", app: app)

            server.setWebPagesUnavailable(false)
            retry.tap()
            XCTAssertTrue(homepage.waitForExistence(timeout: 10))
            XCTAssertFalse(retry.exists)
            let back = try XCTUnwrap(navigation.buttons.allElementsBoundByIndex.first)
            back.tap()
            XCTAssertTrue(status.waitForExistence(timeout: 5))
            XCTAssertEqual(status.value as? String, "Expanded")
            app.terminate()
        }
        XCTAssertTrue(outside.journal.isEmpty)
        XCTAssertTrue(server.writes.isEmpty)
    }

    func minerWebFixture(externalAddress: String) -> String {
        """
        <!doctype html>
        <html lang="en">
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta name="color-scheme" content="light dark">
        <style>
          :root { color-scheme: light dark; --canvas: #f1f5f2; --surface: #ffffff; --ink: #182924;
                  --muted: #495e54; --line: #d6e0d9; --accent: #217052; --accent-fill: #d9f1e4; }
          @media (prefers-color-scheme: dark) {
            :root { --canvas: #0b1815; --surface: #142522; --ink: #ecf8ef;
                    --muted: #b0c9bc; --line: #304943; --accent: #8ee1b5; --accent-fill: #1d3b30; }
          }
          * { box-sizing: border-box; }
          body { margin: 0; background: var(--canvas); color: var(--ink);
                 font: 16px -apple-system, BlinkMacSystemFont, sans-serif; }
          main { max-width: 600px; margin: auto; padding: 22px 18px; }
          header { border-bottom: 1px solid var(--line); padding-bottom: 18px; margin-bottom: 20px; }
          h1 { margin: 0 0 6px; font-size: 29px; letter-spacing: -.02em; }
          p { margin: 0; color: var(--muted); }
          .status { display: inline-block; margin-top: 15px; border-radius: 999px; padding: 6px 10px;
                    color: var(--accent); background: var(--accent-fill); font-size: 13px; font-weight: 650; }
          h2 { margin: 0 0 12px; font-size: 18px; }
          .readings { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 9px; }
          .reading { padding: 13px; border: 1px solid var(--line); border-radius: 12px; background: var(--surface); }
          .reading p { font-size: 13px; margin-bottom: 6px; }
          .reading strong { font-size: 21px; font-variant-numeric: tabular-nums; }
          .links { display: flex; gap: 16px; flex-wrap: wrap; margin-top: 13px; }
          a { color: var(--accent); font-size: 14px; padding: 12px 0; font-weight: 650; }
        </style>
        <main>
          <header>
            <h1>Workshop Gamma</h1>
            <p>Sample firmware interface</p>
            <div class="status">Mining</div>
          </header>
          <section aria-label="Current readings">
            <h2>Current readings</h2>
            <div class="readings">
              <div class="reading"><p>Hashrate</p><strong>1.23 TH/s</strong></div>
              <div class="reading"><p>Chip temperature</p><strong>51 °C</strong></div>
              <div class="reading"><p>Power</p><strong>19.5 W</strong></div>
              <div class="reading"><p>Fan speed</p><strong>4,200 RPM</strong></div>
            </div>
            <div class="links">
              <a href="/readings">View readings</a>
              <a href="http://\(externalAddress)/">Firmware reference</a>
            </div>
          </section>
        </main>
        </html>
        """
    }

    func testCurrentFleetMenuInBothViewsAndAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["light", "dark"] {
            for mode in ["full", "essentials"] {
                app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion"]
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                if mode == "essentials" { app.launchArguments.append("--ui-test-dashboard-essentials") }
                app.launch()

                let openMenu = app.buttons["dashboard.headerLogoButton"]
                XCTAssertTrue(openMenu.waitForExistence(timeout: 8))
                openMenu.tap()
                let done = app.buttons["fleetMenu.done"]
                XCTAssertTrue(done.waitForExistence(timeout: 5))
                let footer = app.staticTexts["Demo Fleet"]
                XCTAssertTrue(footer.isHittable)
                let overview = app.buttons["sidebar.destination.overview"]
                XCTAssertTrue(overview.isHittable)
                let search = app.textFields["fleetMenu.search"]
                XCTAssertTrue(search.isHittable)
                let add = app.buttons["sidebar.addMiner"]
                XCTAssertTrue(add.isHittable)
                saveScreenshot("116-iphone-fleet-menu-\(mode)-\(appearance)", app: app)

                if mode == "full" && appearance == "light" {
                    search.tap()
                    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
                    search.typeText("Office")
                    XCTAssertTrue(app.buttons.matching(NSPredicate(
                        format: "identifier BEGINSWITH 'sidebar.destination.miner-' AND label CONTAINS 'Office Gamma'"
                    )).firstMatch.exists)
                    XCTAssertFalse(app.buttons.matching(NSPredicate(
                        format: "identifier BEGINSWITH 'sidebar.destination.miner-' AND label CONTAINS 'Little Supra'"
                    )).firstMatch.exists)
                    done.tap()
                    XCTAssertTrue(done.waitForNonExistence(timeout: 5))
                    openMenu.tap()
                    XCTAssertTrue(done.waitForExistence(timeout: 5))
                }

                let reports = app.buttons["sidebar.destination.reports"]
                if mode == "essentials" {
                    XCTAssertFalse(reports.exists)
                    let more = app.buttons["sidebar.moreTools"]
                    reveal(more, in: app)
                    more.tap()
                }
                let footerFrame = footer.frame
                reveal(reports, in: app)
                XCTAssertTrue(reports.isHittable)
                let support = app.buttons["sidebar.destination.support"]
                reveal(support, in: app)
                XCTAssertTrue(support.isHittable)
                XCTAssertEqual(footer.frame.minY, footerFrame.minY, accuracy: 1)
                saveScreenshot("116-iphone-fleet-menu-\(mode)-tools-\(appearance)", app: app)

                done.tap()
                XCTAssertTrue(done.waitForNonExistence(timeout: 5))
                if mode == "full" && appearance == "light" {
                    openMenu.tap()
                    XCTAssertTrue(add.waitForExistence(timeout: 5))
                    add.tap()
                    XCTAssertTrue(app.navigationBars["Add a miner"].waitForExistence(timeout: 5))
                    XCTAssertFalse(done.exists)
                }
                app.terminate()
            }
        }
    }

    func testCurrentCelebrationDetailsInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }
        let scenarios = [("block", "BLOCK FOUND"), ("all-time", "NEW HIGH SCORE"), ("session", "SESSION BEST")]

        for appearance in ["dark", "light"] {
            for (kind, title) in scenarios {
                app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo",
                                       "--ui-test-celebration=\(kind)", "--ui-test-reduce-motion"]
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                app.launch()
                let eyebrow = app.staticTexts["celebration.eyebrow"]
                XCTAssertTrue(eyebrow.waitForExistence(timeout: 8))
                XCTAssertEqual(eyebrow.label, title)
                XCTAssertTrue(app.descendants(matching: .any)["celebration.mascot"].firstMatch.exists)
                let value = app.descendants(matching: .any)["celebration.value"].firstMatch
                XCTAssertTrue(value.label.contains(kind == "block" ? "912,345" : "difficulty"), value.debugDescription)
                XCTAssertTrue(app.buttons["celebration.viewMiner"].isHittable)
                let dismiss = app.buttons["celebration.dismiss"]
                XCTAssertTrue(dismiss.isHittable)
                XCTAssertEqual(app.buttons["celebration.disableSessionAlerts"].exists, kind == "session")
                saveScreenshot("82-iphone-\(appearance)-\(kind)", app: app)
                dismiss.tap()
                XCTAssertTrue(eyebrow.waitForNonExistence(timeout: 5))
                app.terminate()
            }
        }
    }

    func testCurrentCelebrationQueueInBothAppearances() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        defer { app.terminate() }

        for appearance in ["dark", "light"] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-offline-demo", "--ui-test-reduce-motion",
                                   "--ui-test-celebration=queue"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            let celebration = app.descendants(matching: .any)["celebration.screen"].firstMatch
            XCTAssertTrue(celebration.waitForExistence(timeout: 10))
            showCelebrationQueue(in: app)

            let count = app.staticTexts["celebration.queueSheet.count"]
            XCTAssertTrue(count.waitForExistence(timeout: 5))
            XCTAssertEqual(count.label, "3 celebrations in the queue")
            let rows = app.descendants(matching: .any)
            for (kind, name, value) in [("blockFound", "Workshop Gamma", "912345"),
                                        ("bestShareAllTime", "Office Gamma", "18.40G"),
                                        ("bestShareSession", "Little Supra", "9.20M")] {
                let row = rows.matching(NSPredicate(format: "identifier BEGINSWITH %@", "celebration.queueSheet.record.\(kind).")).firstMatch
                XCTAssertTrue(row.exists)
                XCTAssertTrue(row.label.contains(name) && row.label.contains(value), row.debugDescription)
            }
            saveScreenshot("81-iphone-\(appearance)", app: app)

            app.buttons["celebration.queueSheet.done"].tap()
            XCTAssertTrue(count.waitForNonExistence(timeout: 5))
            XCTAssertTrue(celebration.exists)
            showCelebrationQueue(in: app)
            XCTAssertEqual(count.label, "3 celebrations in the queue")
            app.buttons["celebration.queueSheet.clearAll"].tap()
            XCTAssertTrue(celebration.waitForNonExistence(timeout: 5))
            XCTAssertFalse(app.buttons["celebration.queue.resume"].exists)
            app.terminate()
        }
    }

    func showCelebrationQueue(in app: XCUIApplication) {
        let menu = app.buttons["celebration.moreMenu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        let viewAll = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@",
            "celebration.viewAll", "View all (3)")).firstMatch
        XCTAssertTrue(viewAll.waitForExistence(timeout: 5))
        viewAll.tap()
    }

    var toolsFixtureInfo: String {
        """
        {"hostname":"workshop-gamma","version":"v2.13.0","boardVersion":"601",
         "macAddr":"02:00:00:00:00:01","ASICModel":"BM1370","hashRate":1234,"power":19.5,"temp":51,
         "fanspeed":65,"fanrpm":4200,"frequency":550,"coreVoltage":1120,
         "uptimeSeconds":1200,"stratumURL":"stratum.ckpool.org","useCustomWWW":0}
        """
    }

    func testCurrentHarloCommandReviewInBothAppearances() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        let telemetry = """
        {"firmware":"Harlo-OS","firmware_version":"0.2.101","miner_name":"Workshop Harlo",
         "wifi_mac":"02:00:00:00:00:19","profile":{"name":"Bitaxe Gamma","asic_model":"BM1370","asic_count":1},
         "hashrate_ghs":1193,"asic_temp_c":53.2,"device_power_w":19.4,"asic_paused":false}
        """
        server.setInfoResponse(status: 200, json: telemetry)
        server.setWebPage(telemetry, path: "/api/telemetry")
        server.setWebPage(telemetry, path: "/api/info")
        server.setWebPage(#"{"installed_version":"0.2.101","version":"0.2.110","available":true,"phase":"ready"}"#,
                          path: "/api/updates")
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentMinerSettings(app)
            let tools = app.buttons["settings.preview.harloTools"]
            reveal(tools, in: app)
            XCTAssertTrue(tools.isHittable)
            tools.tap()

            let install = app.buttons["harlo.updateInstall"]
            XCTAssertTrue(install.waitForExistence(timeout: 8))
            reveal(install, in: app)
            install.tap()
            let title = app.staticTexts["harlo.review.title"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            XCTAssertEqual(title.label, "Install firmware update?")
            let address = app.staticTexts["harlo.review.address"]
            let installed = app.staticTexts["harlo.review.installed"]
            let update = app.staticTexts["harlo.review.update"]
            let detail = app.staticTexts["harlo.review.detail"]
            XCTAssertTrue(address.label.contains("127.0.0.1:\(port)"))
            XCTAssertEqual(installed.label, "0.2.101")
            XCTAssertEqual(update.label, "0.2.110")
            XCTAssertTrue(detail.label.contains("Mining stops"))
            XCTAssertTrue(detail.label.contains("reboots"))
            let apply = app.buttons["harlo.review.apply"]
            let cancel = app.buttons["harlo.review.cancel"]
            XCTAssertEqual(apply.label, "Install update")
            XCTAssertTrue(apply.isHittable && cancel.isHittable)
            XCTAssertLessThanOrEqual(max(apply.frame.maxY, cancel.frame.maxY), app.frame.maxY)
            XCTAssertGreaterThan(title.frame.minY, app.frame.minY + app.frame.height * 0.30)
            for element in [title, address, installed, update, detail] {
                XCTAssertGreaterThan(element.frame.height, 0)
                XCTAssertLessThanOrEqual(element.frame.maxY, apply.frame.minY)
            }
            XCTAssertTrue(server.writes.isEmpty)
            saveScreenshot("132-iphone-harlo-command-review-\(appearance)", app: app)
            cancel.tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5))
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentFirmwareSettingsInBothViewsAndAppearances() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        var info = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(toolsFixtureInfo.utf8)) as? [String: Any])
        info["overclockEnabled"] = 0
        info["useNTP"] = 1
        let fixture = try JSONSerialization.data(withJSONObject: info)
        server.setInfoResponse(status: 200, json: (String(bytes: fixture, encoding: .utf8) ?? ""))
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }

        for appearance in ["light", "dark"] {
            for mode in ["full", "essentials"] {
                app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                       "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
                if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
                if mode == "essentials" { app.launchArguments.append("--ui-test-dashboard-essentials") }
                app.launch()
                openCurrentMinerSettings(app)

                let link = app.buttons["settings.preview.firmwareExtras"]
                reveal(link, in: app)
                XCTAssertTrue(link.isHittable)
                link.tap()
                XCTAssertTrue(app.staticTexts["extras.title"].waitForExistence(timeout: 5))
                XCTAssertEqual(app.staticTexts["extras.version"].label, "v2.13.0")
                let overclock = app.switches["extras.overclockEnabled"]
                let clock = app.switches["extras.useNTP"]
                XCTAssertEqual(overclock.value as? String, "0")
                XCTAssertEqual(clock.value as? String, "1")
                XCTAssertTrue(overclock.isHittable && clock.isHittable)
                saveScreenshot("111-iphone-firmware-settings-\(mode)-\(appearance)", app: app)

                let reviewedSwitch = mode == "essentials" ? overclock : clock
                let prompt = mode == "essentials" ? "Enable overclocking?" : "Turn off network time (ntp)?"
                reviewedSwitch.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
                let confirmation = app.staticTexts["extras.review.title"]
                XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
                XCTAssertEqual(confirmation.label, prompt)
                let apply = app.buttons["extras.review.apply"]
                let cancel = app.buttons["extras.review.cancel"]
                let reported = app.staticTexts["extras.review.reported"]
                let proposed = app.staticTexts["extras.review.proposed"]
                let address = app.staticTexts["extras.review.address"]
                let detail = app.staticTexts["extras.review.detail"]
                XCTAssertTrue(address.label.contains("127.0.0.1:\(port)"))
                XCTAssertEqual(reported.label, mode == "essentials" ? "Off" : "On")
                XCTAssertEqual(proposed.label, mode == "essentials" ? "On" : "Off")
                XCTAssertTrue(detail.label.contains(mode == "essentials" ? "can damage the board" : "stop syncing"))
                XCTAssertTrue(apply.isHittable && cancel.isHittable)
                XCTAssertLessThanOrEqual(max(apply.frame.maxY, cancel.frame.maxY), app.frame.maxY)
                XCTAssertGreaterThan(confirmation.frame.minY, app.frame.minY + app.frame.height * 0.30)
                for element in [confirmation, address, reported, proposed, detail] {
                    XCTAssertGreaterThan(element.frame.height, 0)
                    XCTAssertLessThanOrEqual(element.frame.maxY, apply.frame.minY)
                }
                XCTAssertTrue(server.writes.isEmpty)
                if mode == "essentials" {
                    saveScreenshot("131-iphone-firmware-change-review-\(appearance)", app: app)
                }
                cancel.tap()
                XCTAssertTrue(confirmation.waitForNonExistence(timeout: 5))
                XCTAssertEqual(overclock.value as? String, "0")
                XCTAssertEqual(clock.value as? String, "1")
                XCTAssertTrue(server.writes.isEmpty)
                app.terminate()
            }
        }
    }

    func testCurrentToolsAndFirmwareInBothAppearances() throws {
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
            XCTAssertTrue(app.staticTexts["Installed firmware · v2.13.0"].exists)
            XCTAssertTrue(app.buttons["settings.customJSON"].isHittable)
            XCTAssertTrue(app.buttons["settings.tools.ota"].exists)
            XCTAssertTrue(app.buttons["settings.tools.web"].exists)
            saveScreenshot("32-iphone-\(appearance)", app: app)

            if appearance == "dark" {
                verifyToolsDestination(app, id: "settings.customJSON", title: "Custom JSON") {
                    XCTAssertTrue(app.textViews["custom_json.editor"].exists)
                }
                for (id, title, action) in [("wifi", "Scan Wi-Fi networks", "Scan networks"),
                                            ("asic", "ASIC configuration", "Read configuration")] {
                    verifyToolsDestination(app, id: "settings.tools.\(id)", title: title) {
                        XCTAssertEqual(app.buttons["endpoint.send"].label, action)
                    }
                }
            } else {
                for (id, title) in [("ota", "Upload firmware"), ("web", "Upload web interface")] {
                    verifyToolsDestination(app, id: "settings.tools.\(id)", title: title) {
                        XCTAssertTrue(app.buttons["Choose .bin file"].exists)
                        let review = app.buttons["endpoint.send"]
                        XCTAssertFalse(review.isEnabled)
                        XCTAssertEqual(review.label, "Review request…")
                    }
                }
            }
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }

    func testCurrentFirmwareOTAInBothAppearances() throws {
        try captureBinaryUpdateInBothAppearances(route: "ota", screen: "ota", screenshot: "52")
    }

    func testCurrentCustomWebUIInBothAppearances() throws {
        try captureBinaryUpdateInBothAppearances(route: "web", screen: "webUpdate", screenshot: "53") { app in
            XCTAssertTrue(app.staticTexts["Built-in"].exists)
            XCTAssertTrue(app.staticTexts["endpoint.webUpdate.activation"].label.contains("useCustomWWW"))
        }
    }

    func testCurrentWiFiScanInBothAppearances() throws {
        continueAfterFailure = false
        let server = try LoopbackMinerServer()
        let port = try XCTUnwrap(try server.start().split(separator: ":").last)
        server.setInfoResponse(status: 200, json: toolsFixtureInfo)
        let app = XCUIApplication()
        defer { app.terminate(); server.stop() }
        let nearbyNetworks = """
            {"networks":[{"ssid":"Guest Wi-Fi","rssi":-77},{"ssid":"Workshop","rssi":-62},
            {"ssid":"","rssi":-83},{"ssid":"Studio Network","rssi":-43}]}
            """

        for appearance in ["dark", "light"] {
            server.setWiFiScanResponse(status: 200, json: nearbyNetworks)
            let scanPath = "/api/system/wifi/scan"
            let previousScans = server.journal.filter { $0.path == scanPath }.count
            app.launchArguments = ["--ui-testing", "--ui-test-loopback-review-port=\(port)",
                                   "--ui-test-loopback-manual-refresh", "--ui-test-reduce-motion"]
            if appearance == "light" { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openCurrentTools(app)
            let destination = app.buttons["settings.tools.wifi"]
            reveal(destination, in: app)
            destination.tap()

            XCTAssertTrue(app.staticTexts["endpoint.wifi.title"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Ready to scan"].exists)
            XCTAssertEqual(server.journal.filter { $0.path == scanPath }.count, previousScans)
            let action = app.buttons["endpoint.send"]
            action.tap()
            let studio = app.descendants(matching: .any)["endpoint.wifi.network.3"].firstMatch
            let workshop = app.descendants(matching: .any)["endpoint.wifi.network.1"].firstMatch
            let hidden = app.descendants(matching: .any)["endpoint.wifi.network.2"].firstMatch
            XCTAssertTrue(studio.waitForExistence(timeout: 5))
            XCTAssertTrue(studio.label.contains("Studio Network"))
            XCTAssertTrue(studio.label.contains("43 dBm"))
            XCTAssertTrue(workshop.exists)
            XCTAssertLessThan(studio.frame.minY, workshop.frame.minY)
            XCTAssertTrue(hidden.label.contains("Hidden network"))
            XCTAssertEqual(action.label, "Scan again")
            saveScreenshot("54-iphone-\(appearance)", app: app)

            verifyEmptyWiFiScan(app, server: server, nearbyNetworks: nearbyNetworks, appearance: appearance)
            verifyUnrecognizedWiFiScan(app, server: server, nearbyNetworks: nearbyNetworks, appearance: appearance)
            verifyWiFiScanFailure(app, server: server, nearbyNetworks: nearbyNetworks, appearance: appearance)
            let scans = server.journal.filter { $0.path == scanPath }
            XCTAssertEqual(scans.count, previousScans + 7)
            XCTAssertTrue(scans.allSatisfy { $0.method == "GET" && $0.body.isEmpty })
            XCTAssertTrue(server.writes.isEmpty)
            app.terminate()
        }
    }
}
