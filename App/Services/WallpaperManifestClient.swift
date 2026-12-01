import Foundation

/// Raw bytes from the network, behind a protocol so tests and renders run without it.
protocol WallpaperDataLoading: Sendable {
    /// Returns the body and its MIME type, or throws on transport or non-2xx status.
    func data(from url: URL) async throws -> (Data, String?)
}

struct URLSessionWallpaperLoader: WallpaperDataLoading {
    var session: URLSession = .shared
    var timeout: TimeInterval = 20

    func data(from url: URL) async throws -> (Data, String?) {
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return (data, http.mimeType)
    }
}

/// Where a manifest came from: freshly fetched, or the last good copy on disk.
enum WallpaperManifestOrigin: Equatable, Sendable {
    case network
    case disk
}

struct WallpaperManifestSnapshot: Equatable, Sendable {
    let manifest: WallpaperManifest
    let origin: WallpaperManifestOrigin
}

protocol WallpaperManifestProviding: Sendable {
    /// The last good manifest on disk, if any.
    func cached() async -> WallpaperManifest?
    /// Fetches and parses the remote manifest and stores it as the last good copy.
    func fetch() async throws -> WallpaperManifest
}

/// Fetches the manifest, keeps the raw bytes of the last good one on disk and re-parses them on launch.
actor WallpaperManifestClient: WallpaperManifestProviding {
    private let manifestURL: URL
    private let loader: any WallpaperDataLoading
    private let cacheURL: URL

    init(manifestURL: URL, loader: any WallpaperDataLoading = URLSessionWallpaperLoader(), cacheURL: URL) {
        self.manifestURL = manifestURL
        self.loader = loader
        self.cacheURL = cacheURL
    }

    /// The live client for this build, from `WallpaperManifestURL` in Info.plist (the `WALLPAPER_MANIFEST_URL`
    /// build setting). The library is served by a Cloudflare Workers static-assets site, not the scene host.
    static func live(bundle: Bundle = .main) -> WallpaperManifestClient? {
        guard let configured = bundle.object(forInfoDictionaryKey: "WallpaperManifestURL") as? String,
              let url = WallpaperManifestParser.manifestURL(configured: configured) else { return nil }
        let cache = URL.cachesDirectory.appending(path: "wallpapers/manifest-v1.json")
        return WallpaperManifestClient(manifestURL: url, cacheURL: cache)
    }

    func cached() async -> WallpaperManifest? {
        guard let data = try? Data(contentsOf: cacheURL) else { return nil }
        return try? WallpaperManifestParser.parse(data, manifestURL: manifestURL)
    }

    func fetch() async throws -> WallpaperManifest {
        let (data, _) = try await loader.data(from: manifestURL)
        let manifest = try WallpaperManifestParser.parse(data, manifestURL: manifestURL)
        try? FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: cacheURL, options: .atomic)
        return manifest
    }
}
