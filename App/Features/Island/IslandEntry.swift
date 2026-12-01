import UIKit

/// A wallpaper handed to the Island Art composer from another screen (library detail, AI Studio, Discover).
struct IslandBaseImage: Identifiable {
    let id = UUID()
    let image: UIImage

    /// Entry points show only on iPhones with a Dynamic Island and while the manifest has not switched it off.
    @MainActor static var isOffered: Bool {
        IslandEntryRules.isOffered(hasIsland: IslandComposerView.isAvailable, remoteSwitch: WallpaperStore.shared.features.island)
    }
}

enum IslandEntryRules {
    static func isOffered(hasIsland: Bool, remoteSwitch: Bool) -> Bool { hasIsland && remoteSwitch }
}
