import Foundation
import ImageIO
import UIKit

enum WallpaperImageKind: String, Sendable {
    case thumbnail, full

    var maximumBytes: Int { self == .thumbnail ? 4_000_000 : 30_000_000 }
    /// Disk budget per kind; the least recently opened files go first.
    var capacity: Int { self == .thumbnail ? 120_000_000 : 400_000_000 }

    static let acceptedMIMETypes: Set<String> = ["image/jpeg", "image/png", "image/heic", "image/heif", "image/webp"]
}

/// Thumbnails and full images on disk with a size cap, decoded and downsampled off the main thread.
actor WallpaperImageCache {
    static let shared = WallpaperImageCache(directory: URL.cachesDirectory.appending(path: "wallpapers/images",
                                                                                     directoryHint: .isDirectory))

    private let directory: URL
    private let loader: any WallpaperDataLoading
    private let capacities: [WallpaperImageKind: Int]
    private var inFlight: [URL: Task<URL?, Never>] = [:]

    init(directory: URL, loader: any WallpaperDataLoading = URLSessionWallpaperLoader(),
         capacities: [WallpaperImageKind: Int] = [:]) {
        self.directory = directory
        self.loader = loader
        self.capacities = capacities
    }

    /// The cached file for `source`, downloading it once if needed. Nil when the download fails or is not an image.
    func file(for source: URL, kind: WallpaperImageKind) async -> URL? {
        let folder = directory.appending(path: kind.rawValue, directoryHint: .isDirectory)
        let destination = folder.appending(path: Self.fileName(for: source))
        if FileManager.default.fileExists(atPath: destination.path) {
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: destination.path)
            return destination
        }
        if let task = inFlight[source] { return await task.value }
        let loader = loader
        let capacity = capacities[kind] ?? kind.capacity
        let task = Task<URL?, Never> {
            guard let (data, mime) = try? await loader.data(from: source),
                  data.count <= kind.maximumBytes,
                  mime.map({ WallpaperImageKind.acceptedMIMETypes.contains($0.lowercased()) }) ?? true,
                  CGImageSourceCreateWithData(data as CFData, nil).map({ CGImageSourceGetCount($0) > 0 }) == true
            else { return nil }
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                var mutableFolder = folder
                try? mutableFolder.setResourceValues(values)
                try data.write(to: destination, options: .atomic)
            } catch {
                return nil
            }
            Self.evict(in: folder, capacity: capacity, keeping: destination.lastPathComponent)
            return destination
        }
        inFlight[source] = task
        let result = await task.value
        inFlight[source] = nil
        return result
    }

    /// A decoded image no larger than `maxPixel` on its long side, ready to draw.
    func image(for source: URL, kind: WallpaperImageKind, maxPixel: CGFloat) async -> UIImage? {
        guard let file = await file(for: source, kind: kind) else { return nil }
        return Self.downsample(file, maxPixel: maxPixel)
    }

    nonisolated static func downsample(_ file: URL, maxPixel: CGFloat) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(file as CFURL, sourceOptions) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, maxPixel),
        ] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return UIImage(cgImage: image)
    }

    /// Stable, path-safe name: FNV-1a of the full URL plus its extension.
    nonisolated static func fileName(for url: URL) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in url.absoluteString.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        let ext = url.pathExtension.lowercased().filter { $0.isLetter || $0.isNumber }.prefix(5)
        return String(hash, radix: 16) + (ext.isEmpty ? "" : ".\(ext)")
    }

    nonisolated static func evict(in folder: URL, capacity: Int, keeping: String) {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
        guard let urls = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys) else { return }
        let files = urls.compactMap { url -> CachedFileInfo? in
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { return nil }
            return CachedFileInfo(name: url.lastPathComponent, bytes: values.fileSize ?? 0,
                                  lastAccess: values.contentModificationDate ?? .distantPast)
        }
        for name in WallpaperCacheRules.evictions(files, capacity: capacity, protected: [keeping]) {
            try? FileManager.default.removeItem(at: folder.appending(path: name))
        }
    }
}
