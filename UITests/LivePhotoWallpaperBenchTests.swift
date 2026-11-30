import XCTest

/// Drives the simulator's own Photos → Share → Use as Wallpaper flow on the newest photo and records what the
/// Lock Screen wallpaper editor shows, to learn whether the simulator can tell an eligible Live Photo from an
/// ineligible one. Runs only when LIVEPHOTO_BENCH names an output folder (pass TEST_RUNNER_LIVEPHOTO_BENCH).
/// Findings: docs/qa/live-photo-wallpaper-motion.md.
final class LivePhotoWallpaperBenchTests: XCTestCase {
    func testWallpaperEditorMotionState() throws {
        guard let path = ProcessInfo.processInfo.environment["LIVEPHOTO_BENCH"] else { throw XCTSkip("LIVEPHOTO_BENCH not set") }
        let output = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let photos = XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow")
        photos.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        photos.launch()
        var step = 0
        func record(_ name: String, _ app: XCUIApplication) {
            step += 1
            let prefix = String(format: "%02d-%@", step, name)
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: output.appendingPathComponent("\(prefix).png"))
            try? app.debugDescription.write(to: output.appendingPathComponent("\(prefix).txt"), atomically: true, encoding: .utf8)
        }
        sleep(4)
        for label in ["Continue", "Not Now", "Don’t Allow"] where photos.buttons[label].exists { photos.buttons[label].tap(); sleep(2) }
        record("library", photos)
        // Newest Live Photo in the library grid.
        let cells = photos.images.matching(NSPredicate(format: "label BEGINSWITH 'Live Photo,'"))
        let target = cells.element(boundBy: max(0, cells.count - 1))
        guard target.waitForExistence(timeout: 10) else { record("no-photo", photos); return XCTFail("no Live Photo in library") }
        target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(2)
        record("photo", photos)
        let share = photos.buttons["Share"]
        guard share.waitForExistence(timeout: 5) else { record("no-share", photos); return XCTFail("no Share button") }
        share.tap()
        sleep(3)
        record("share-sheet", photos)
        let wallpaper = photos.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] 'Use as Wallpaper'")).firstMatch
        if !wallpaper.waitForExistence(timeout: 5) {
            photos.swipeUp()
            sleep(1)
        }
        guard wallpaper.exists else { record("no-use-as-wallpaper", photos); return XCTFail("Use as Wallpaper is not offered") }
        wallpaper.tap()
        let poster = XCUIApplication(bundleIdentifier: "com.apple.PosterBoard")
        // The editor analyses the Live Photo first ("Preparing"); wait for it to settle.
        for second in stride(from: 0, to: 60, by: 6) {
            record("editor-\(second)s", poster)
            if !poster.debugDescription.contains("Preparing") && second > 0 { break }
            sleep(6)
        }
        record("editor-photos", photos)
        let tree = poster.debugDescription
        let verdict = tree.contains("Motion Not Available") || tree.contains("not supported") ? "refused" :
            (tree.range(of: "Live Photo", options: .caseInsensitive) != nil ? "offered" : "unknown")
        try verdict.write(to: output.appendingPathComponent("verdict.txt"), atomically: true, encoding: .utf8)
        let more = poster.buttons["More"]
        if more.exists {
            more.tap()
            sleep(2)
            record("editor-more", poster)
        }
        let live = poster.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Live'")).firstMatch
        if live.exists {
            live.tap()
            sleep(3)
            record("editor-live-tapped", poster)
        }
    }
}
