import Foundation
import Observation
import UIKit

/// The library's single source of truth: the manifest (fresh or last good), the remote feature switches,
/// the Live Photo recipe name and the user's local favourites. Other modules read `features` and
/// `livePhotoRecipe` from `WallpaperStore.shared`.
@MainActor @Observable final class WallpaperStore {
    enum Phase: Equatable {
        case idle, loading, loaded, empty, failed
    }

    static let shared = WallpaperStore.live()

    private(set) var manifest: WallpaperManifest?
    private(set) var phase: Phase = .idle
    /// True while the visible manifest is the disk copy because the last fetch failed.
    private(set) var isOffline = false
    private(set) var favorites: Set<String>
    /// A missing manifest or missing key means on.
    var features: WallpaperFeatures { manifest?.features ?? WallpaperFeatures() }
    var livePhotoRecipe: String { manifest?.livePhotoRecipe ?? WallpaperManifest.defaultRecipe }

    @ObservationIgnored private let provider: (any WallpaperManifestProviding)?
    @ObservationIgnored let images: WallpaperImageCache
    @ObservationIgnored let saver: any WallpaperPhotoSaving
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date
    /// Receives `livePhotoRecipe` after every successful load (disk or network); the live store hands it to
    /// `WallpaperMotionStore`, whose `defaultRecipe` every Live Photo export reads.
    @ObservationIgnored private let onRecipe: (@MainActor (String) -> Void)?
    @ObservationIgnored private var lastFetch: Date?
    /// Set after a fetch whose response carried a `Date` header; corrects a device clock moved by more than a day.
    private var serverTime: WallpaperServerTime?
    @ObservationIgnored private let uptime: () -> TimeInterval
    @ObservationIgnored private var didLoadCache = false
    static let favoritesKey = "wallpaper-favorites"

    init(provider: (any WallpaperManifestProviding)?, images: WallpaperImageCache = .shared,
         saver: any WallpaperPhotoSaving = WallpaperPhotoSaver(), defaults: UserDefaults = .standard,
         now: @escaping () -> Date = { LockScreenClock.displayDate(.now) },
         onRecipe: (@MainActor (String) -> Void)? = nil,
         uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.uptime = uptime
        self.provider = provider
        self.onRecipe = onRecipe
        self.images = images
        self.saver = saver
        self.defaults = defaults
        self.now = now
        favorites = Set(defaults.stringArray(forKey: Self.favoritesKey) ?? [])
    }

    static func live() -> WallpaperStore {
        WallpaperStore(provider: WallpaperManifestClient.live(),
                       onRecipe: { WallpaperMotionStore.shared.setRemoteRecipe($0) })
    }

    var today: WallpaperDay {
        WallpaperDay(date: WallpaperClock.effectiveDate(device: now(), server: serverTime, uptime: uptime()))
    }
    var visibleItems: [WallpaperItem] { WallpaperRules.visible(manifest?.items ?? [], on: today) }
    var todaysItem: WallpaperItem? { WallpaperRules.todays(manifest?.items ?? [], on: today) }
    var depthItems: [WallpaperItem] { WallpaperRules.depth(manifest?.items ?? [], on: today) }

    func isLocked(_ item: WallpaperItem, isPro: Bool) -> Bool {
        WallpaperRules.isLocked(item, isPro: isPro, todays: todaysItem)
    }

    /// Shows the disk copy at once, then fetches unless a fetch succeeded in the last 15 minutes.
    func refreshIfStale() async {
        await loadCacheOnce()
        if let lastFetch, now().timeIntervalSince(lastFetch) < 15 * 60 { return }
        await refresh()
    }

    func refresh() async {
        await loadCacheOnce()
        guard let provider else {
            phase = manifest == nil ? .failed : phase
            return
        }
        if manifest == nil { phase = .loading }
        do {
            let fresh = try await provider.fetch()
            serverTime = await provider.lastServerTime() ?? serverTime
            apply(fresh)
            isOffline = false
            lastFetch = now()
        } catch {
            isOffline = manifest != nil
            if manifest == nil { phase = .failed }
            AppTelemetry.log(WallpaperEvent.manifestFailed, ["cached": manifest == nil ? "0" : "1"])
        }
    }

    /// Test and preview entry: install a manifest without a provider.
    func install(_ manifest: WallpaperManifest, serverTime: WallpaperServerTime? = nil) {
        if let serverTime { self.serverTime = serverTime }
        apply(manifest)
    }

    func toggleFavorite(_ id: String) {
        if favorites.remove(id) == nil {
            favorites.insert(id)
            AppTelemetry.log(WallpaperEvent.favorited, ["wallpaper": id])
        }
        defaults.set(favorites.sorted(), forKey: Self.favoritesKey)
    }

    private func loadCacheOnce() async {
        guard !didLoadCache else { return }
        didLoadCache = true
        if manifest == nil, let cached = await provider?.cached() { apply(cached) }
    }

    private func apply(_ manifest: WallpaperManifest) {
        self.manifest = manifest
        onRecipe?(manifest.livePhotoRecipe)
        phase = WallpaperRules.visible(manifest.items, on: today).isEmpty ? .empty : .loaded
    }
}
