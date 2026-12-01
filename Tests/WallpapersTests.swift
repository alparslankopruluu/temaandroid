import XCTest
@testable import ScreenMotion

/// Serves fixed bytes per URL; anything else fails like a network error.
final class FixtureWallpaperLoader: WallpaperDataLoading, @unchecked Sendable {
    // Invariant: `responses` is written only before the loader is handed to an actor, then only read.
    var responses: [URL: (Data, String?)] = [:]
    private let lock = NSLock()
    private var _requests: [URL] = []
    var requests: [URL] { lock.withLock { _requests } }

    func data(from url: URL) async throws -> (Data, String?) {
        lock.withLock { _requests.append(url) }
        guard let response = responses[url] else { throw URLError(.notConnectedToInternet) }
        return response
    }
}

struct RecordingPhotoSaver: WallpaperPhotoSaving {
    func saveStill(at file: URL) async throws {}
}

enum WallpaperFixtures {
    static let manifestURL = URL(string: "https://screenmotion-dev.web.app/wallpapers/v1/manifest.json")!

    static func item(_ id: String, category: String = "space", date: String = "2026-11-20", pro: Bool = false,
                     color: String = "#101828", collections: [String] = []) -> [String: Any] {
        ["id": id, "category": category, "tags": ["dark"], "collections": collections, "color": color,
         "thumb": "t/\(id).jpg", "full": "f/\(id).jpg", "pro": pro, "date": date]
    }

    static func data(items: [Any], extra: [String: Any] = [:]) -> Data {
        var root: [String: Any] = [
            "version": 1, "generatedAt": "2026-12-01T00:00:00Z",
            "features": ["aiStudio": true, "island": false],
            "livePhotoRecipe": "compat-a",
            "categories": WallpaperCategory.knownIDs.map { ["id": $0, "titleKey": "wall.category.\($0)"] },
            "items": items,
        ]
        root.merge(extra) { $1 }
        return (try? JSONSerialization.data(withJSONObject: root)) ?? Data()
    }

    static func parse(_ items: [Any], extra: [String: Any] = [:]) throws -> WallpaperManifest {
        try WallpaperManifestParser.parse(data(items: items, extra: extra), manifestURL: manifestURL)
    }
}

final class WallpapersTests: XCTestCase {
    private let today = WallpaperDay("2026-12-01")!

    // MARK: Parsing

    func testParsesManifestAndResolvesRelativePathsAgainstManifestFolder() throws {
        let manifest = try WallpaperFixtures.parse([WallpaperFixtures.item("w0001", pro: true, collections: ["depth"])])
        XCTAssertEqual(manifest.items.count, 1)
        let item = try XCTUnwrap(manifest.items.first)
        XCTAssertEqual(item.thumb.absoluteString, "https://screenmotion-dev.web.app/wallpapers/v1/t/w0001.jpg")
        XCTAssertEqual(item.full.absoluteString, "https://screenmotion-dev.web.app/wallpapers/v1/f/w0001.jpg")
        XCTAssertTrue(item.isPro)
        XCTAssertTrue(item.isDepth)
        XCTAssertEqual(item.color, "#101828")
        XCTAssertEqual(manifest.livePhotoRecipe, "compat-a")
        XCTAssertTrue(manifest.features.aiStudio)
        XCTAssertFalse(manifest.features.island)
        XCTAssertTrue(manifest.features.iconThemes, "A missing feature key means on")
        XCTAssertEqual(manifest.categories.count, 10)
    }

    func testMalformedItemsAreSkippedNotTheManifest() throws {
        var badDate = WallpaperFixtures.item("bad1"); badDate["date"] = "2026-13-01"
        var noThumb = WallpaperFixtures.item("bad2"); noThumb.removeValue(forKey: "thumb")
        var climbing = WallpaperFixtures.item("bad3"); climbing["full"] = "../../secret.jpg"
        var absolute = WallpaperFixtures.item("bad4"); absolute["thumb"] = "/t/x.jpg"
        var badID = WallpaperFixtures.item("bad5"); badID["id"] = "../x"
        var stringPro = WallpaperFixtures.item("bad6"); stringPro["pro"] = "yes"
        let duplicate = WallpaperFixtures.item("ok1")
        var unknownKeys = WallpaperFixtures.item("ok2"); unknownKeys["sparkle"] = ["x": 1]
        var badColor = WallpaperFixtures.item("ok3"); badColor["color"] = "teal"
        let manifest = try WallpaperFixtures.parse([
            WallpaperFixtures.item("ok1"), badDate, noThumb, climbing, absolute, badID, stringPro, duplicate,
            unknownKeys, badColor, "not an object",
        ], extra: ["unknownTopLevel": true])
        XCTAssertEqual(manifest.items.map(\.id), ["ok1", "ok2", "ok3"])
        XCTAssertEqual(manifest.skippedItemCount, 8) // six malformed, one duplicate, one non-object
        XCTAssertNil(manifest.items.last?.color, "An invalid colour drops the colour, not the item")
    }

