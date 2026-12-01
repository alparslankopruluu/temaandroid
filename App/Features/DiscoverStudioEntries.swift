import SwiftUI

/// Discover's compact doors into the 1.0.5 studios: today's free wallpaper and one row of tiles.
/// Sits under the hero so the hero keeps the first screen; hidden parts take no space.
struct DiscoverStudioEntries: View {
    let store: WallpaperStore
    /// Nil while the manifest has not loaded or has nothing dated today: the card is hidden.
    let today: WallpaperItem?
    let showsAIStudio: Bool
    let showsIsland: Bool
    var onToday: (WallpaperItem) -> Void
    var onLibrary: () -> Void
    var onAIStudio: () -> Void
    var onIsland: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let today { todayCard(today) }
            tiles
        }
    }

    private func todayCard(_ item: WallpaperItem) -> some View {
        Button { onToday(item) } label: {
            HStack(spacing: 14) {
                Color.clear
                    .frame(width: 36, height: 78)
                    .overlay { WallpaperImageView(item: item, store: store) }
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(.white.opacity(0.12)))
                VStack(alignment: .leading, spacing: 8) {
                    Text("wall.today").font(.headline).multilineTextAlignment(.leading)
                    Text("wall.today.free").font(.caption.bold()).foregroundStyle(.black)
                        .padding(.horizontal, 10).padding(.vertical, 4).background(Design.accent, in: Capsule())
                }
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.right").font(.headline).foregroundStyle(Design.muted)
            }
            .padding(12)
            .background(Design.surface, in: RoundedRectangle(cornerRadius: 22))
            .contentShape(RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: L("wall.today") + ", " + L("wall.today.free")))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("discover.today")
    }

    private var tiles: some View {
        // Side by side normally; stacked at accessibility text sizes so titles never truncate.
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            tile("discover.tile.wallpapers", symbol: "photo.stack", identifier: "discover.wallpapers", action: onLibrary)
            if showsAIStudio { tile("ai.title", symbol: "wand.and.stars", identifier: "discover.aiStudio", action: onAIStudio) }
            if showsIsland { tile("discover.tile.island", symbol: "capsule.portrait", identifier: "discover.island", action: onIsland) }
        }
        // Every tile takes the height of the tallest title.
        .fixedSize(horizontal: false, vertical: true)
    }

    private func tile(_ title: String, symbol: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol).font(.title3).foregroundStyle(Design.accent).accessibilityHidden(true)
                Text(LocalizedStringKey(title)).font(.subheadline.weight(.semibold))
                    .lineLimit(2).minimumScaleFactor(0.85).multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 64, maxHeight: .infinity, alignment: .topLeading)
            .padding(12)
            .background(Design.surface, in: RoundedRectangle(cornerRadius: 18))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}
