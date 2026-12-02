import XCTest
import UIKit

/// Exercises WidgetKit and SpringBoard on the owned, disposable simulator. The containing
/// app stays alive with private UI-test preferences, so its widget link cannot launch a
/// normal monitoring session or register production background work.
@MainActor
final class FleetWidgetWorkflowUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testInstalledHomeWidgetUsesHashFleetBrandingAndReturnsToTheIsolatedFleet() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["dashboard.settingsMenu"].waitForExistence(timeout: 10))
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let installed = try availableWidget(in: springboard)
        XCTAssertTrue(installed.label.contains("Open the app to connect a miner."))
        attach(springboard, named: "Installed Hash Fleet Home Screen widget")
        guard app.state == .runningBackground || app.state == .runningBackgroundSuspended else {
            XCTFail("Do not tap a widget that could cold-launch the app without UI-test isolation")
            return
        }
        installed.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        XCTAssertTrue(app.navigationBars["Hash Fleet"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["dashboard.settingsMenu"].waitForExistence(timeout: 5))
        attach(app, named: "Widget link returned to the isolated fleet")
    }

    func testAvailableWidgetArtworkKeepsItsTransparentCorners() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["dashboard.settingsMenu"].waitForExistence(timeout: 10))
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let installed = try availableWidget(in: springboard)
        attach(springboard, named: "Installed widget artwork alpha")
        try assertTransparentArtwork(on: installed, in: springboard)
    }

    private func availableWidget(in springboard: XCUIApplication) throws -> XCUIElement {
        let installed = widget(in: springboard)
        if installed.waitForExistence(timeout: 3), installed.isHittable { return installed }
        return try installWidget(in: springboard)
    }

    private func installWidget(in springboard: XCUIApplication) throws -> XCUIElement {
        let priorDone = springboard.buttons["Done"].firstMatch
        if priorDone.exists && priorDone.isHittable { priorDone.tap() }
        let icon = springboard.icons.matching(NSPredicate(format: "label == %@ AND value != %@", "Hash Fleet", "Widget"))
            .firstMatch
        XCTAssertTrue(icon.waitForExistence(timeout: 10))
        XCTAssertTrue(icon.isHittable)
        icon.press(forDuration: 1.2)
        try control(named: "Edit Home Screen", in: springboard).tap()
        try control(named: "Edit", in: springboard).tap()
        try control(named: "Add Widget", in: springboard).tap()
        let search = springboard.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("Hash Fleet")
        try control(named: "Hash Fleet", in: springboard).tap()
        XCTAssertTrue(springboard.staticTexts["Fleet at a glance"].waitForExistence(timeout: 10))
        XCTAssertFalse(springboard.staticTexts["HashFleet"].exists)
        attach(springboard, named: "Installed Hash Fleet widget gallery")
        // The gallery's plus-image label contributes a leading space in AX.
        // Its Edit menu uses the unprefixed label above.
        try control(named: " Add Widget", in: springboard).tap()
        try control(named: "Done", in: springboard).tap()
        let installed = widget(in: springboard)
        guard installed.waitForExistence(timeout: 15), installed.isHittable else {
            attach(springboard, named: "Installed widget was not readable")
            XCTFail("The installed production widget must expose its honest empty-state summary")
            throw WidgetWorkflowError.missingControl("Installed fleet widget")
        }
        return installed
    }

    private func widget(in springboard: XCUIApplication) -> XCUIElement {
        // Production privacy semantics combine the whole widget into this AX summary.
        // The empty state is expected because this unsigned isolated app never shares data.
        springboard.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@", "Hash Fleet. No cached fleet.")
        ).firstMatch
    }

    private func assertTransparentArtwork(on widget: XCUIElement, in springboard: XCUIApplication) throws {
        // The image is decorative and the summary does not cover the entire widget.
        // Find the square rendering surface in one snapshot: live descendant indexes
        // can move when WidgetKit refreshes remote accessibility during a second query.
        let summary = widget.frame
        let snapshot = try springboard.snapshot()
        let centerPoint = CGPoint(x: summary.midX, y: summary.midY)
        let tile = try XCTUnwrap(findSnapshot(in: snapshot) {
            $0.elementType == .icon && $0.label == "Hash Fleet" && $0.value as? String == "Widget"
                && $0.frame.contains(centerPoint)
        })
        let canvas = try XCTUnwrap(findSnapshot(in: tile) {
            let frame = $0.frame
            return abs(frame.width - frame.height) < 1 && frame.width > 0.9 * tile.frame.width
                && abs(frame.minX - summary.minX) < 1 && abs(frame.minY - summary.minY) < 1
        }?.frame)
        let screen = try XCTUnwrap(springboard.screenshot().image.cgImage)
        let scale = CGFloat(screen.width) / springboard.frame.width
        // The small empty widget reserves 45pt for the mark at the trailing inset of 15pt.
        // Sample the center and its local background, not pixels from a different part of the gradient.
        let region = CGRect(x: canvas.maxX - 66, y: canvas.midY - 21, width: 56, height: 51)
            .applying(CGAffineTransform(scaleX: scale, y: scale)).integral
        let image = try XCTUnwrap(screen.cropping(to: region))
        let attachment = XCTAttachment(image: UIImage(cgImage: image))
        attachment.name = "Installed artwork and adjacent widget canvas"
        attachment.lifetime = .keepAlways
        add(attachment)
        let pixels = try rgba(image)
        func rgb(_ x: Int, _ y: Int) -> [Int] {
            let index = (y * image.width + x) * 4
            return pixels[index..<(index + 3)].map(Int.init)
        }
        let center = (image.height / 4..<image.height * 3 / 4).flatMap { y in
            (image.width / 4..<image.width * 3 / 4).map { rgb($0, y) }
        }
        XCTAssertTrue(center.contains { $0[0] > 150 && $0[0] - $0[1] > 35 && $0[1] - $0[2] > 20 },
                      "The installed fan must contain its painted gold details")
        XCTAssertTrue(center.contains { $0.max() ?? 255 < 72 }, "The installed fan must retain its dark blades")
        // Just inside the 45pt asset frame (and outside the painted mark), the local
        // background must be continuous. The embedded asset also has exact alpha tests.
        for y in [Int(scale * 4), image.height - Int(scale * 5)] {
            for (inside, outside) in [(9, 3), (48, 53)] {
                let corner = rgb(Int(CGFloat(inside) * scale), y)
                let background = rgb(Int(CGFloat(outside) * scale), y)
                XCTAssertTrue(zip(corner, background).allSatisfy { abs($0.0 - $0.1) <= 20 },
                              "The installed mark must blend into its local canvas: \(corner) vs \(background)")
            }
        }
    }

    private func findSnapshot(in node: any XCUIElementSnapshot,
                              where matches: (any XCUIElementSnapshot) -> Bool) -> (any XCUIElementSnapshot)? {
        if matches(node) { return node }
        for child in node.children {
            if let result = findSnapshot(in: child, where: matches) { return result }
        }
        return nil
    }

    private func rgba(_ image: CGImage) throws -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        try pixels.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return pixels
    }

    private func control(named label: String, in app: XCUIApplication) throws -> XCUIElement {
        let matches = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label))
        guard matches.firstMatch.waitForExistence(timeout: 10),
              let control = matches.allElementsBoundByIndex.first(where: { $0.isHittable }) else {
            attach(app, named: "Missing system control \(label)")
            XCTFail("Expected a hittable system control named \(label)")
            throw WidgetWorkflowError.missingControl(label)
        }
        return control
    }

    private func attach(_ app: XCUIApplication, named name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "\(name) accessibility"
        tree.lifetime = .keepAlways
        add(tree)
    }

    private enum WidgetWorkflowError: Error {
        case missingControl(String)
    }
}
