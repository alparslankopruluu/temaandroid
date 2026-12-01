import Foundation

/// Colour swatches the library filters by. Each item lands in exactly one, from its dominant colour.
enum WallpaperColor: String, CaseIterable, Identifiable, Sendable {
    case dark, light, red, orange, yellow, green, teal, blue, purple, pink

    var id: String { rawValue }
    var titleKey: String { "wall.color.\(rawValue)" }

    /// The swatch drawn in the filter row, as 0...1 RGB.
    var swatch: (red: Double, green: Double, blue: Double) {
        switch self {
        case .dark: (0.07, 0.08, 0.10)
        case .light: (0.92, 0.92, 0.90)
        case .red: (0.90, 0.22, 0.24)
        case .orange: (0.97, 0.55, 0.18)
        case .yellow: (0.98, 0.84, 0.24)
        case .green: (0.30, 0.78, 0.40)
        case .teal: (0.18, 0.76, 0.78)
        case .blue: (0.22, 0.46, 0.95)
        case .purple: (0.58, 0.36, 0.92)
        case .pink: (0.95, 0.42, 0.70)
        }
    }

    /// `#RRGGBB` (or `RRGGBB`) upper-cased with a leading `#`; nil for anything else.
    static func normalizedHex(_ value: String) -> String? {
        var hex = value.trimmingCharacters(in: .whitespaces)
        if hex.hasPrefix("#") { hex.removeFirst() }
        guard hex.count == 6, hex.allSatisfy(\.isHexDigit) else { return nil }
        return "#" + hex.uppercased()
    }

    static func rgb(_ hex: String) -> (red: Double, green: Double, blue: Double)? {
        guard let normalized = normalizedHex(hex), let value = UInt32(normalized.dropFirst(), radix: 16) else { return nil }
        return (Double((value >> 16) & 0xFF) / 255, Double((value >> 8) & 0xFF) / 255, Double(value & 0xFF) / 255)
    }

    /// Hue buckets on HSB. Very dark or grey colours are "dark"; pale greys and whites are "light".
    static func bucket(forHex hex: String?) -> WallpaperColor? {
        guard let hex, let (r, g, b) = rgb(hex) else { return nil }
        let maximum = max(r, g, b), minimum = min(r, g, b)
        let brightness = maximum
        let saturation = maximum == 0 ? 0 : (maximum - minimum) / maximum
        if brightness < 0.22 { return .dark }
        if saturation < 0.18 { return brightness > 0.62 ? .light : .dark }
        let delta = maximum - minimum
        var hue: Double
        if maximum == r { hue = (g - b) / delta }
        else if maximum == g { hue = (b - r) / delta + 2 }
        else { hue = (r - g) / delta + 4 }
        hue *= 60
        if hue < 0 { hue += 360 }
        switch hue {
        case ..<15: return .red
        case ..<42: return .orange
        case ..<70: return .yellow
        case ..<160: return .green
        case ..<195: return .teal
        case ..<255: return .blue
        case ..<290: return .purple
        case ..<340: return .pink
        default: return .red
        }
    }
}

/// The chip row: everything, the user's favourites, or one known category.
enum WallpaperFilter: Hashable, Sendable, Identifiable {
    case all
    case favorites
    case category(String)

    var id: String {
        switch self {
        case .all: "all"
        case .favorites: "favorites"
        case .category(let id): "category.\(id)"
        }
    }

    var titleKey: String {
        switch self {
        case .all: "wall.filter.all"
        case .favorites: "wall.filter.favorites"
        case .category(let id): WallpaperCategory(id: id).titleKey
        }
    }
}

