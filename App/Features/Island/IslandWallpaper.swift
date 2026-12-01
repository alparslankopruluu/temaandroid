import Photos
import SwiftUI
import UIKit

/// What the art is drawn on: the image the composer was opened with, a photo the user picked, a built-in gradient or true black.
enum IslandBase: Equatable, Identifiable {
    case image(UIImage)
    case gradient(IslandGradient)
    case black

    var id: String {
        switch self {
        case .image(let image): "image-\(ObjectIdentifier(image).hashValue)"
        case .gradient(let gradient): gradient.rawValue
        case .black: "black"
        }
    }
}

enum IslandGradient: String, CaseIterable, Identifiable, Sendable {
    case dusk, ocean, aurora, ember
    var id: String { rawValue }
    var titleKey: String { "island.base.\(rawValue)" }
    var colors: [Color] {
        switch self {
        case .dusk: [Color(red: 0.09, green: 0.05, blue: 0.22), Color(red: 0.36, green: 0.12, blue: 0.42), Color(red: 0.93, green: 0.45, blue: 0.36)]
        case .ocean: [Color(red: 0.01, green: 0.05, blue: 0.14), Color(red: 0.02, green: 0.22, blue: 0.38), Color(red: 0.1, green: 0.62, blue: 0.68)]
        case .aurora: [Color(red: 0.02, green: 0.06, blue: 0.08), Color(red: 0.05, green: 0.36, blue: 0.3), Color(red: 0.42, green: 0.22, blue: 0.6)]
        case .ember: [Color(red: 0.06, green: 0.02, blue: 0.02), Color(red: 0.36, green: 0.06, blue: 0.05), Color(red: 0.95, green: 0.42, blue: 0.12)]
        }
    }
}

/// The finished wallpaper at the device's point size: base plus accessory, no clock and no island pill.
struct IslandWallpaperCanvas: View {
    let base: IslandBase
    let accessory: IslandAccessory
    let palette: IslandPalette
    let island: CGRect
    let size: CGSize

    var body: some View {
        ZStack {
            baseLayer
            Canvas { context, _ in IslandArt.draw(accessory, palette: palette, island: island, in: &context) }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    @ViewBuilder private var baseLayer: some View {
        switch base {
        case .image(let image):
            Image(uiImage: image).resizable().scaledToFill().frame(width: size.width, height: size.height).clipped()
        case .gradient(let gradient):
            LinearGradient(colors: gradient.colors, startPoint: .top, endPoint: .bottom)
                .overlay(RadialGradient(colors: [.white.opacity(0.08), .clear], center: .init(x: 0.5, y: 0.08),
                                        startRadius: 0, endRadius: size.width * 0.9))
        case .black:
            Color.black
        }
    }
}

@MainActor enum IslandRenderer {
    /// Renders the still at the device's exact pixel size, ready for Photos.
    static func render(base: IslandBase, accessory: IslandAccessory, palette: IslandPalette, device: IslandDevice, nudge: IslandNudge) -> CGImage? {
        let canvas = IslandWallpaperCanvas(base: base, accessory: accessory, palette: palette,
                                           island: nudge.apply(to: device.island), size: device.pointSize)
        let renderer = ImageRenderer(content: canvas)
        renderer.proposedSize = ProposedViewSize(device.pointSize)
        renderer.scale = device.scale
        renderer.isOpaque = true
        return renderer.cgImage
    }
}

/// Saves a finished still to Photos. A protocol so the composer can be tested without the photo library.
protocol IslandPhotoSaving: Sendable {
    func save(_ image: CGImage) async throws
}

/// `ExportService` only writes theme frames and Live Photos, so stills from this module go through this small saver.
struct IslandPhotoLibrarySaver: IslandPhotoSaving {
    func save(_ image: CGImage) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw ExportFailure.permission }
        guard let data = UIImage(cgImage: image).pngData() else { throw ExportFailure.encoding }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
        }
    }
}

/// Remembers the user's nudge per screen class.
protocol IslandNudgeStoring {
    func nudge(for deviceID: String) -> IslandNudge
    func setNudge(_ nudge: IslandNudge, for deviceID: String)
}

struct IslandNudgeDefaultsStore: IslandNudgeStoring {
    var defaults: UserDefaults = .standard
    private func key(_ deviceID: String) -> String { "island.nudge.\(deviceID)" }

    func nudge(for deviceID: String) -> IslandNudge {
        guard let data = defaults.data(forKey: key(deviceID)),
              let value = try? JSONDecoder().decode(IslandNudge.self, from: data) else { return .zero }
        return value.clamped()
    }

    func setNudge(_ nudge: IslandNudge, for deviceID: String) {
        guard let data = try? JSONEncoder().encode(nudge.clamped()) else { return }
        defaults.set(data, forKey: key(deviceID))
    }
}