    func testMissingProFlagStaysLocked() throws {
        var item = WallpaperFixtures.item("w1"); item.removeValue(forKey: "pro")
        XCTAssertEqual(try WallpaperFixtures.parse([item]).items.first?.isPro, true)
    }

    func testEnvelopeErrorsRejectTheDocument() {
        let url = WallpaperFixtures.manifestURL
        XCTAssertThrowsError(try WallpaperManifestParser.parse(Data("[]".utf8), manifestURL: url)) {
            XCTAssertEqual($0 as? WallpaperManifestError, .notJSON)
        }
        XCTAssertThrowsError(try WallpaperManifestParser.parse(Data("{\"version\":2}".utf8), manifestURL: url)) {
            XCTAssertEqual($0 as? WallpaperManifestError, .unsupportedVersion(2))
        }
        XCTAssertThrowsError(try WallpaperManifestParser.parse(Data("{\"version\":true}".utf8), manifestURL: url))
        XCTAssertThrowsError(try WallpaperManifestParser.parse(Data("not json".utf8), manifestURL: url))
        XCTAssertThrowsError(try WallpaperManifestParser.parse(WallpaperFixtures.data(items: []),
                                                               manifestURL: URL(string: "http://example.com/m.json")!))
    }

    func testMissingOptionalsFallBackToDefaults() throws {
        let data = Data("{\"version\":1,\"items\":[]}".utf8)
        let manifest = try WallpaperManifestParser.parse(data, manifestURL: WallpaperFixtures.manifestURL)
        XCTAssertEqual(manifest.livePhotoRecipe, WallpaperManifest.defaultRecipe)
        XCTAssertTrue(manifest.features.aiStudio && manifest.features.iconThemes && manifest.features.island)
        XCTAssertTrue(manifest.categories.isEmpty)
        let blankRecipe = try WallpaperFixtures.parse([], extra: ["livePhotoRecipe": "  "])
        XCTAssertEqual(blankRecipe.livePhotoRecipe, WallpaperManifest.defaultRecipe)
    }

    func testConfiguredManifestURLMustBeHTTPSJSON() {
        let live = "https://screenmotion-content.kprl884.workers.dev/wallpapers/v1/manifest.json"
        XCTAssertEqual(WallpaperManifestParser.manifestURL(configured: " \(live) ")?.absoluteString, live)
        XCTAssertNil(WallpaperManifestParser.manifestURL(configured: "http://x.com/a.json"))
        XCTAssertNil(WallpaperManifestParser.manifestURL(configured: ""))
        XCTAssertNil(WallpaperManifestParser.manifestURL(configured: "https://x.com/a.json?token=1"))
    }

    @MainActor func testBundledManifestURLIsTheWorkersHost() {
        let configured = Bundle.main.object(forInfoDictionaryKey: "WallpaperManifestURL") as? String
        XCTAssertEqual(configured, "https://screenmotion-content.kprl884.workers.dev/wallpapers/v1/manifest.json")
        XCTAssertEqual(AIStudioConfiguration.bundledBaseURL?.absoluteString, "https://screenmotion-ai.kprl884.workers.dev")
    }