/// Pure library rules: scheduling, Today, gating, filtering. Views and the store only call these.
enum WallpaperRules {
    /// Items whose first day has arrived, newest first; manifest order breaks ties.
    static func visible(_ items: [WallpaperItem], on today: WallpaperDay) -> [WallpaperItem] {
        items.enumerated()
            .filter { $0.element.day <= today }
            .sorted { lhs, rhs in
                lhs.element.day != rhs.element.day ? lhs.element.day > rhs.element.day : lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    /// Exactly one Today's wallpaper, the same on every device:
    /// 1. the first item in manifest order dated exactly today (the manifest is one file, so its order is
    ///    shared by every device; several items on one day never make several free items);
    /// 2. otherwise, among the visible Pro items sorted by id, the one at `dayNumber % count`, so it still
    ///    changes daily when no drop is scheduled;
    /// 3. with no visible Pro item, the same pick over all visible items.
    /// Nil only when nothing is visible.
    static func todays(_ items: [WallpaperItem], on today: WallpaperDay) -> WallpaperItem? {
        if let dated = items.first(where: { $0.day == today }) { return dated }
        let visible = visible(items, on: today)
        let pro = visible.filter(\.isPro)
        let pool = (pro.isEmpty ? visible : pro).sorted { $0.id < $1.id }
        guard !pool.isEmpty else { return nil }
        return pool[today.dayNumber % pool.count]
    }

    /// Only Today's wallpaper (`todays`) is free on its day, whatever its `pro` flag; Pro users see none locked.
    static func isLocked(_ item: WallpaperItem, isPro: Bool, todays: WallpaperItem?) -> Bool {
        item.isPro && !isPro && item.id != todays?.id
    }

    static func depth(_ items: [WallpaperItem], on today: WallpaperDay) -> [WallpaperItem] {
        visible(items, on: today).filter(\.isDepth)
    }

    /// Chips worth showing: All, Favourites when there are any, then known categories with a visible item,
    /// in the manifest's category order. Unknown categories only appear under All.
    static func filters(categories: [WallpaperCategory], visible items: [WallpaperItem],
                        favorites: Set<String>) -> [WallpaperFilter] {
        var result: [WallpaperFilter] = [.all]
        if items.contains(where: { favorites.contains($0.id) }) { result.append(.favorites) }
        let present = Set(items.map(\.category))
        result += categories.filter { $0.isKnown && present.contains($0.id) }.map { .category($0.id) }
        return result
    }

    static func apply(_ filter: WallpaperFilter, color: WallpaperColor?, to items: [WallpaperItem],
                      favorites: Set<String>) -> [WallpaperItem] {
        items.filter { item in
            let matchesFilter: Bool
            switch filter {
            case .all: matchesFilter = true
            case .favorites: matchesFilter = favorites.contains(item.id)
            case .category(let id): matchesFilter = item.category == id
            }
            guard matchesFilter else { return false }
            guard let color else { return true }
            return WallpaperColor.bucket(forHex: item.color) == color
        }
    }

    /// Colours present in `items`, in the swatch row's fixed order.
    static func colors(in items: [WallpaperItem]) -> [WallpaperColor] {
        let present = Set(items.compactMap { WallpaperColor.bucket(forHex: $0.color) })
        return WallpaperColor.allCases.filter(present.contains)
    }
}

/// One file in a size-capped disk cache.
struct CachedFileInfo: Equatable, Sendable {
    let name: String
    let bytes: Int
    let lastAccess: Date
}

enum WallpaperCacheRules {
    /// Files to delete, least recently used first, until the rest fit within `capacity` bytes.
    /// `protected` names (the file just written) are never chosen.
    static func evictions(_ files: [CachedFileInfo], capacity: Int, protected: Set<String> = []) -> [String] {
        var total = files.reduce(0) { $0 + max(0, $1.bytes) }
        guard total > capacity else { return [] }
        var removed: [String] = []
        let candidates = files.filter { !protected.contains($0.name) }
            .sorted { $0.lastAccess != $1.lastAccess ? $0.lastAccess < $1.lastAccess : $0.name < $1.name }
        for file in candidates where total > capacity {
            removed.append(file.name)
            total -= max(0, file.bytes)
        }
        return removed
    }
}
