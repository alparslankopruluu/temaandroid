import FirebaseAnalytics
import UIKit

enum IconThemeEvent: String {
    case viewed = "icon_theme_viewed"
    case installStarted = "icon_theme_install_started"
    case profileServed = "icon_theme_profile_served"
    case profileNotServed = "icon_theme_profile_not_served"
    case failed = "icon_theme_failed"
    case fallbackOpened = "icon_theme_fallback_opened"
    case linkCopied = "icon_theme_link_copied"
}

extension AppTelemetry {
    static func log(_ event: IconThemeEvent, _ parameters: [String: String]? = nil) {
        Analytics.logEvent(event.rawValue, parameters: parameters)
    }
}

@MainActor protocol AppAvailabilityProbing {
    func availability(of app: IconThemeApp) -> IconThemeAvailability
}

/// `canOpenURL` answers only for schemes declared in `LSApplicationQueriesSchemes`; others are `.unknown`.
@MainActor struct SystemAppAvailabilityProbe: AppAvailabilityProbing {
    private let declared: Set<String>
    init(bundle: Bundle = .main) {
        declared = Set((bundle.object(forInfoDictionaryKey: "LSApplicationQueriesSchemes") as? [String]) ?? [])
    }
    func availability(of app: IconThemeApp) -> IconThemeAvailability {
        IconThemeAvailability.resolve(scheme: app.scheme, declaredSchemes: declared) { UIApplication.shared.canOpenURL($0) }
    }
}

@MainActor protocol IconThemeSystem {
    func open(_ url: URL) async -> Bool
    /// Keeps the app running briefly in the background; returns a token for `endBackgroundWork`.
    func beginBackgroundWork(onExpire: @escaping @MainActor @Sendable () -> Void) -> UIBackgroundTaskIdentifier
    func endBackgroundWork(_ token: UIBackgroundTaskIdentifier)
    func copy(_ text: String)
}

@MainActor struct LiveIconThemeSystem: IconThemeSystem {
    func open(_ url: URL) async -> Bool { await UIApplication.shared.open(url) }
    func beginBackgroundWork(onExpire: @escaping @MainActor @Sendable () -> Void) -> UIBackgroundTaskIdentifier {
        UIApplication.shared.beginBackgroundTask(withName: "IconThemeProfile", expirationHandler: onExpire)
    }
    func endBackgroundWork(_ token: UIBackgroundTaskIdentifier) {
        guard token != .invalid else { return }
        UIApplication.shared.endBackgroundTask(token)
    }
    func copy(_ text: String) { UIPasteboard.general.string = text }
}
