import FirebaseAnalytics
import Foundation

enum WallpaperEvent: String {
    case libraryViewed = "wallpaper_library_viewed"
    case opened = "wallpaper_opened"
    case saved = "wallpaper_saved"
    case saveFailed = "wallpaper_save_failed"
    case shared = "wallpaper_shared"
    case favorited = "wallpaper_favorited"
    case lockedTapped = "wallpaper_locked_tapped"
    case manifestFailed = "wallpaper_manifest_failed"
    case filterChanged = "wallpaper_filter_changed"
}

extension AppTelemetry {
    static func log(_ event: WallpaperEvent, _ parameters: [String: String]? = nil) {
        Analytics.logEvent(event.rawValue, parameters: parameters)
    }
}
