import XCTest
@testable import ScreenMotion

final class WallpaperMotionTests: XCTestCase {
    func testCompatibilityVersionsAreTriedInOrderThenStop() {
        XCTAssertEqual(WallpaperMotionRules.next(after: .standard), .short)
        XCTAssertEqual(WallpaperMotionRules.next(after: .short), .original)
        XCTAssertNil(WallpaperMotionRules.next(after: .original), "after the last version comes the closing note")
    }

    func testASaveThatStartedOnOriginalStillTriesStandardAndShort() {
        XCTAssertEqual(WallpaperMotionRules.next(after: .original, startedWith: .original), .standard)
        XCTAssertEqual(WallpaperMotionRules.next(after: .standard, startedWith: .original), .short)
        XCTAssertNil(WallpaperMotionRules.next(after: .short, startedWith: .original))
    }

    @MainActor func testResavesKeepTheFirstRecipeSoTheOrderHolds() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "motion-first-\(UUID().uuidString)"))
        let store = WallpaperMotionStore(defaults: defaults)
        let source = WallpaperMotionCheck.Source.scene(themeID: "midnight", configuration: SceneConfiguration())
        store.registerSave(source, recipe: .original, kind: "scene", save: 1)
        store.noteLeftApp()
        XCTAssertEqual(store.answerNo(), .standard)
        store.registerSave(source, recipe: .standard, kind: "scene", save: 1)
        XCTAssertEqual(store.check?.firstRecipe, .original)
        store.noteLeftApp()
        XCTAssertEqual(store.answerNo(), .short)
        store.dismiss()
    }

    func testKeptClipsAreStoredRelativeToApplicationSupport() {
        XCTAssertEqual(MotionClipStore.url(for: "motion-clips/a.mov"), URL.applicationSupportDirectory.appending(path: "motion-clips/a.mov"))
        XCTAssertEqual(MotionClipStore.url(for: "/tmp/old.mov").path, "/tmp/old.mov", "checks saved by older builds still resolve")
    }

    @MainActor func testAStillSaveDropsAQuestionNotYetTakenToPhotos() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "motion-still-\(UUID().uuidString)"))
        let store = WallpaperMotionStore(defaults: defaults)
        store.registerSave(.scene(themeID: "m", configuration: SceneConfiguration()), recipe: .standard, kind: "scene", save: 1)
        store.noteStillSaved()
        XCTAssertNil(store.check)
        store.registerSave(.scene(themeID: "m", configuration: SceneConfiguration()), recipe: .standard, kind: "scene", save: 2)
        store.noteLeftApp()
        store.noteStillSaved()
        XCTAssertTrue(store.shouldAsk, "a question already taken to Photos stays")
    }

    func testAsksOncePerSaveAndOnlyAfterLeavingTheApp() {
        var check = WallpaperMotionCheck(source: .scene(themeID: "midnight", configuration: SceneConfiguration()), recipe: .standard, kind: "loop", save: 1)
        XCTAssertFalse(WallpaperMotionRules.shouldAsk(nil))
        XCTAssertFalse(WallpaperMotionRules.shouldAsk(check), "not while the user is still on the saved screen")
        check.leftApp = true
        XCTAssertTrue(WallpaperMotionRules.shouldAsk(check))
        check.answered = true
        XCTAssertFalse(WallpaperMotionRules.shouldAsk(check), "once per save")
    }

    func testRatingFollowsOnlyAYesOnTheFirstAndThirdSave() {
        XCTAssertEqual((1...5).filter(WallpaperMotionRules.requestsRating(afterYesOnSave:)), [1, 3])
    }

    func testDefaultRecipePrefersTheConfirmedThenRemoteThenStandard() {
        XCTAssertEqual(WallpaperMotionRules.defaultRecipe(confirmed: nil, remote: nil), .standard)
        XCTAssertEqual(WallpaperMotionRules.defaultRecipe(confirmed: nil, remote: "short"), .short)
        XCTAssertEqual(WallpaperMotionRules.defaultRecipe(confirmed: nil, remote: "unknown"), .standard)
        XCTAssertEqual(WallpaperMotionRules.defaultRecipe(confirmed: .original, remote: "short"), .original)
    }

    @MainActor func testStoreFlowRemembersTheWorkingRecipeAndSurvivesRelaunch() throws {
        let suite = "motion-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = WallpaperMotionStore(defaults: defaults)
        store.setRemoteRecipe("short")
        XCTAssertEqual(store.defaultRecipe, .short)

        store.registerSave(.clip(path: "/tmp/clip.mov", start: 2, fit: true), recipe: .short, kind: "video", save: 2)
        XCTAssertFalse(store.shouldAsk)
        store.noteLeftApp()
        XCTAssertTrue(WallpaperMotionStore(defaults: defaults).shouldAsk, "a return after relaunch still asks")
        XCTAssertEqual(store.answerNo(), .standard, "a save that started on short still tries standard")
        XCTAssertFalse(store.shouldAsk)
        store.registerSave(.clip(path: "/tmp/clip.mov", start: 2, fit: true), recipe: .standard, kind: "video", save: 2)
        store.noteLeftApp()
        XCTAssertEqual(store.answerNo(), .original)
        store.registerSave(.clip(path: "/tmp/clip.mov", start: 2, fit: true), recipe: .original, kind: "video", save: 2)
        store.noteLeftApp()
        XCTAssertNil(store.answerNo(), "every version tried")
        store.dismiss()
        XCTAssertNil(store.check)

        store.registerSave(.scene(themeID: "midnight", configuration: SceneConfiguration()), recipe: .standard, kind: "loop", save: 3)
        store.noteLeftApp()
        XCTAssertTrue(store.answerYes(), "a Yes on the 3rd save asks for a rating")
        XCTAssertEqual(WallpaperMotionStore(defaults: defaults).defaultRecipe, .standard, "the confirmed recipe beats the remote one")
        XCTAssertNil(WallpaperMotionStore(defaults: defaults).check)
    }
}
