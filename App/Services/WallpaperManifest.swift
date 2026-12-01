import Foundation

/// A calendar day as the manifest writes it (`yyyy-MM-dd`). Days compare in the user's own time zone,
/// so a drop dated tomorrow appears at local midnight wherever the user is.
struct WallpaperDay: Hashable, Comparable, Sendable, Codable {
    let year: Int
    let month: Int
    let day: Int

    init?(year: Int, month: Int, day: Int) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        let components = DateComponents(year: year, month: month, day: day)
        guard (1...12).contains(month), (1...31).contains(day), year > 2000,
              components.isValidDate(in: calendar) else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    init?(_ text: String) {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else { return nil }
        self.init(year: year, month: month, day: day)
    }

    /// Gregorian in the device's time zone. Manifest dates are Gregorian, so day maths never uses the user's
    /// own calendar (Buddhist in Thailand, Japanese era years), which would put every drop centuries away.
    static var localCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    /// The local day `date` falls on in `calendar`.
    init(date: Date, calendar: Calendar = WallpaperDay.localCalendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        year = parts.year ?? 1970
        month = parts.month ?? 1
        day = parts.day ?? 1
    }

    var text: String { String(format: "%04d-%02d-%02d", year, month, day) }

    /// Days since 1970-01-01 (proleptic Gregorian); never negative for valid manifest days.
    var dayNumber: Int {
        // Howard Hinnant's days_from_civil.
        let y = month <= 2 ? year - 1 : year
        let era = y / 400
        let yoe = y - era * 400
        let mp = (month + 9) % 12
        let doy = (153 * mp + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return max(0, era * 146_097 + doe - 719_468)
    }

    static func < (lhs: WallpaperDay, rhs: WallpaperDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

/// Remote switches. A missing key means on, so an older manifest never turns a feature off by omission.
struct WallpaperFeatures: Equatable, Sendable, Codable {
    var values: [String: Bool] = [:]

    func isEnabled(_ key: String) -> Bool { values[key] ?? true }
    var aiStudio: Bool { isEnabled("aiStudio") }
    var iconThemes: Bool { isEnabled("iconThemes") }
    var island: Bool { isEnabled("island") }
}

struct WallpaperCategory: Equatable, Sendable, Codable, Identifiable {
    let id: String
    /// The app's own string key; a manifest key the app does not ship is never shown.
    var titleKey: String { "wall.category.\(id)" }

    /// The ten categories 1.0.5 ships strings for. Anything else is listed only under "All".
    static let knownIDs = ["space", "nature", "ocean", "city", "cars", "animals", "abstract", "minimal", "neon", "anime"]
    var isKnown: Bool { Self.knownIDs.contains(id) }
}

struct WallpaperItem: Equatable, Sendable, Codable, Identifiable, Hashable {
    let id: String
    let category: String
    let tags: [String]
    let collections: [String]
    /// Dominant colour as `#RRGGBB`; nil when the manifest value is not a valid hex colour.
    let color: String?
    let thumb: URL
    let full: URL
    let isPro: Bool
    let day: WallpaperDay

    var isDepth: Bool { collections.contains("depth") }
}

struct WallpaperManifest: Equatable, Sendable, Codable {
    static let supportedVersion = 1
    let version: Int
    let generatedAt: Date?
    let features: WallpaperFeatures
    /// Raw recipe name; the export side maps unknown names to its built-in default.
    let livePhotoRecipe: String
    let categories: [WallpaperCategory]
    let items: [WallpaperItem]
    /// Items dropped while decoding, kept for diagnostics.
    let skippedItemCount: Int

    static let defaultRecipe = "default"
}

enum WallpaperManifestError: Error, Equatable, Sendable {
    case notJSON
    case unsupportedVersion(Int?)
    case insecureLocation
}

/// Turns manifest bytes into a `WallpaperManifest`. Unknown keys are ignored, a malformed item or category
/// is skipped, and only a broken envelope (not an object, wrong version) rejects the whole document.
enum WallpaperManifestParser {
    static let maximumBytes = 2_000_000

    static func parse(_ data: Data, manifestURL: URL) throws -> WallpaperManifest {
        guard ValidatedRemoteContent.isSafeHTTPSBaseURL(manifestURL) else {
            throw WallpaperManifestError.insecureLocation
        }
        guard data.count <= maximumBytes,
              let object = try? JSONSerialization.jsonObject(with: data),
              let root = object as? [String: Any] else { throw WallpaperManifestError.notJSON }
        let version = (root["version"] as? NSNumber).flatMap { isBoolean($0) ? nil : $0.intValue }
        guard version == WallpaperManifest.supportedVersion else {
            throw WallpaperManifestError.unsupportedVersion(version)
        }
        let base = manifestURL.deletingLastPathComponent()

        var features = WallpaperFeatures()
        if let raw = root["features"] as? [String: Any] {
            for (key, value) in raw {
                if let number = value as? NSNumber, isBoolean(number) { features.values[key] = number.boolValue }
            }
        }
        let recipe = (root["livePhotoRecipe"] as? String).flatMap { value -> String? in
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        } ?? WallpaperManifest.defaultRecipe

        var seenCategories = Set<String>()
        let categories: [WallpaperCategory] = ((root["categories"] as? [Any]) ?? []).compactMap { entry in
            guard let entry = entry as? [String: Any], let id = entry["id"] as? String,
                  isSafeIdentifier(id), seenCategories.insert(id).inserted else { return nil }
            return WallpaperCategory(id: id)
        }

        var seenItems = Set<String>()
        var skipped = 0
        var items: [WallpaperItem] = []
        for entry in (root["items"] as? [Any]) ?? [] {
            if let item = parseItem(entry, base: base), seenItems.insert(item.id).inserted {
                items.append(item)
            } else {
                skipped += 1
            }
        }
        let generatedAt = (root["generatedAt"] as? String).flatMap { try? Date($0, strategy: .iso8601) }
        return WallpaperManifest(version: 1, generatedAt: generatedAt, features: features, livePhotoRecipe: recipe,
                                 categories: categories, items: items, skippedItemCount: skipped)
    }

    static func parseItem(_ entry: Any, base: URL) -> WallpaperItem? {
        guard let entry = entry as? [String: Any],
              let id = entry["id"] as? String, isSafeIdentifier(id),
              let category = entry["category"] as? String, !category.isEmpty,
              let thumbPath = entry["thumb"] as? String, let thumb = resolve(thumbPath, base: base),
              let fullPath = entry["full"] as? String, let full = resolve(fullPath, base: base),
              let dayText = entry["date"] as? String, let day = WallpaperDay(dayText) else { return nil }
        let pro: Bool
        switch entry["pro"] {
        case nil: pro = true // An item the server forgot to label stays locked rather than given away.
        case let number as NSNumber where isBoolean(number): pro = number.boolValue
        default: return nil
        }
        let tags = ((entry["tags"] as? [Any]) ?? []).compactMap { $0 as? String }
        let collections = ((entry["collections"] as? [Any]) ?? []).compactMap { $0 as? String }
        let color = (entry["color"] as? String).flatMap { WallpaperColor.normalizedHex($0) }
        return WallpaperItem(id: id, category: category, tags: tags, collections: collections, color: color,
                             thumb: thumb, full: full, isPro: pro, day: day)
    }

    /// Relative paths resolve against the manifest's folder and may not climb out of it.
    static func resolve(_ path: String, base: URL) -> URL? {
        ValidatedRemoteContent.safeAssetURL(baseURL: base, relativePath: path)
    }

    static func isSafeIdentifier(_ value: String) -> Bool {
        !value.isEmpty && value.count <= 64 && value.utf8.allSatisfy { byte in
            (48...57).contains(byte) || (65...90).contains(byte) || (97...122).contains(byte) || byte == 45 || byte == 95
        }
    }

    private static func isBoolean(_ number: NSNumber) -> Bool {
        CFGetTypeID(number) == CFBooleanGetTypeID()
    }

    /// The wallpaper manifest lives next to the scene catalog on the same host: only the path changes.
    /// The configured manifest URL when it is a safe https URL ending in a `.json` file.
    static func manifestURL(configured: String) -> URL? {
        let text = configured.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text), url.pathExtension == "json",
              ValidatedRemoteContent.isSafeHTTPSBaseURL(url) else { return nil }
        return url
    }

}
