import SwiftUI

extension Color {
    /// The manifest's dominant colour, or the app surface when it has none.
    init(wallpaperHex hex: String?) {
        if let hex, let rgb = WallpaperColor.rgb(hex) {
            self.init(red: rgb.red, green: rgb.green, blue: rgb.blue)
        } else {
            self = Design.surface
        }
    }
}

/// A cached, downsampled wallpaper image over its dominant colour while it loads.
struct WallpaperImageView: View {
    let item: WallpaperItem
    var kind: WallpaperImageKind = .thumbnail
    /// Long-side pixel budget for decoding; the grid asks for far less than a full image (3876 px tall).
    var maxPixel: CGFloat = 640
    let store: WallpaperStore
    @State private var image: UIImage?

    var body: some View {
        Color(wallpaperHex: item.color)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                        .transition(.opacity)
                }
            }
            .clipped()
            .task(id: "\(item.id)-\(kind.rawValue)") {
                let source = kind == .thumbnail ? item.thumb : item.full
                let loaded = await store.images.image(for: source, kind: kind, maxPixel: maxPixel)
                guard !Task.isCancelled else { return }
                image = loaded
            }
            .accessibilityHidden(true)
    }
}

/// Small round badge drawn on grid cells.
struct WallpaperBadge: View {
    let symbol: String
    var body: some View {
        Image(systemName: symbol).font(.caption.weight(.semibold)).foregroundStyle(.white)
            .frame(width: 28, height: 28).background(.black.opacity(0.55), in: Circle())
    }
}
