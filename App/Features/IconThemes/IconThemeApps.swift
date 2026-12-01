import Foundation

/// An app that one of the 24 pack icons can open.
struct IconThemeApp: Hashable, Sendable, Identifiable {
    enum Name: Hashable, Sendable {
        /// An Apple app whose name the app already localizes (an `icon.N` key).
        case localized(String)
        /// A product name that is never translated.
        case brand(String)
    }

    let bundleID: String
    let name: Name
    /// URL scheme that opens the app. `nil` means the only way to open it is the MDM-only bundle key,
    /// so the app cannot be selected and the Shortcuts guide stays the way to theme it.
    let scheme: String?
    let isApple: Bool

    var id: String { bundleID }
    var launchURL: URL? { scheme.flatMap { URL(string: "\($0)://") } }
    var label: String {
        switch name {
        case .localized(let key): L(key)
        case .brand(let value): value
        }
    }

    static func apple(_ bundleID: String, _ key: String, _ scheme: String?) -> Self {
        .init(bundleID: bundleID, name: .localized(key), scheme: scheme, isApple: true)
    }
    static func appleBrand(_ bundleID: String, _ name: String, _ scheme: String?) -> Self {
        .init(bundleID: bundleID, name: .brand(name), scheme: scheme, isApple: true)
    }
    static func other(_ bundleID: String, _ name: String, _ scheme: String) -> Self {
        .init(bundleID: bundleID, name: .brand(name), scheme: scheme, isApple: false)
    }
}

/// Which apps each of the 24 pack icons stands for (index = icon index), default candidate first.
enum IconThemeAppTable {
    static let candidates: [[IconThemeApp]] = [
        [.apple("com.apple.mobilephone", "icon.0", nil), .other("net.whatsapp.WhatsApp", "WhatsApp", "whatsapp")],
        [.apple("com.apple.MobileSMS", "icon.1", "sms"), .other("net.whatsapp.WhatsApp", "WhatsApp", "whatsapp"),
         .other("ph.telegra.Telegraph", "Telegram", "tg"), .other("com.facebook.Messenger", "Messenger", "fb-messenger")],
        [.apple("com.apple.mobilemail", "icon.2", "message"), .other("com.google.Gmail", "Gmail", "googlegmail"),
         .other("com.microsoft.Office.Outlook", "Outlook", "ms-outlook")],
        [.appleBrand("com.apple.mobilesafari", "Safari", "x-web-search"), .other("com.google.chrome.ios", "Chrome", "googlechrome"),
         .other("org.mozilla.ios.Firefox", "Firefox", "firefox")],
        [.apple("com.apple.camera", "icon.4", nil), .other("com.burbn.instagram", "Instagram", "instagram"),
         .other("com.toyopagroup.picaboo", "Snapchat", "snapchat")],
        [.apple("com.apple.mobileslideshow", "icon.5", "photos-redirect"), .other("com.google.photos", "Google Photos", "googlephotos")],
        [.apple("com.apple.Music", "icon.6", "music"), .other("com.spotify.client", "Spotify", "spotify"),
         .other("com.google.ios.youtubemusic", "YouTube Music", "youtubemusic")],
        [.apple("com.apple.Preferences", "icon.7", nil)],
        [.apple("com.apple.mobilecal", "icon.8", "calshow"), .other("com.google.calendar", "Google Calendar", "googlecalendar")],
        [.apple("com.apple.mobiletimer", "icon.9", nil)],
        [.apple("com.apple.Maps", "icon.10", "maps"), .other("com.google.Maps", "Google Maps", "comgooglemaps"),
         .other("com.waze.iphone", "Waze", "waze")],
        [.apple("com.apple.weather", "icon.11", nil)],
        [.apple("com.apple.mobilenotes", "icon.12", "mobilenotes"), .other("notion.id", "Notion", "notion")],
        [.apple("com.apple.reminders", "icon.13", "x-apple-reminderkit"), .other("com.todoist.ios", "Todoist", "todoist")],
        [.apple("com.apple.DocumentsApp", "icon.14", "shareddocuments"), .other("com.google.Drive", "Google Drive", "googledrive")],
        [.appleBrand("com.apple.AppStore", "App Store", "itms-apps"), .other("com.amazon.Amazon", "Amazon", "com.amazon.mobile.shopping")],
        [.apple("com.apple.iBooks", "icon.16", "ibooks"), .other("com.amazon.Lassen", "Kindle", "kindle")],
        [.apple("com.apple.Health", "icon.17", "x-apple-health")],
        [.other("com.google.ios.youtube", "YouTube", "youtube"), .other("com.netflix.Netflix", "Netflix", "nflx"),
         .appleBrand("com.apple.tv", "TV", "videos")],
        [.apple("com.apple.VoiceMemos", "icon.19", nil)],
        [.apple("com.apple.calculator", "icon.20", nil)],
        [.other("com.google.Translate", "Google Translate", "googletranslate"), .other("com.duolingo.DuolingoMobile", "Duolingo", "duolingo")],
        [.apple("com.apple.Home", "icon.22", nil)],
        [.other("pinterest", "Pinterest", "pinterest"), .other("com.zhiliaoapp.musically", "TikTok", "snssdk1233"),
         .other("com.atebits.Tweetie2", "X", "twitter")],
    ]

    /// Every scheme to list under `LSApplicationQueriesSchemes` in `App/Info.plist` (iOS allows 50).
    static var querySchemes: [String] {
        var seen = Set<String>()
        return candidates.joined().compactMap(\.scheme).filter { seen.insert($0).inserted }
    }
}

enum IconThemeAvailability: Sendable, Equatable {
    case installed, missing
    /// The scheme is not declared for querying, so public API cannot tell.
    case unknown
    /// No public way to open the app from a web clip on a manual install.
    case needsShortcuts

    var isSelectable: Bool { self == .installed || self == .unknown }

    static func resolve(scheme: String?, declaredSchemes: Set<String>, canOpen: (URL) -> Bool) -> Self {
        guard let scheme, let url = URL(string: "\(scheme)://") else { return .needsShortcuts }
        guard declaredSchemes.contains(scheme) else { return .unknown }
        return canOpen(url) ? .installed : .missing
    }
}

/// Default pick for one icon: an installed app first, then an Apple app we cannot check
/// (Apple apps ship on the device), otherwise nothing so no dead icon is produced.
func iconThemeDefaultChoice(_ candidates: [IconThemeApp], availability: (IconThemeApp) -> IconThemeAvailability) -> IconThemeApp? {
    candidates.first { availability($0) == .installed }
        ?? candidates.first { $0.isApple && availability($0) == .unknown }
}
