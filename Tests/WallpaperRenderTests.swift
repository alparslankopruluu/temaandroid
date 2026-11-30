import SwiftUI
import XCTest
@testable import ScreenMotion

/// Design evidence: renders the library and the detail view with a fixture manifest and locally drawn
/// images to PNG files. Output folder: `TEST_RUNNER_WALLPAPER_RENDER_DIR` (passed to xcodebuild), else tmp.
@MainActor final class WallpaperRenderTests: XCTestCase {
    private static let palette: [(id: String, category: String, hex: String, pro: Bool, date: String, depth: Bool)] = [
        ("w0001", "space", "#2A1B5C", true, "2026-12-01", false),
        ("w0002", "ocean", "#0E6BA8", false, "2026-11-30", true),
        ("w0003", "nature", "#2E7D32", true, "2026-11-29", false),
        ("w0004", "neon", "#D81B87", true, "2026-11-28", true),
        ("w0005", "city", "#F57C00", false, "2026-11-27", false),
        ("w0006", "minimal", "#ECEAE4", true, "2026-11-26", false),
        ("w0007", "abstract", "#7B3FE4", true, "2026-11-25", true),
        ("w0008", "cars", "#C62828", false, "2026-11-24", false),
        ("w0009", "animals", "#F9C80E", true, "2026-11-23", false),
        ("w0010", "anime", "#00ACC1", true, "2026-11-22", true),
        ("w0011", "space", "#0B0F1A", false, "2026-11-21", false),
        ("w0012", "ocean", "#1565C0", true, "2026-11-20", false),
        ("w0013", "nature", "#558B2F", true, "2026-12-03", false),
    ]

    private var outputDirectory: URL {
        let configured = ProcessInfo.processInfo.environment["WALLPAPER_RENDER_DIR"]
        let url = configured.map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appending(path: "wallpaper-renders")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func testRenderLibraryAndDetail() async throws {
        let store = try makeStore()
        let purchases = PurchasesService()
        let items = store.visibleItems
        XCTAssertEqual(items.count, 12, "The item dated in the future stays hidden")
        let today = try XCTUnwrap(store.todaysItem)
        let locked = try XCTUnwrap(items.first { store.isLocked($0, isPro: false) })
        let free = try XCTUnwrap(items.first { !$0.isPro })
        store.toggleFavorite(free.id)

        try await render(WallpaperLibraryView(store: store), purchases: purchases, name: "wallpapers-library.png")
        try await render(WallpaperLibraryView(store: store), purchases: purchases, name: "wallpapers-library-tall.png",
                         height: 2200)
        try await render(WallpaperDetailView(item: locked, store: store), purchases: purchases, name: "wallpapers-detail-locked.png")
        try await render(WallpaperDetailView(item: free, store: store, initialSaveState: .saved), purchases: purchases,
                         name: "wallpapers-detail-saved.png")
        try await render(WallpaperDetailView(item: today, store: store), purchases: purchases, name: "wallpapers-detail-today.png")

        let emptyStore = WallpaperStore(provider: nil, images: store.images, saver: RecordingPhotoSaver(),
                                        defaults: try XCTUnwrap(UserDefaults(suiteName: "wl-render-empty-\(UUID().uuidString)")))
        await emptyStore.refresh()
        try await render(WallpaperLibraryView(store: emptyStore), purchases: purchases, name: "wallpapers-empty.png")
    }

    private func makeStore() throws -> WallpaperStore {
        let loader = FixtureWallpaperLoader()
        let base = WallpaperFixtures.manifestURL.deletingLastPathComponent()
        var entries: [Any] = []
        for entry in Self.palette {
            var item = WallpaperFixtures.item(entry.id, category: entry.category, date: entry.date, pro: entry.pro,
                                              color: entry.hex, collections: entry.depth ? ["depth"] : [])
            item["full"] = "f/\(entry.id).jpg"
            entries.append(item)
            let thumb = try XCTUnwrap(Self.artwork(hex: entry.hex, seed: entries.count, size: CGSize(width: 270, height: 585)))
            let full = try XCTUnwrap(Self.artwork(hex: entry.hex, seed: entries.count, size: CGSize(width: 1080, height: 2340)))
            loader.responses[base.appending(path: "t/\(entry.id).jpg")] = (thumb, "image/jpeg")
            loader.responses[base.appending(path: "f/\(entry.id).jpg")] = (full, "image/jpeg")
        }
        let manifest = try WallpaperFixtures.parse(entries)
        let folder = FileManager.default.temporaryDirectory.appending(path: "wl-render-\(UUID().uuidString)")
        let images = WallpaperImageCache(directory: folder, loader: loader)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "wl-render-\(UUID().uuidString)"))
        var calendar = Calendar.current
        calendar.timeZone = .current
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 9, minute: 41)) ?? .now
        let store = WallpaperStore(provider: nil, images: images, saver: RecordingPhotoSaver(), defaults: defaults,
                                   now: { now })
        store.install(manifest)
        return store
    }

    /// An original abstract still: a vertical gradient from the dominant colour with soft orbs and a horizon.
    private static func artwork(hex: String, seed: Int, size: CGSize) -> Data? {
        guard let rgb = WallpaperColor.rgb(hex) else { return nil }
        let base = UIColor(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
        let dark = UIColor(red: rgb.red * 0.18, green: rgb.green * 0.18, blue: rgb.blue * 0.22, alpha: 1)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let colors = [base.cgColor, dark.cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width * 0.3, y: size.height), options: [])
            }
            var generator = SeededGenerator(seed: UInt64(seed))
            for index in 0..<7 {
                let radius = size.width * CGFloat.random(in: 0.08...0.42, using: &generator)
                let center = CGPoint(x: size.width * CGFloat.random(in: 0...1, using: &generator),
                                     y: size.height * CGFloat.random(in: 0.25...0.95, using: &generator))
                UIColor.white.withAlphaComponent(index.isMultiple(of: 2) ? 0.10 : 0.18).setFill()
                cg.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            }
            dark.withAlphaComponent(0.85).setFill()
            let horizon = UIBezierPath()
            horizon.move(to: CGPoint(x: 0, y: size.height * 0.78))
            horizon.addCurve(to: CGPoint(x: size.width, y: size.height * 0.72),
                             controlPoint1: CGPoint(x: size.width * 0.35, y: size.height * 0.66),
                             controlPoint2: CGPoint(x: size.width * 0.65, y: size.height * 0.84))
            horizon.addLine(to: CGPoint(x: size.width, y: size.height))
            horizon.addLine(to: CGPoint(x: 0, y: size.height))
            horizon.fill()
        }
        return image.jpegData(compressionQuality: 0.85)
    }

    private func render<V: View>(_ view: V, purchases: PurchasesService, name: String, height: CGFloat? = nil) async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let bounds = scene.screen.bounds
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: bounds.width, height: height ?? bounds.height)
        let controller = UIHostingController(rootView: view.environment(purchases).preferredColorScheme(.dark).tint(Design.accent))
        controller.overrideUserInterfaceStyle = .dark
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }
        // Long enough for the cache to "download" fixtures, decode them and fade them in.
        for _ in 0..<30 { try await Task.sleep(for: .milliseconds(100)) }
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let file = outputDirectory.appending(path: name)
        try XCTUnwrap(image.pngData()).write(to: file)
        add(XCTAttachment(image: image))
    }
}

/// Deterministic randomness so fixture art is identical on every run.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state ^ (state >> 33)
    }
}
