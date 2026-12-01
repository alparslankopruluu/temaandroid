import Foundation
import Observation
import UIKit

/// The "Did your wallpaper move?" rules. Pure so they can be tested without UI or storage.
enum WallpaperMotionRules {
    /// The compatibility version to try after `recipe` failed; nil once every version has been tried.
    static func next(after recipe: LivePhotoCompatibility) -> LivePhotoCompatibility? {
        let all = LivePhotoCompatibility.allCases
        guard let index = all.firstIndex(of: recipe), index + 1 < all.count else { return nil }
        return all[index + 1]
    }

    /// Ask once per save, and only after the user left the app (to Photos) and came back.
    /// Stills never register a check, so they can never be asked about.
    static func shouldAsk(_ check: WallpaperMotionCheck?) -> Bool {
        guard let check else { return false }
        return check.leftApp && !check.answered
    }

    /// A rating is requested only after a Yes, on the 1st and 3rd save (Apple allows three prompts a year).
    static func requestsRating(afterYesOnSave save: Int) -> Bool { ReviewPolicy.earnsReview(save: save) }

    /// The recipe to save with: what this device confirmed, else the remote manifest's choice, else `.standard`.
    static func defaultRecipe(confirmed: LivePhotoCompatibility?, remote: String?) -> LivePhotoCompatibility {
        confirmed ?? remote.flatMap(LivePhotoCompatibility.init(rawValue:)) ?? .standard
    }
}

/// One saved Live Photo waiting for the user's answer.
struct WallpaperMotionCheck: Codable, Equatable, Sendable {
    enum Source: Codable, Equatable, Sendable {
        case scene(themeID: String, configuration: SceneConfiguration)
        case clip(path: String, start: Double, fit: Bool)
    }
    var source: Source
    var recipe: LivePhotoCompatibility
    /// "scene", "loop", "pixel" or "video", for analytics.
    var kind: String
    /// Which successful save this was (1-based); a re-save keeps the number of the save it repairs.
    var save: Int
    var leftApp = false
    var answered = false
}

extension LivePhotoCompatibility: Codable {}

/// Remembers the pending question and this device's working recipe. One instance for the app, like `PushService`.
@MainActor @Observable final class WallpaperMotionStore {
    static let shared = WallpaperMotionStore()

    private(set) var check: WallpaperMotionCheck?
    private(set) var confirmedRecipe: LivePhotoCompatibility?
    private(set) var remoteRecipe: String?
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: "motion-check"), let decoded = try? JSONDecoder().decode(WallpaperMotionCheck.self, from: data) { check = decoded }
        confirmedRecipe = defaults.string(forKey: "motion-recipe").flatMap(LivePhotoCompatibility.init(rawValue:))
        remoteRecipe = defaults.string(forKey: "motion-remote-recipe")
    }

    var defaultRecipe: LivePhotoCompatibility { WallpaperMotionRules.defaultRecipe(confirmed: confirmedRecipe, remote: remoteRecipe) }
    var shouldAsk: Bool { WallpaperMotionRules.shouldAsk(check) }

    /// The wallpaper manifest's `livePhotoRecipe`, set by the content module; nil or unknown means the built-in default.
    func setRemoteRecipe(_ value: String?) {
        remoteRecipe = value
        defaults.set(value, forKey: "motion-remote-recipe")
    }

    func registerSave(_ source: WallpaperMotionCheck.Source, recipe: LivePhotoCompatibility, kind: String, save: Int) {
        check = WallpaperMotionCheck(source: source, recipe: recipe, kind: kind, save: save)
        persist()
    }

    /// A still photo was saved (library, AI Studio, Island Art). A Live Photo question the user has not yet
    /// taken to Photos is dropped, so the trip to set the still never asks whether it moved.
    func noteStillSaved() {
        guard let current = check, !current.leftApp else { return }
        check = nil
        persist()
    }

    /// The app went to the background with a question pending: the user is (most likely) in Photos.
    func noteLeftApp() {
        guard var current = check, !current.answered, !current.leftApp else { return }
        current.leftApp = true
        check = current
        persist()
    }

    /// Returns true when the rating prompt should follow.
    func answerYes() -> Bool {
        guard let current = check else { return false }
        AppTelemetry.log(.wallpaperMotionConfirmed, Self.parameters(current))
        confirmedRecipe = current.recipe
        defaults.set(current.recipe.rawValue, forKey: "motion-recipe")
        check = nil
        persist()
        return WallpaperMotionRules.requestsRating(afterYesOnSave: current.save)
    }

    /// Returns the version to offer next; nil means every version failed (the closing note is logged here).
    func answerNo() -> LivePhotoCompatibility? {
        guard var current = check else { return nil }
        AppTelemetry.log(.wallpaperMotionFailed, Self.parameters(current))
        current.answered = true
        check = current
        persist()
        let next = WallpaperMotionRules.next(after: current.recipe)
        if next == nil { AppTelemetry.log(.wallpaperMotionExhausted, Self.parameters(current)) }
        return next
    }

    /// The user closed the follow-up (closing note or troubleshooting) without re-saving.
    func dismiss() {
        check = nil
        persist()
    }

    static func parameters(_ check: WallpaperMotionCheck) -> [String: String] {
        ["recipe": check.recipe.rawValue, "kind": check.kind, "ios": UIDevice.current.systemVersion, "model": deviceModel]
    }

    /// The hardware identifier, such as "iPhone17,1".
    static var deviceModel: String {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { buffer in
            String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    private func persist() {
        if let check, let data = try? JSONEncoder().encode(check) { defaults.set(data, forKey: "motion-check") }
        else { defaults.removeObject(forKey: "motion-check") }
    }
}
