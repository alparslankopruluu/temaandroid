import SwiftUI

/// Full-screen preview under the Lock Screen clock with one-tap Save to Photos, share and favourite.
/// Locked items preview freely; the save button sells Pro instead.
struct WallpaperDetailView: View {
    let item: WallpaperItem
    let store: WallpaperStore
    /// Renders and tests start with the post-save card visible.
    var initialSaveState: SaveState = .idle
    @Environment(PurchasesService.self) private var purchases
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var saveState: SaveState = .idle
    @State private var shareURL: URL?
    @State private var showChrome = true
    @State private var showPro = false
    @State private var didApplyInitialState = false
    @State private var islandBase: IslandBaseImage?
    @State private var preparingIsland = false
    @State private var islandFailed = false
    @Environment(\.displayScale) private var displayScale

    enum SaveState: Equatable {
        case idle, saving, saved, failed
    }

    private var isLocked: Bool { store.isLocked(item, isPro: purchases.isPro) }
    private var isFavorite: Bool { store.favorites.contains(item.id) }

    var body: some View {
        ZStack {
            preview
                .ignoresSafeArea()
                .onTapGesture { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { showChrome.toggle() } }
                .accessibilityAddTraits(.isImage)
                .accessibilityLabel(Text(LocalizedStringKey(WallpaperCategory(id: item.category).isKnown
                                                            ? WallpaperCategory(id: item.category).titleKey : "wall.title")))
            LockScreenClock(compact: false)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.top, 70)
                .allowsHitTesting(false)
            if showChrome {
                // A full-height scrim keeps the controls legible on light wallpapers without a visible edge.
                LinearGradient(stops: [.init(color: .clear, location: 0.6), .init(color: .black.opacity(0.65), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea().allowsHitTesting(false).transition(.opacity)
                chrome.transition(.opacity)
            }
        }
        .background(Color.black)
        .statusBarHidden(!showChrome)
        .task(id: isLocked) { await prepareShare() }
        .onAppear {
            guard !didApplyInitialState else { return }
            didApplyInitialState = true
            saveState = initialSaveState
        }
        .sheet(isPresented: $showPro) { ProPaywallView(source: .discover) }
        .sheet(item: $islandBase) { IslandComposerView(baseImage: $0.image) }
    }

    private var preview: some View {
        GeometryReader { proxy in
            ZStack {
                WallpaperImageView(item: item, kind: .thumbnail, maxPixel: 1200, store: store)
                WallpaperImageView(item: item, kind: .full,
                                   maxPixel: max(proxy.size.width, proxy.size.height) * displayScale, store: store)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private var chrome: some View {
        VStack(spacing: 0) {
            HStack {
                circleButton(symbol: "xmark", label: "wall.close") { dismiss() }
                Spacer()
                if !isLocked, let shareURL {
                    ShareLink(item: shareURL) {
                        Image(systemName: "square.and.arrow.up").font(.headline).foregroundStyle(.white)
                            .frame(width: 44, height: 44).background(Design.scrim, in: Circle())
                    }
                    .simultaneousGesture(TapGesture().onEnded { AppTelemetry.log(WallpaperEvent.shared, ["wallpaper": item.id]) })
                    .accessibilityLabel(Text("wall.share"))
                }
                circleButton(symbol: isFavorite ? "heart.fill" : "heart",
                             label: isFavorite ? "wall.unfavorite" : "wall.favorite") { store.toggleFavorite(item.id) }
                    .foregroundStyle(isFavorite ? Design.favorite : .white)
            }
            .padding(.horizontal, Design.gap).padding(.top, Design.gapTight)
            Spacer()
            VStack(spacing: Design.gapSmall) {
                if saveState == .saved { WallpaperSetupSteps(variant: .still, confirmation: "wall.saved.title") }
                if saveState == .failed {
                    notice("wall.saveFailed")
                }
                if item.isPro, !purchases.isPro, item.id == store.todaysItem?.id {
                    Label("wall.today.free", systemImage: "gift").font(.caption.bold()).foregroundStyle(.black)
                        .padding(.horizontal, Design.gapSmall).padding(.vertical, Design.gapTight).background(Design.accent, in: Capsule())
                }
                if islandFailed {
                    notice("wall.empty.detail")
                }
                if !isLocked, IslandBaseImage.isOffered { islandAction }
                primaryAction
            }
            .padding(.horizontal, Design.padding).padding(.bottom, Design.gapSmall)
        }
    }

    private func notice(_ key: String) -> some View {
        Text(LocalizedStringKey(key)).font(.footnote.weight(.medium)).foregroundStyle(.white)
            .padding(Design.gapSmall).frame(maxWidth: .infinity)
            .background(Design.danger.opacity(0.85), in: RoundedRectangle(cornerRadius: Design.radiusSmall))
    }

    @ViewBuilder private var primaryAction: some View {
        if isLocked {
            PrimaryButton(title: "wall.unlock", symbol: "lock.open.fill") {
                AppTelemetry.log(WallpaperEvent.lockedTapped, ["wallpaper": item.id])
                showPro = true
            }
        } else if saveState == .saving {
            HStack(spacing: 12) {
                ProgressView().tint(.black)
                Text("wall.saving").font(.headline)
                Spacer()
            }
            .padding(18).frame(minHeight: 56).foregroundStyle(.black)
            .background(Design.accent.opacity(0.8), in: RoundedRectangle(cornerRadius: 18))
            .accessibilityElement(children: .combine)
        } else {
            PrimaryButton(title: saveState == .saved ? "wall.saveAgain" : "wall.save", symbol: "arrow.down.to.line") {
                Task { await save() }
            }
        }
    }

    /// Opens Island Art with this wallpaper as the background, decoded at the device's full screen size.
    private var islandAction: some View {
        Button { Task { await openIsland() } } label: {
            HStack(spacing: 10) {
                if preparingIsland { ProgressView().tint(.white) } else { Image(systemName: "capsule.portrait") }
                Text("wall.island.add").font(.subheadline.weight(.semibold))
                    .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 16))
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .disabled(preparingIsland)
        .accessibilityIdentifier("wall.island")
    }

    private func circleButton(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.headline)
                .frame(width: 44, height: 44).background(Design.scrim, in: Circle())
        }
        .buttonStyle(.plain).foregroundStyle(.white)
        .accessibilityLabel(Text(LocalizedStringKey(label)))
    }

    private func save() async {
        guard !isLocked, saveState != .saving else { return }
        saveState = .saving
        guard let file = await store.images.file(for: item.full, kind: .full) else {
            saveState = .failed
            AppTelemetry.log(WallpaperEvent.saveFailed, ["wallpaper": item.id, "reason": "download"])
            return
        }
        do {
            try await store.saver.saveStill(at: file)
            saveState = .saved
            WallpaperMotionStore.shared.noteStillSaved()
            AppTelemetry.log(WallpaperEvent.saved, ["wallpaper": item.id, "pro": item.isPro ? "1" : "0",
                                      "today": item.id == store.todaysItem?.id ? "1" : "0"])
        } catch {
            saveState = .failed
            AppTelemetry.log(WallpaperEvent.saveFailed, ["wallpaper": item.id, "reason": ExportFailure.reason(error)])
        }
    }

    /// Shares a copy with a readable name instead of the cache's hashed one.
    private func prepareShare() async {
        guard !isLocked, let file = await store.images.file(for: item.full, kind: .full) else { return }
        let ext = file.pathExtension.isEmpty ? "jpg" : file.pathExtension
        let target = FileManager.default.temporaryDirectory.appending(path: "ScreenMotion-\(item.id).\(ext)")
        let copied = await Task.detached(priority: .utility) { () -> Bool in
            try? FileManager.default.removeItem(at: target)
            return (try? FileManager.default.copyItem(at: file, to: target)) != nil
        }.value
        if copied { shareURL = target }
    }

    private func openIsland() async {
        guard !preparingIsland, let device = IslandComposerView.currentDevice() else { return }
        preparingIsland = true
        defer { preparingIsland = false }
        let side = max(device.pixelSize.width, device.pixelSize.height)
        islandFailed = false
        guard let image = await store.images.image(for: item.full, kind: .full, maxPixel: side) else {
            islandFailed = true
            return
        }
        islandBase = IslandBaseImage(image: image)
    }
}
