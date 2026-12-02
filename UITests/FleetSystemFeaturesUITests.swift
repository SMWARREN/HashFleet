import XCTest

@MainActor
final class FleetSystemFeaturesUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testSiriGuideShowsPhrasesAndKeepsSavedReadingAccessOff() {
        let app = XCUIApplication()
        defer { app.terminate() }
        for light in [true, false] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-dashboard-essentials",
                                   "--ui-test-reduce-motion", "--ui-test-offline-demo"]
            if light { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            openFleetSettings(in: app)
            let features = app.buttons["monitoring.systemFeatures"]
            revealFleetControl(features, in: app)
            features.tap()
            XCTAssertTrue(app.navigationBars["Shortcuts & Controls"].waitForExistence(timeout: 5))

            let guide = app.descendants(matching: .any)["systemFeatures.siriShortcuts"].firstMatch
            revealFleetControl(guide, in: app)
            guide.tap()
            XCTAssertTrue(app.navigationBars["Siri & Shortcuts"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["siriShortcuts.openGallery"].isHittable)
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@",
                "Open my fleet in Hash Fleet")).firstMatch.exists)
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@",
                "Read my last saved fleet summary in Hash Fleet")).firstMatch.exists)
            XCTAssertEqual(app.staticTexts["siriShortcuts.readingAccess"].label, "Saved-reading access. Off")

            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = light ? "103-iphone-siri-shortcuts-light" : "103-iphone-siri-shortcuts-dark"
            shot.lifetime = .keepAlways
            add(shot)

            let minerActions = app.descendants(matching: .any)["siriShortcuts.minerActions"].firstMatch
            revealFleetControl(minerActions, in: app)
            minerActions.tap()
            XCTAssertTrue(app.staticTexts["Set Miner Fan Speed"].waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    func testActionButtonSetupReturnsToFleetInBothAppearances() throws {
        let app = XCUIApplication()
        defer { app.terminate() }
        for light in [true, false] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-dashboard-essentials",
                                   "--ui-test-reduce-motion", "--ui-test-offline-demo"]
            if light { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            XCTAssertTrue(app.buttons["dashboard.settingsMenu"].waitForExistence(timeout: 10))
            openFleetSettings(in: app)
            let features = app.buttons["monitoring.systemFeatures"]
            revealFleetControl(features, in: app)
            features.tap()
            XCTAssertTrue(app.navigationBars["Shortcuts & Controls"].waitForExistence(timeout: 5))

            let setup = app.descendants(matching: .any)["systemFeatures.actionButtonSetup"].firstMatch
            revealFleetControl(setup, in: app)
            setup.tap()
            let navigation = app.navigationBars["Action Button setup"]
            XCTAssertTrue(navigation.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["actionButtonSetup.title"].exists)
            XCTAssertTrue(app.staticTexts["Assign the Action Button"].exists)

            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = light ? "102-iphone-action-button-light" : "102-iphone-action-button-dark"
            shot.lifetime = .keepAlways
            add(shot)

            let launcher = app.buttons["actionButtonSetup.tryLauncher"]
            revealFleetControl(launcher, in: app)
            launcher.tap()
            XCTAssertTrue(navigation.waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.navigationBars["Hash Fleet"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["dashboard.settingsMenu"].isHittable)
            app.terminate()
        }
    }

    func testSystemFeaturesShowsOptInAndReturnsToFleetInBothAppearances() throws {
        let app = XCUIApplication()
        defer { app.terminate() }
        for light in [false, true] {
            app.launchArguments = ["--ui-testing", "--demo", "--ui-test-dashboard-essentials",
                                   "--ui-test-reduce-motion", "--ui-test-offline-demo"]
            if light { app.launchArguments.append("--ui-test-light-appearance") }
            app.launch()
            XCTAssertTrue(app.buttons["dashboard.settingsMenu"].waitForExistence(timeout: 10))
            openFleetSettings(in: app)
            let features = app.buttons["monitoring.systemFeatures"]
            revealFleetControl(features, in: app)
            features.tap()
            XCTAssertTrue(app.navigationBars["Shortcuts & Controls"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["Hash Fleet shortcuts"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["HashFleet shortcuts"].exists)
            XCTAssertTrue(app.staticTexts["systemFeatures.title"].exists)
            let sharing = app.descendants(matching: .any)["systemFeatures.sharing"].firstMatch
            XCTAssertTrue(sharing.waitForExistence(timeout: 5))
            let sharingDescription = "\(sharing.label) \(sharing.value as? String ?? "")"
            XCTAssertTrue(sharingDescription.contains("Off"),
                          "System entry points must not enable sharing: \(sharingDescription)")
            let landingShot = XCTAttachment(screenshot: app.screenshot())
            landingShot.name = light ? "66-iphone-light" : "66-iphone-dark"
            landingShot.lifetime = .keepAlways
            add(landingShot)

            let openFleet = app.descendants(matching: .any)["systemFeatures.openFleet"].firstMatch
            revealFleetControl(openFleet, in: app)
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = light ? "System features light" : "System features dark"
            shot.lifetime = .keepAlways
            add(shot)
            openFleet.tap()
            XCTAssertTrue(app.navigationBars["Shortcuts & Controls"].waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.navigationBars["Hash Fleet"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["dashboard.settingsMenu"].isHittable)
            app.terminate()
        }
    }
}
