import SwiftUI

/// Static 4K wallpaper library: Today, category chips, colour filter, the Depth row and the grid.
/// Works pushed on a NavigationStack or presented in a sheet; needs `PurchasesService` in the environment.
struct WallpaperLibraryView: View {
    let store: WallpaperStore
    /// Opens on this item when set (deep links, push, renders).
    var initialItem: WallpaperItem?
    @Environment(PurchasesService.self) private var purchases
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isPresented) private var isPresented
    @State private var filter: WallpaperFilter = .all
    @State private var color: WallpaperColor?
    @State private var selected: WallpaperItem?
    @State private var didOpenInitial = false

    init(store: WallpaperStore = .shared, initialItem: WallpaperItem? = nil) {
        self.store = store
        self.initialItem = initialItem
    }

    private var visible: [WallpaperItem] { store.visibleItems }
    private var filtered: [WallpaperItem] {
        WallpaperRules.apply(filter, color: color, to: visible, favorites: store.favorites)
    }
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                header
                if store.isOffline { offlineBanner }
                content
            }
            .padding(.horizontal, Design.padding).padding(.top, 10).padding(.bottom, 30)
        }
        .background(Design.background.ignoresSafeArea())
        .scrollIndicators(.hidden)
        .refreshable { await store.refresh() }
        .task {
            AppTelemetry.log(WallpaperEvent.libraryViewed)
            await store.refreshIfStale()
        }
        .onAppear {
            guard !didOpenInitial, let initialItem else { return }
            didOpenInitial = true
            selected = initialItem
        }
        .fullScreenCover(item: $selected) { item in
            WallpaperDetailView(item: item, store: store)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder private var content: some View {
        switch store.phase {
        case .idle, .loading:
            ProgressView().tint(Design.accent).frame(maxWidth: .infinity, minHeight: 300)
                .accessibilityLabel(Text("wall.loading"))
        case .failed:
            emptyState(symbol: "wifi.exclamationmark", title: "wall.empty.title", detail: "wall.empty.detail")
        case .empty:
            emptyState(symbol: "photo.on.rectangle.angled", title: "wall.none.title", detail: "wall.none.detail")
        default:
            library
        }
    }

    @ViewBuilder private var library: some View {
        if filter == .all, color == nil, let today = store.todaysItem {
            WallpaperTodayCard(item: today, store: store) { open(today) }
        }
        if filter == .all, color == nil, !store.depthItems.isEmpty { depthRow }
        filterChips
        colorRow
        if filtered.isEmpty {
            Text("wall.noMatches").font(.subheadline).foregroundStyle(Design.muted)
                .frame(maxWidth: .infinity, minHeight: 120)
        } else {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(filtered) { item in
                    Button { open(item) } label: { cell(item) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("wallpaper.\(item.id)")
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                Text("SCREENMOTION").font(.system(size: 11, weight: .semibold, design: .monospaced)).tracking(3)
                    .foregroundStyle(Design.accent).accessibilityHidden(true)
                Text("wall.title").font(.largeTitle.bold()).lineLimit(2).minimumScaleFactor(0.75)
                    .accessibilityAddTraits(.isHeader)
                Text("wall.subtitle").font(.subheadline).foregroundStyle(Design.muted)
            }
            Spacer()
            if isPresented {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44)
                        .background(Design.surface, in: Circle())
                }
                .buttonStyle(.plain).accessibilityLabel(Text("wall.close"))
            }
        }
    }

    private var offlineBanner: some View {
        Label("wall.offline", systemImage: "icloud.slash").font(.footnote.weight(.medium))
            .foregroundStyle(Design.muted)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Design.surface, in: RoundedRectangle(cornerRadius: 14))
    }

    private var depthRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label("wall.depth.title", systemImage: "square.3.layers.3d").font(.title3.bold())
                Spacer()
            }
            Text("wall.depth.detail").font(.caption).foregroundStyle(Design.muted)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(store.depthItems) { item in
                        Button { open(item) } label: { cell(item).frame(width: 118) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(WallpaperRules.filters(categories: store.manifest?.categories ?? [], visible: visible,
                                               favorites: store.favorites)) { item in
                    Button {
                        filter = item
                        AppTelemetry.log(WallpaperEvent.filterChanged, ["filter": item.id])
                    } label: {
                        Text(LocalizedStringKey(item.titleKey)).font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 18).frame(minHeight: 44)
                            .background(filter == item ? Design.accent : Design.surface, in: Capsule())
                            .foregroundStyle(filter == item ? .black : .white)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(filter == item ? .isSelected : [])
                }
            }
        }
    }

    private var colorRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(WallpaperRules.colors(in: visible)) { swatch in
                    let isOn = color == swatch
                    Button { color = isOn ? nil : swatch } label: {
                        Circle()
                            .fill(Color(red: swatch.swatch.red, green: swatch.swatch.green, blue: swatch.swatch.blue))
                            .frame(width: 30, height: 30)
                            .overlay(Circle().stroke(.white.opacity(0.25), lineWidth: 1))
                            .padding(4)
                            .overlay(Circle().stroke(isOn ? Design.accent : .clear, lineWidth: 2.5))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(LocalizedStringKey(swatch.titleKey)))
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("wall.color.title"))
    }

    private func cell(_ item: WallpaperItem) -> some View {
        Color.clear
            .aspectRatio(9 / 19.5, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay { WallpaperImageView(item: item, store: store) }
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.08)))
            .overlay(alignment: .bottomTrailing) {
                if store.isLocked(item, isPro: purchases.isPro) {
                    WallpaperBadge(symbol: "lock.fill").padding(7)
                } else if store.favorites.contains(item.id) {
                    WallpaperBadge(symbol: "heart.fill").padding(7)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 16))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(accessibilityLabel(item)))
    }

    private func accessibilityLabel(_ item: WallpaperItem) -> String {
        var parts = [L(WallpaperCategory(id: item.category).isKnown ? WallpaperCategory(id: item.category).titleKey : "wall.filter.all")]
        if store.isLocked(item, isPro: purchases.isPro) { parts.append(L("wall.locked")) }
        if store.favorites.contains(item.id) { parts.append(L("wall.favorite")) }
        return parts.joined(separator: ", ")
    }

    private func emptyState(symbol: String, title: String, detail: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 40)).foregroundStyle(Design.muted).accessibilityHidden(true)
            Text(LocalizedStringKey(title)).font(.title3.bold()).multilineTextAlignment(.center)
            Text(LocalizedStringKey(detail)).font(.subheadline).foregroundStyle(Design.muted).multilineTextAlignment(.center)
            Button { Task { await store.refresh() } } label: {
                Text("wall.retry").font(.headline).padding(.horizontal, 26).frame(minHeight: 48)
                    .foregroundStyle(.black).background(Design.accent, in: Capsule())
            }
            .buttonStyle(.plain).padding(.top, 6)
        }
        .frame(maxWidth: .infinity, minHeight: 360)
    }

    private func open(_ item: WallpaperItem) {
        AppTelemetry.log(WallpaperEvent.opened, ["wallpaper": item.id, "locked": store.isLocked(item, isPro: purchases.isPro) ? "1" : "0"])
        selected = item
    }
}

