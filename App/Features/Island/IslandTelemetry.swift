import FirebaseAnalytics

/// Analytics for Dynamic Island art. Kept in this module so `AppTelemetry.Event` stays untouched.
enum IslandEvent: String {
    case opened = "island_opened"
    case accessoryChosen = "island_accessory_chosen"
    case saved = "island_saved"
    case saveFailed = "island_save_failed"
    case proOffered = "island_pro_offered"
}

extension AppTelemetry {
    static func log(_ event: IslandEvent, _ parameters: [String: String]? = nil) {
        Analytics.logEvent(event.rawValue, parameters: parameters)
    }
}
