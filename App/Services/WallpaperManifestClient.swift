import Foundation

/// Raw bytes from the network, behind a protocol so tests and renders run without it.
protocol WallpaperDataLoading: Sendable {
    /// Returns the body and its MIME type, or throws on transport or non-2xx status.
    func data(from url: URL) async throws -> (Data, String?)
    /// Same, plus the response's `Date` header when the transport has one.
    func dataAndServerDate(from url: URL) async throws -> (Data, String?, Date?)
}

extension WallpaperDataLoading {
    func dataAndServerDate(from url: URL) async throws -> (Data, String?, Date?) {
        let (data, mime) = try await data(from: url)
        return (data, mime, nil)
    }
}

/// The server's idea of now, captured at fetch time with the device's monotonic uptime.
struct WallpaperServerTime: Equatable, Sendable {
    let serverDate: Date
    let uptime: TimeInterval
}

/// "Today" for the library when the device clock may have been moved to reach other days' drops.
enum WallpaperClock {
    static let tolerance: TimeInterval = 24 * 60 * 60

    /// The device clock, unless it differs from the server's (date header plus elapsed uptime) by more
    /// than a day; then the server-derived time.
    static func effectiveDate(device: Date, server: WallpaperServerTime?, uptime: TimeInterval) -> Date {
        guard let server, uptime >= server.uptime else { return device }
        let estimated = server.serverDate.addingTimeInterval(uptime - server.uptime)
        return abs(device.timeIntervalSince(estimated)) > tolerance ? estimated : device
    }

    /// RFC 9110 IMF-fixdate, for example `Tue, 01 Dec 2026 09:41:00 GMT`.
    static func parseHTTPDate(_ value: String?) -> Date? {
        guard let value else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter.date(from: value.trimmingCharacters(in: .whitespaces))
    }
}

struct URLSessionWallpaperLoader: WallpaperDataLoading {
    var session: URLSession = .shared
    var timeout: TimeInterval = 20

    func data(from url: URL) async throws -> (Data, String?) {
        let (data, mime, _) = try await dataAndServerDate(from: url)
        return (data, mime)
    }

    func dataAndServerDate(from url: URL) async throws -> (Data, String?, Date?) {
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return (data, http.mimeType, WallpaperClock.parseHTTPDate(http.value(forHTTPHeaderField: "Date")))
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
    /// The server time seen with the last successful fetch, if the response had a `Date` header.
    func lastServerTime() async -> WallpaperServerTime?
}

extension WallpaperManifestProviding {
    func lastServerTime() async -> WallpaperServerTime? { nil }
}

/// Fetches the manifest, keeps the raw bytes of the last good one on disk and re-parses them on launch.
actor WallpaperManifestClient: WallpaperManifestProviding {
    private let manifestURL: URL
    private let loader: any WallpaperDataLoading
    private let cacheURL: URL
    private var serverTime: WallpaperServerTime?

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
        let (data, _, serverDate) = try await loader.dataAndServerDate(from: manifestURL)
        if let serverDate { serverTime = WallpaperServerTime(serverDate: serverDate, uptime: ProcessInfo.processInfo.systemUptime) }
        let manifest = try WallpaperManifestParser.parse(data, manifestURL: manifestURL)
        try? FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: cacheURL, options: .atomic)
        return manifest
    }

    func lastServerTime() async -> WallpaperServerTime? { serverTime }
}
