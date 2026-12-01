import Foundation
import Observation
import UIKit

/// The "Did your wallpaper move?" rules. Pure so they can be tested without UI or storage.
enum WallpaperMotionRules {
    /// The compatibility version to try after `recipe` failed; nil once every version has been tried.
    /// The order starts at the save's first recipe and then follows `allCases`, so a save that began on a
    /// remote `original` still tries `.standard` and `.short`.
    static func next(after recipe: LivePhotoCompatibility, startedWith first: LivePhotoCompatibility? = nil) -> LivePhotoCompatibility? {
        // Without a first recipe (older checks) the plain `allCases` order applies.
        let start = first ?? .standard
        let order = [start] + LivePhotoCompatibility.allCases.filter { $0 != start }
        guard let index = order.firstIndex(of: recipe), index + 1 < order.count else { return nil }
        return order[index + 1]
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
    /// The recipe of the original save; re-saves keep it so the try order is fixed. Nil in checks saved by 1.0.5 betas.
    var firstRecipe: LivePhotoCompatibility?
    /// "scene", "loop", "pixel" or "video", for analytics.
    var kind: String
    /// Which successful save this was (1-based); a re-save keeps the number of the save it repairs.
    var save: Int
    var leftApp = false
    var answered = false

    init(source: Source, recipe: LivePhotoCompatibility, firstRecipe: LivePhotoCompatibility? = nil, kind: String, save: Int) {
        self.source = source
        self.recipe = recipe
        self.firstRecipe = firstRecipe
        self.kind = kind
        self.save = save
    }
}

/// A converted video kept in Application Support while its motion question is open, so a compatibility
/// re-save still works after the app restarts. Stored by path relative to Application Support.
enum MotionClipStore {
    static let folder = "motion-clips"
    static var base: URL { URL.applicationSupportDirectory }

    /// An absolute path (older checks) is used as is; anything else is relative to Application Support.
    static func url(for path: String) -> URL {
        path.hasPrefix("/") ? URL(fileURLWithPath: path) : base.appending(path: path)
    }

    /// Copies `clip` into the folder and returns its relative path.
    static func keep(_ clip: URL) async throws -> String {
        let name = "clip-\(UUID().uuidString).\(clip.pathExtension.isEmpty ? "mov" : clip.pathExtension)"
        let relative = "\(folder)/\(name)"
        let destination = base.appending(path: relative)
        try await Task.detached(priority: .utility) {
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: clip, to: destination)
        }.value
        return relative
    }

    /// Deletes every kept clip except `keeping` (a relative path), off the main thread.
    static func prune(keeping: String?) {
        let directory = base.appending(path: folder)
        let kept = keeping.map { base.appending(path: $0).lastPathComponent }
        Task.detached(priority: .utility) {
            let files = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
            for file in files where file != kept { try? FileManager.default.removeItem(at: directory.appending(path: file)) }
        }
    }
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
        let first = check?.source == source ? (check?.firstRecipe ?? check?.recipe) : nil
        check = WallpaperMotionCheck(source: source, recipe: recipe, firstRecipe: first ?? recipe, kind: kind, save: save)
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
        let next = WallpaperMotionRules.next(after: current.recipe, startedWith: current.firstRecipe)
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
        // A kept video lives only as long as its question.
        if case let .clip(path, _, _)? = check?.source, !path.hasPrefix("/") { MotionClipStore.prune(keeping: path) }
        else { MotionClipStore.prune(keeping: nil) }
    }
}
