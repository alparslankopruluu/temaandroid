import XCTest

/// The "Did your wallpaper move?" card on Discover after a return from Photos, seeded through launch arguments.
/// Screenshots go to the test result, and to TEST_RUNNER_MOTION_SHOTS when that names a folder.
final class WallpaperMotionUITests: XCTestCase {
    @MainActor func testNoOffersACompatibilityVersion() {
        let app = launch(recipe: "standard")
        let card = app.descendants(matching: .any)["motion.card"]
        XCTAssertTrue(app.buttons["motion.yes"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Did your wallpaper move?"].exists)
        XCTAssertTrue(card.exists)
        capture("motion-question", app)
        app.buttons["motion.no"].tap()
        XCTAssertTrue(app.buttons["motion.resave"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["Let’s get it moving"].exists)
        capture("motion-no", app)
    }

    @MainActor func testLastVersionEndsWithAnHonestNote() {
        let app = launch(recipe: "original")
        XCTAssertTrue(app.buttons["motion.no"].waitForExistence(timeout: 10))
        app.buttons["motion.no"].tap()
        XCTAssertTrue(app.staticTexts["This one stays still on your iPhone"].waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["motion.resave"].exists)
        capture("motion-closing", app)
        app.buttons["motion.close"].tap()
        XCTAssertFalse(app.buttons["motion.no"].waitForExistence(timeout: 2))
    }

    @MainActor private func launch(recipe: String) -> XCUIApplication {
        let check = #"{"source":{"clip":{"path":"/tmp/missing.mov","start":0,"fit":false}},"recipe":"\#(recipe)","kind":"video","save":1,"leftApp":true,"answered":false}"#
        let hex = Data(check.utf8).map { String(format: "%02x", $0) }.joined()
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-welcome", "YES", "-launch-paywall", "YES", "-motion-check", "<\(hex)>"]
        app.launch()
        return app
    }

    @MainActor private func capture(_ name: String, _ app: XCUIApplication) {
        let shot = app.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let folder = ProcessInfo.processInfo.environment["MOTION_SHOTS"] {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
        }
    }
}
