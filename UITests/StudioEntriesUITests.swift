import XCTest

/// The 1.0.5 entry points on Discover. The wallpaper manifest is not deployed yet (404), so the Today card
/// stays hidden and the library shows its empty state with a retry.
final class StudioEntriesUITests: XCTestCase {
    @MainActor func testDiscoverEntriesLibraryEmptyStateAndAIStudio() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-welcome", "NO", "-launch-paywall", "NO", "-demo-clock", "YES"]
        app.launch()
        let start = app.buttons["startExploring"]
        if start.waitForExistence(timeout: 5) { start.tap() }
        let close = app.buttons["action.close"]
        if close.waitForExistence(timeout: 12) {
            sleep(2)
            shoot("paywall", app)
            // The benefit rows, scrolled out from under the pinned call to action.
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)))
            sleep(1)
            shoot("paywall-benefits", app)
            for _ in 0..<3 where close.exists {
                close.tap()
                _ = close.waitForNonExistence(timeout: 3)
            }
        }
        XCTAssertTrue(app.buttons["featuredTheme"].waitForExistence(timeout: 8))
        let library = app.buttons["discover.wallpapers"]
        XCTAssertTrue(library.waitForExistence(timeout: 5))
        sleep(2)
        shoot("discover", app)
        app.swipeUp()
        shoot("discover-scrolled", app)
        app.swipeDown()

        library.tap()
        // The library ends in one of two states, never an endless spinner: the live manifest with exactly one
        // Today's wallpaper, or (no manifest, offline, 404) the empty state with a retry.
        let retry = app.buttons["Try again"]
        let today = app.buttons["wallpaper.today"]
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline, !retry.exists, !today.exists { usleep(250_000) }
        let loaded = today.exists
        XCTAssertTrue(loaded || retry.exists, "the library settles on content or the empty state")
        shoot(loaded ? "library-live" : "library-404", app)
        if !loaded {
            retry.tap()
            XCTAssertTrue(retry.waitForExistence(timeout: 30))
        }
        // Pushed with the navigation bar hidden, the library shows its own Close button that pops back. With live
        // content the header can scroll under the Today card, so return to the top before tapping it.
        let libraryClose = app.buttons.matching(identifier: "xmark").firstMatch
        for _ in 0..<3 where !libraryClose.isHittable { app.swipeDown() }
        libraryClose.tap()
        XCTAssertTrue(app.buttons["discover.wallpapers"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["discover.today"].waitForExistence(timeout: 3), loaded,
                       "Discover shows the Today card only when the manifest loaded")
        if loaded { shoot("discover-today", app) }

        let ai = app.buttons["discover.aiStudio"]
        XCTAssertTrue(ai.waitForExistence(timeout: 5))
        ai.tap()
        XCTAssertTrue(app.staticTexts["AI Studio"].waitForExistence(timeout: 5))
        sleep(2)
        shoot("ai-studio", app)
    }

    /// Package → Install in one tap → the icon theme screen. Stops before anything opens Safari: without Pro the
    /// install button shows the paywall, which is closed again; no profile is served or installed.
    @MainActor func testIconThemeInstallFlowUpToSafari() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-welcome", "NO", "-launch-paywall", "NO"]
        app.launch()
        let start = app.buttons["startExploring"]
        if start.waitForExistence(timeout: 5) { start.tap() }
        let close = app.buttons["action.close"]
        if close.waitForExistence(timeout: 12) {
            for _ in 0..<3 where close.exists {
                close.tap()
                _ = close.waitForNonExistence(timeout: 3)
            }
        }
        XCTAssertTrue(app.buttons["featuredTheme"].waitForExistence(timeout: 8))
        // The PRO button shows only without Pro; with Pro the install button would hand off to Safari.
        let isFree = app.buttons["proButton"].exists
        let package = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Underwater")).firstMatch
        for _ in 0..<12 where !package.isHittable { app.swipeUp() }
        package.tap()
        let oneTap = app.buttons["package.installOneTap"]
        XCTAssertTrue(oneTap.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Set up your icons"].exists, "the Shortcuts guide stays as the fallback")
        shoot("package-one-tap", app)
        oneTap.tap()
        XCTAssertTrue(app.staticTexts["All your icons in one go"].waitForExistence(timeout: 5))
        sleep(2)
        shoot("icontheme-top", app)
        app.swipeUp()
        shoot("icontheme-steps", app)
        app.swipeUp()
        app.swipeUp()
        shoot("icontheme-fallback", app)
        let install = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Install icons")).firstMatch
        XCTAssertTrue(install.waitForExistence(timeout: 5))
        guard isFree else { return }
        install.tap()
        // Not Pro on this simulator: the paywall opens instead of Safari.
        XCTAssertTrue(app.buttons["action.close"].waitForExistence(timeout: 12))
        sleep(1)
        shoot("icontheme-install-paywall", app)
        app.buttons["action.close"].tap()
    }

    @MainActor private func shoot(_ name: String, _ app: XCUIApplication) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let folder = ProcessInfo.processInfo.environment["STUDIO_SHOTS"] {
            let device = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "device"
            try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: folder).appending(path: "\(name)-\(device).png"))
        }
    }
}
