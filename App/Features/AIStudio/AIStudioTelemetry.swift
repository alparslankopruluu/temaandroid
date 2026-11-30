import FirebaseAnalytics

/// AI Studio analytics. Parameters carry curated ids and failure reasons only, never images or prompts.
enum AIStudioEvent: String, Sendable {
    case opened = "ai_studio_opened"
    case generateStarted = "ai_generate_started"
    case generateCompleted = "ai_generate_completed"
    case generateFailed = "ai_generate_failed"
    case saved = "ai_wallpaper_saved"
    case paywallOpened = "ai_paywall_opened"
}

extension AppTelemetry {
    static func log(_ event: AIStudioEvent, _ parameters: [String: String]? = nil) {
        Analytics.logEvent(event.rawValue, parameters: parameters)
    }
}