/// The day's drop: large, under a Lock Screen clock, labelled free.
struct WallpaperTodayCard: View {
    let item: WallpaperItem
    let store: WallpaperStore
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                WallpaperImageView(item: item, maxPixel: 1200, store: store)
                LockScreenClock(compact: false).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.top, 26).scaleEffect(0.8, anchor: .top)
                LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("wall.today.free").font(.caption.bold()).foregroundStyle(.black)
                            .padding(.horizontal, 10).padding(.vertical, 5).background(Design.accent, in: Capsule())
                        Text("wall.today").font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(.white).multilineTextAlignment(.leading)
                    }
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.title3).foregroundStyle(.white)
                        .frame(width: 46, height: 46).background(.white.opacity(0.16), in: Circle())
                }
                .padding(20)
            }
            .frame(height: 400)
            .clipShape(RoundedRectangle(cornerRadius: Design.radius))
            // clipShape clips drawing only: without this the filled image's overflow took taps (and the header's
            // Close button) far outside the 400 pt card.
            .contentShape(RoundedRectangle(cornerRadius: Design.radius))
            .overlay(RoundedRectangle(cornerRadius: Design.radius).stroke(.white.opacity(0.08)))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: L("wall.today") + ", " + L("wall.today.free")))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("wallpaper.today")
    }
}