    @MainActor func testEveryLoadHandsTheRecipeToTheMotionStore() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "recipe-\(UUID().uuidString)"))
        var received: [String] = []
        let store = WallpaperStore(provider: nil, saver: RecordingPhotoSaver(), defaults: defaults,
                                   onRecipe: { received.append($0) })
        store.install(try WallpaperFixtures.parse([], extra: ["livePhotoRecipe": "short"]))
        XCTAssertEqual(received, ["short"])
        let motion = WallpaperMotionStore(defaults: defaults)
        motion.setRemoteRecipe(received.last)
        XCTAssertEqual(motion.defaultRecipe, .short, "the scene export reads this recipe")
    }

    func testDayParsingAndOrdering() {
        XCTAssertNil(WallpaperDay("2026-02-30"))
        XCTAssertNil(WallpaperDay("2026-1-01"))
        XCTAssertNil(WallpaperDay("tomorrow"))
        XCTAssertLessThan(WallpaperDay("2026-11-30")!, WallpaperDay("2026-12-01")!)
        XCTAssertEqual(WallpaperDay("2026-12-01")?.text, "2026-12-01")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Pacific/Auckland")!
        let instant = Date(timeIntervalSince1970: 1_796_083_200) // 2026-12-01 00:00 UTC
        XCTAssertEqual(WallpaperDay(date: instant, calendar: calendar).text, "2026-12-01")
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        XCTAssertEqual(WallpaperDay(date: instant, calendar: calendar).text, "2026-11-30")
    }

    // MARK: Scheduling, Today, gating

    func testFutureItemsAreHiddenAndNewestComeFirst() throws {
        let manifest = try WallpaperFixtures.parse([
            WallpaperFixtures.item("old", date: "2026-11-01"),
            WallpaperFixtures.item("today", date: "2026-12-01"),
            WallpaperFixtures.item("tomorrow", date: "2026-12-02"),
            WallpaperFixtures.item("mid", date: "2026-11-15"),
        ])
        XCTAssertEqual(WallpaperRules.visible(manifest.items, on: today).map(\.id), ["today", "mid", "old"])
        XCTAssertEqual(WallpaperRules.visible(manifest.items, on: WallpaperDay("2026-12-02")!).first?.id, "tomorrow")
    }

    func testSeveralItemsOnOneDayMakeExactlyOneFreeItem() throws {
        let manifest = try WallpaperFixtures.parse([
            WallpaperFixtures.item("a", date: "2026-11-30", pro: true),
            WallpaperFixtures.item("b", date: "2026-12-01", pro: true),
            WallpaperFixtures.item("c", date: "2026-12-01", pro: true),
            WallpaperFixtures.item("d", date: "2026-12-01", pro: true),
        ])
        let todays = try XCTUnwrap(WallpaperRules.todays(manifest.items, on: today))
        XCTAssertEqual(todays.id, "b", "the first in manifest order wins")
        let free = manifest.items.filter { !WallpaperRules.isLocked($0, isPro: false, todays: todays) }
        XCTAssertEqual(free.map(\.id), ["b"])
        let tomorrow = try XCTUnwrap(WallpaperDay("2026-12-02"))
        XCTAssertNotEqual(WallpaperRules.todays(manifest.items, on: tomorrow)?.id, nil)
    }

    func testFallbackPicksOneVisibleProItemByDayNumber() throws {
        let manifest = try WallpaperFixtures.parse([
            WallpaperFixtures.item("p2", date: "2026-11-20", pro: true),
            WallpaperFixtures.item("free", date: "2026-11-21", pro: false),
            WallpaperFixtures.item("p1", date: "2026-11-22", pro: true),
            WallpaperFixtures.item("p3", date: "2026-11-23", pro: true),
            WallpaperFixtures.item("future", date: "2026-12-30", pro: true),
        ])
        let day = try XCTUnwrap(WallpaperDay("2026-12-05"))
        let pick = try XCTUnwrap(WallpaperRules.todays(manifest.items, on: day))
        let pool = ["p1", "p2", "p3"]
        XCTAssertEqual(pick.id, pool[day.dayNumber % 3])
        XCTAssertEqual(WallpaperRules.todays(manifest.items.reversed(), on: day)?.id, pick.id, "independent of manifest order")
        let nextDay = try XCTUnwrap(WallpaperDay("2026-12-06"))
        XCTAssertNotEqual(WallpaperRules.todays(manifest.items, on: nextDay)?.id, pick.id, "changes daily")
        let free = manifest.items.filter { $0.day <= day && !WallpaperRules.isLocked($0, isPro: false, todays: pick) }
        XCTAssertEqual(Set(free.map(\.id)), ["free", pick.id])
        XCTAssertEqual(WallpaperDay("2001-01-01")?.dayNumber, 11_323, "31 years including 8 leap days")
    }

    func testProUserSeesNothingLocked() throws {
        let manifest = try WallpaperFixtures.parse([
            WallpaperFixtures.item("free", pro: false), WallpaperFixtures.item("pro", pro: true),
            WallpaperFixtures.item("pro2", pro: true),
        ])
        let todays = WallpaperRules.todays(manifest.items, on: today)
        for item in manifest.items { XCTAssertFalse(WallpaperRules.isLocked(item, isPro: true, todays: todays)) }
        let locked = manifest.items.filter { WallpaperRules.isLocked($0, isPro: false, todays: todays) }
        XCTAssertEqual(locked.count, 1, "of two Pro items, one is today's")
    }

    func testDayMathsIsGregorianWhateverTheUserCalendar() throws {
        let instant = Date(timeIntervalSince1970: 1_796_083_200 + 12 * 3600) // 2026-12-01 12:00 UTC
        for identifier in [Calendar.Identifier.buddhist, .japanese] {
            var calendar = Calendar(identifier: identifier)
            calendar.timeZone = TimeZone(identifier: "UTC")!
            XCTAssertNotEqual(calendar.component(.year, from: instant), 2026, "\(identifier) years differ")
        }
        var gregorian = WallpaperDay.localCalendar
        XCTAssertEqual(gregorian.identifier, .gregorian)
        gregorian.timeZone = TimeZone(identifier: "UTC")!
        XCTAssertEqual(WallpaperDay(date: instant, calendar: gregorian).text, "2026-12-01")
        // The default ignores the user's calendar: whatever it is, the day stays Gregorian.
        let local = WallpaperDay(date: instant)
        XCTAssertEqual(local.year, 2026)
    }

    func testServerDateOverridesAClockMovedByMoreThanADay() throws {
        let server = try XCTUnwrap(WallpaperClock.parseHTTPDate("Tue, 01 Dec 2026 12:00:00 GMT"))
        XCTAssertEqual(server, Date(timeIntervalSince1970: 1_796_083_200 + 12 * 3600))
        XCTAssertNil(WallpaperClock.parseHTTPDate("yesterday"))
        let anchor = WallpaperServerTime(serverDate: server, uptime: 1_000)
        let honest = server.addingTimeInterval(3_600 + 120)
        XCTAssertEqual(WallpaperClock.effectiveDate(device: honest, server: anchor, uptime: 4_600), honest)
        let moved = server.addingTimeInterval(9 * 24 * 3_600)
        XCTAssertEqual(WallpaperClock.effectiveDate(device: moved, server: anchor, uptime: 4_600), server.addingTimeInterval(3_600))
        XCTAssertEqual(WallpaperClock.effectiveDate(device: moved, server: nil, uptime: 4_600), moved, "no server date: device")
    }

    @MainActor func testStoreUsesServerDayWhenTheClockWasMoved() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "clock-\(UUID().uuidString)"))
        let server = Date(timeIntervalSince1970: 1_796_083_200 + 12 * 3600)
        let store = WallpaperStore(provider: nil, saver: RecordingPhotoSaver(), defaults: defaults,
                                   now: { server.addingTimeInterval(30 * 24 * 3600) }, uptime: { 50 })
        store.install(try WallpaperFixtures.parse([WallpaperFixtures.item("x", date: "2026-12-20")]),
                      serverTime: WallpaperServerTime(serverDate: server, uptime: 40))
        XCTAssertTrue(store.visibleItems.isEmpty, "a drop dated 2026-12-20 stays hidden on 2026-12-01")
    }

    // MARK: Filtering

    func testCategoryChipsShowOnlyKnownCategoriesWithItems() throws {
        let manifest = try WallpaperFixtures.parse([
            WallpaperFixtures.item("a", category: "ocean"), WallpaperFixtures.item("b", category: "space"),
            WallpaperFixtures.item("c", category: "dinosaurs"),
        ], extra: ["categories": [["id": "space"], ["id": "ocean"], ["id": "dinosaurs"], ["id": "neon"]]])
        let visible = WallpaperRules.visible(manifest.items, on: today)
        XCTAssertEqual(WallpaperRules.filters(categories: manifest.categories, visible: visible, favorites: []),
                       [.all, .category("space"), .category("ocean")])
        XCTAssertEqual(WallpaperRules.filters(categories: manifest.categories, visible: visible, favorites: ["a"]).prefix(2),
                       [.all, .favorites])
        XCTAssertEqual(WallpaperRules.apply(.all, color: nil, to: visible, favorites: []).count, 3,
                       "Unknown categories still appear under All")
        XCTAssertEqual(WallpaperRules.apply(.category("ocean"), color: nil, to: visible, favorites: []).map(\.id), ["a"])
        XCTAssertEqual(WallpaperRules.apply(.favorites, color: nil, to: visible, favorites: ["c"]).map(\.id), ["c"])
    }

    func testColourBucketsAndFilter() throws {
        XCTAssertEqual(WallpaperColor.bucket(forHex: "#101828"), .dark)
        XCTAssertEqual(WallpaperColor.bucket(forHex: "#F4F4F0"), .light)
        XCTAssertEqual(WallpaperColor.bucket(forHex: "#777777"), .dark)
        XCTAssertEqual(WallpaperColor.bucket(forHex: "#E53935"), .red)
        XCTAssertEqual(WallpaperColor.bucket(forHex: "#FB8C00"), .orange)
        XCTAssertEqual(WallpaperColor.bucket(forHex: "#FDD835"), .yellow)
        XCTAssertEqual(WallpaperColor.bucket(forHex: "#43A047"), .green)
        XCTAssertEqual(WallpaperColor.bucket(forHex: "#00ACC1"), .teal)
        XCTAssertEqual(WallpaperColor.bucket(forHex: "#1E88E5"), .blue)
        XCTAssertEqual(WallpaperColor.bucket(forHex: "#8E24AA"), .purple)
        XCTAssertEqual(WallpaperColor.bucket(forHex: "#EC407A"), .pink)
        XCTAssertNil(WallpaperColor.bucket(forHex: nil))
        XCTAssertNil(WallpaperColor.bucket(forHex: "#12345"))
        let manifest = try WallpaperFixtures.parse([
            WallpaperFixtures.item("blue", color: "#1E88E5"), WallpaperFixtures.item("red", category: "cars", color: "#E53935"),
            WallpaperFixtures.item("blue2", category: "cars", color: "#1565C0"),
        ])
        XCTAssertEqual(WallpaperRules.colors(in: manifest.items), [.red, .blue])
        XCTAssertEqual(WallpaperRules.apply(.category("cars"), color: .blue, to: manifest.items, favorites: []).map(\.id), ["blue2"])
    }

    // MARK: Cache eviction

    func testEvictionRemovesLeastRecentlyUsedUntilUnderCap() {
        let base = Date(timeIntervalSince1970: 0)
        let files = [
            CachedFileInfo(name: "a", bytes: 40, lastAccess: base.addingTimeInterval(3)),
            CachedFileInfo(name: "b", bytes: 40, lastAccess: base.addingTimeInterval(1)),
            CachedFileInfo(name: "c", bytes: 40, lastAccess: base.addingTimeInterval(2)),
            CachedFileInfo(name: "new", bytes: 40, lastAccess: base),
        ]
        XCTAssertEqual(WallpaperCacheRules.evictions(files, capacity: 200), [])
        XCTAssertEqual(WallpaperCacheRules.evictions(files, capacity: 80, protected: ["new"]), ["b", "c"])
        XCTAssertEqual(WallpaperCacheRules.evictions(files, capacity: 0, protected: ["new"]), ["b", "c", "a"])
    }

    func testImageCacheStoresOnceAndEvictsOverCap() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "wl-cache-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let loader = FixtureWallpaperLoader()
        let urls = (0..<3).map { URL(string: "https://screenmotion-dev.web.app/wallpapers/v1/t/\($0).png")! }
        let png = try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 40, height: 80)).image { context in
            UIColor.systemTeal.setFill(); context.fill(CGRect(x: 0, y: 0, width: 40, height: 80))
        }.pngData())
        for url in urls { loader.responses[url] = (png, "image/png") }
        loader.responses[URL(string: "https://screenmotion-dev.web.app/wallpapers/v1/t/bad.png")!] = (Data("nope".utf8), "image/png")
        let cache = WallpaperImageCache(directory: folder, loader: loader, capacities: [.thumbnail: png.count * 2])
        let first = await cache.file(for: urls[0], kind: .thumbnail)
        XCTAssertNotNil(first)
        _ = await cache.file(for: urls[0], kind: .thumbnail)
        XCTAssertEqual(loader.requests.count, 1, "A cached file is not downloaded again")
        _ = await cache.file(for: urls[1], kind: .thumbnail)
        try await Task.sleep(for: .milliseconds(1100)) // modification dates have one-second resolution on some volumes
        _ = await cache.file(for: urls[1], kind: .thumbnail)
        _ = await cache.file(for: urls[2], kind: .thumbnail)
        let remaining = try FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "thumbnail").path)
        XCTAssertEqual(remaining.count, 2)
        XCTAssertFalse(remaining.contains(WallpaperImageCache.fileName(for: urls[0])), "The least recently used file goes")
        let bad = await cache.file(for: URL(string: "https://screenmotion-dev.web.app/wallpapers/v1/t/bad.png")!, kind: .thumbnail)
        XCTAssertNil(bad, "Bytes that are not an image are never cached")
        let image = await cache.image(for: urls[2], kind: .thumbnail, maxPixel: 20)
        XCTAssertEqual(image.map { max($0.size.width, $0.size.height) }, 20)
    }

    // MARK: Store: offline, empty, favourites

    @MainActor func testStoreFallsBackToLastGoodCopyOffline() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "wl-manifest-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let loader = FixtureWallpaperLoader()
        loader.responses[WallpaperFixtures.manifestURL] = (WallpaperFixtures.data(items: [WallpaperFixtures.item("w1")]), "application/json")
        let cacheURL = folder.appending(path: "manifest.json")
        let online = WallpaperManifestClient(manifestURL: WallpaperFixtures.manifestURL, loader: loader, cacheURL: cacheURL)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "wl-\(UUID().uuidString)"))
        let clock = { Date(timeIntervalSince1970: 1_796_100_000) }
        let first = WallpaperStore(provider: online, saver: RecordingPhotoSaver(), defaults: defaults, now: clock)
        await first.refresh()
        XCTAssertEqual(first.phase, .loaded)
        XCTAssertFalse(first.isOffline)

        let offline = WallpaperManifestClient(manifestURL: WallpaperFixtures.manifestURL, loader: FixtureWallpaperLoader(), cacheURL: cacheURL)
        let second = WallpaperStore(provider: offline, saver: RecordingPhotoSaver(), defaults: defaults, now: clock)
        await second.refresh()
        XCTAssertEqual(second.phase, .loaded)
        XCTAssertTrue(second.isOffline)
        XCTAssertEqual(second.visibleItems.map(\.id), ["w1"])
        XCTAssertEqual(second.livePhotoRecipe, "compat-a")
        XCTAssertFalse(second.features.island)

        let empty = WallpaperManifestClient(manifestURL: WallpaperFixtures.manifestURL, loader: FixtureWallpaperLoader(),
                                            cacheURL: folder.appending(path: "none.json"))
        let third = WallpaperStore(provider: empty, saver: RecordingPhotoSaver(), defaults: defaults, now: clock)
        await third.refresh()
        XCTAssertEqual(third.phase, .failed)
        XCTAssertTrue(third.features.aiStudio, "With no manifest every feature stays on")
        XCTAssertEqual(third.livePhotoRecipe, WallpaperManifest.defaultRecipe)
    }

    @MainActor func testManifestWithNothingVisibleIsEmptyAndFavouritesPersist() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "wl-\(UUID().uuidString)"))
        let store = WallpaperStore(provider: nil, saver: RecordingPhotoSaver(), defaults: defaults,
                                   now: { Date(timeIntervalSince1970: 1_796_100_000) })
        store.install(try WallpaperFixtures.parse([WallpaperFixtures.item("later", date: "2027-01-01")]))
        XCTAssertEqual(store.phase, .empty)
        store.toggleFavorite("later")
        XCTAssertEqual(WallpaperStore(provider: nil, defaults: defaults).favorites, ["later"])
        store.toggleFavorite("later")
        XCTAssertTrue(WallpaperStore(provider: nil, defaults: defaults).favorites.isEmpty)
    }
}
