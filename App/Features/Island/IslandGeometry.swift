import CoreGraphics
import Foundation

/// One iPhone screen class that has a Dynamic Island. Sources and caveats: `docs/qa/dynamic-island-geometry.md`.
struct IslandDevice: Equatable, Sendable {
    /// Stable key for remembered nudges, e.g. "1206x2622".
    let id: String
    /// Marketing names that share this screen, for the QA doc and logs only.
    let models: [String]
    /// Native portrait pixels, which do not change with Display Zoom.
    let pixelWidth: Int
    let pixelHeight: Int
    let scale: CGFloat
    /// Island frame in portrait points (pixels / scale), top-left origin.
    let island: CGRect
    /// True when no public measurement exists yet and the frame is derived from the safe area.
    let estimated: Bool
    /// Portrait top safe-area inset in points (status bar plus margin).
    let topSafeArea: CGFloat

    /// Where the Lock Screen puts the date and the clock. Accessories must stay out of it so the time stays readable.
    /// Estimate: the date line starts just under the status bar, so the area begins `keepOutMargin` below the top
    /// safe area and runs the full width for 170 pt, which covers the date and the tallest standard clock.
    var lockScreenKeepOut: CGRect {
        CGRect(x: 0, y: topSafeArea + IslandGeometry.keepOutMargin, width: pointSize.width, height: 170)
    }

    var pointSize: CGSize { CGSize(width: CGFloat(pixelWidth) / scale, height: CGFloat(pixelHeight) / scale) }
    var pixelSize: CGSize { CGSize(width: pixelWidth, height: pixelHeight) }
    /// The island in pixels of the saved wallpaper.
    var islandPixels: CGRect {
        CGRect(x: island.minX * scale, y: island.minY * scale, width: island.width * scale, height: island.height * scale)
    }
}

/// The user's fine adjustment, in points and as a size factor, applied around the island's centre.
struct IslandNudge: Codable, Equatable, Sendable {
    var dx: CGFloat = 0
    var dy: CGFloat = 0
    var size: CGFloat = 1

    static let offsetRange: ClosedRange<CGFloat> = -8...8
    static let sizeRange: ClosedRange<CGFloat> = 0.9...1.1
    static let zero = IslandNudge()

    /// Keeps stored or slider values inside the ranges, so a bad value can never push the art off the island.
    func clamped() -> IslandNudge {
        func clamp(_ value: CGFloat, _ range: ClosedRange<CGFloat>) -> CGFloat {
            guard value.isFinite else { return range.contains(0) ? 0 : 1 }
            return min(max(value, range.lowerBound), range.upperBound)
        }
        return IslandNudge(dx: clamp(dx, Self.offsetRange), dy: clamp(dy, Self.offsetRange), size: clamp(size, Self.sizeRange))
    }

    func apply(to frame: CGRect) -> CGRect {
        let value = clamped()
        let width = frame.width * value.size
        let height = frame.height * value.size
        return CGRect(x: frame.midX - width / 2 + value.dx, y: frame.midY - height / 2 + value.dy, width: width, height: height)
    }
}

enum IslandGeometry {
    /// The two published island shapes: 14 Pro era (126 x 37.33 pt, 11.33 pt from the top) and 16 Pro era
    /// thinner bezels (125 x 37 pt, 14 pt from the top). The Air is estimated from its larger 68 pt safe area.
    static let devices: [IslandDevice] = [
        make(models: ["iPhone 14 Pro", "iPhone 15", "iPhone 15 Pro", "iPhone 16"], 1179, 2556,
             width: 126, height: 37.33, top: 11.33, safeArea: 59),
        make(models: ["iPhone 14 Pro Max", "iPhone 15 Plus", "iPhone 15 Pro Max", "iPhone 16 Plus"], 1290, 2796,
             width: 126, height: 37.33, top: 11.33, safeArea: 59),
        make(models: ["iPhone 16 Pro", "iPhone 17", "iPhone 17 Pro"], 1206, 2622,
             width: 125, height: 37, top: 14, safeArea: 62),
        make(models: ["iPhone 16 Pro Max", "iPhone 17 Pro Max"], 1320, 2868,
             width: 125, height: 37, top: 14, safeArea: 62),
        make(models: ["iPhone Air"], 1260, 2736, width: 125, height: 37, top: 17, safeArea: 68, estimated: true),
    ]

    /// Island phones have a top safe area of 59 pt or more; notch phones 44-50, home-button phones and iPads 20-24.
    static let minimumTopSafeArea: CGFloat = 44
    /// Gap between the top safe-area inset and the first pixel of the date line. Not published by Apple; see the QA doc.
    static let keepOutMargin: CGFloat = 8

    /// The island class for a screen, or nil when the screen has no Dynamic Island and the feature is hidden.
    /// - Parameters:
    ///   - nativePixels: `UIScreen.nativeBounds.size`, in either orientation.
    ///   - topSafeArea: the window's top safe-area inset in portrait, when known, as a sanity check.
    static func device(nativePixels: CGSize, topSafeArea: CGFloat? = nil) -> IslandDevice? {
        let width = Int(min(nativePixels.width, nativePixels.height).rounded())
        let height = Int(max(nativePixels.width, nativePixels.height).rounded())
        if let topSafeArea, topSafeArea < minimumTopSafeArea { return nil }
        return devices.first { $0.pixelWidth == width && $0.pixelHeight == height }
    }

    /// The island frame in points for a screen, or nil for devices without an island.
    static func islandFrame(nativePixels: CGSize, topSafeArea: CGFloat? = nil) -> CGRect? {
        device(nativePixels: nativePixels, topSafeArea: topSafeArea)?.island
    }

    private static func make(models: [String], _ pixelWidth: Int, _ pixelHeight: Int, width: CGFloat, height: CGFloat,
                             top: CGFloat, safeArea: CGFloat, estimated: Bool = false) -> IslandDevice {
        let scale: CGFloat = 3
        let screenWidth = CGFloat(pixelWidth) / scale
        return IslandDevice(id: "\(pixelWidth)x\(pixelHeight)", models: models, pixelWidth: pixelWidth, pixelHeight: pixelHeight,
                            scale: scale, island: CGRect(x: (screenWidth - width) / 2, y: top, width: width, height: height),
                            estimated: estimated, topSafeArea: safeArea)
    }
}
