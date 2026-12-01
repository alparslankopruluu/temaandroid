import FirebaseAnalytics

/// AI Studio analytics. Parameters carry curated ids and failure reasons only, never images or prompts.
enum AIStudioEvent: String, Sendable {
    case opened = "ai_studio_opened"
    case generateStarted = "ai_generate_started"
    case generateCompleted = "ai_generate_completed"
    case generateFailed = "ai_generate_failed"
    case saved = "ai_wallpaper_saved"
    case paywallOpened = "ai_paywall_opened"
    case generateCancelled = "ai_generate_cancelled"
    /// The app thought the user was Pro, the server did not, even after an entitlement refresh and a retry.
    case proMismatch = "ai_pro_mismatch"
}

extension AppTelemetry {
    static func log(_ event: AIStudioEvent, _ parameters: [String: String]? = nil) {
        Analytics.logEvent(event.rawValue, parameters: parameters)
    }
}
