import PhotosUI
import SwiftUI
import UIKit

/// Dynamic Island art: draws an accessory around the island onto a wallpaper at this iPhone's exact pixel size.
/// Present in a sheet or push it; on devices without an island it shows a short note (hide the entry with `isAvailable`).
struct IslandComposerView: View {
    let baseImage: UIImage?
    @Environment(PurchasesService.self) private var purchases
    @State private var model: IslandComposerModel?
    @State private var resolved = false
    @State private var showPro = false

    init(baseImage: UIImage? = nil) { self.baseImage = baseImage }

    /// True on iPhones with a Dynamic Island. Use it to show or hide the entry point.
    @MainActor static var isAvailable: Bool { currentDevice() != nil }

    @MainActor static func currentDevice() -> IslandDevice? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else { return nil }
        let insets = scene.windows.first(where: \.isKeyWindow)?.safeAreaInsets ?? scene.windows.first?.safeAreaInsets
        // In landscape the island side carries the inset, so take the largest edge rather than the top.
        let topInset = insets.map { max($0.top, $0.left, $0.right) }
        return IslandGeometry.device(nativePixels: scene.screen.nativeBounds.size, topSafeArea: topInset)
    }

    /// A picked photo decoded no larger than `device` needs to cover its screen.
    static func preparedBase(from data: Data, device: IslandDevice) async -> UIImage? {
        guard let image = UIImage(data: data) else { return nil }
        let target = device.pixelSize
        let factor = min(1, max(target.width / max(image.size.width, 1), target.height / max(image.size.height, 1)))
        let size = CGSize(width: (image.size.width * factor).rounded(), height: (image.size.height * factor).rounded())
        return await image.byPreparingThumbnail(ofSize: size) ?? image
    }

    var body: some View {
        Group {
            if let model {
                IslandComposerScreen(model: model, isPro: purchases.isPro) { showPro = true }
            } else if resolved {
                ContentUnavailableView("island.title", systemImage: "iphone.gen3", description: Text("island.unavailable"))
            } else {
                ProgressView()
            }
        }
        .background(Design.background)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showPro) { ProPaywallView(source: .discover) }
        .task {
            guard !resolved else { return }
            if let device = Self.currentDevice() { model = IslandComposerModel(device: device, baseImage: baseImage) }
            resolved = true
            AppTelemetry.log(IslandEvent.opened, ["available": model == nil ? "0" : "1"])
        }
    }
}

/// The composer itself, with Pro state passed in so it can be rendered and tested without the purchase stack.
struct IslandComposerScreen: View {
    @Bindable var model: IslandComposerModel
    let isPro: Bool
    let onPro: () -> Void
    @State private var pickerItem: PhotosPickerItem?
    @State private var pickedImage: UIImage?
    @State private var showFit = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                IslandPreview(model: model)
                    .frame(maxWidth: 260)
                    .frame(maxWidth: .infinity)
                section("island.accessories") { accessoryGrid }
                section("island.color") { swatches }
                section("island.background") { bases }
                fitRow
                saveArea
                // Once saved, the same steps sit under the save button with the Open Photos handoff.
                if model.state != .saved { howTo }
            }
            .padding(Design.padding)
        }
        .background(Design.background)
        .onChange(of: pickerItem) { _, item in Task { await load(item) } }
        .fullScreenCover(isPresented: $showFit) { IslandFitView(model: model) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("island.title").font(.system(.largeTitle, design: .rounded, weight: .bold))
            Text("island.subtitle").foregroundStyle(Design.muted)
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(LocalizedStringKey(title)).font(.headline)
            content()
        }
    }

    private var accessoryGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
            ForEach(IslandAccessory.allCases) { accessory in
                IslandAccessoryTile(accessory: accessory, selected: accessory == model.accessory,
                                    locked: IslandAccess.showsLock(accessory, isPro: isPro)) { model.select(accessory) }
            }
        }
    }

    private var swatches: some View {
        HStack(spacing: 14) {
            ForEach(Array(model.palettes.enumerated()), id: \.offset) { index, palette in
                Button { model.paletteIndex = index } label: {
                    Circle()
                        .fill(LinearGradient(colors: [palette.main, palette.second], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 40, height: 40)
                        .overlay(Circle().stroke(index == model.paletteIndex ? Design.accent : .white.opacity(0.15), lineWidth: 3).padding(-5))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(format: L("island.colorOption"), index + 1))
                .accessibilityAddTraits(index == model.paletteIndex ? .isSelected : [])
            }
        }
        .padding(.horizontal, 5)
    }

    private var bases: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                if let original = model.originalImage { baseChip(.image(original), "island.base.original") }
                if let pickedImage { baseChip(.image(pickedImage), "island.base.photo") }
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    chipFrame(selected: false) { Image(systemName: "photo.badge.plus").font(.title3).foregroundStyle(.white) }
                }
                .accessibilityLabel(Text("island.base.photo"))
                baseChip(.black, "island.base.black")
                ForEach(IslandGradient.allCases) { baseChip(.gradient($0), $0.titleKey) }
            }
            .padding(4)
        }
    }

    private func baseChip(_ base: IslandBase, _ title: String) -> some View {
        Button { model.choose(base: base) } label: {
            chipFrame(selected: model.base == base) {
                IslandWallpaperCanvas(base: base, accessory: model.accessory, palette: model.palette, island: .zero,
                                      size: CGSize(width: 52, height: 72))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(LocalizedStringKey(title)))
        .accessibilityAddTraits(model.base == base ? .isSelected : [])
    }

    private func chipFrame<Content: View>(selected: Bool, @ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(width: 52, height: 72)
            .background(Design.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? Design.accent : .white.opacity(0.12), lineWidth: selected ? 3 : 1))
    }

    private var fitRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { showFit = true } label: {
                Label("island.fit.open", systemImage: "viewfinder")
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                    .background(Design.surface, in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            Text("island.fit.note").font(.footnote).foregroundStyle(Design.muted)
        }
    }

    @ViewBuilder private var saveArea: some View {
        let canSave = IslandAccess.canSave(model.accessory, isPro: isPro)
        VStack(alignment: .leading, spacing: 10) {
            PrimaryButton(title: canSave ? "island.save" : "island.unlock", symbol: canSave ? "square.and.arrow.down" : "lock.open") {
                Task {
                    switch await model.save(isPro: isPro) {
                    case .needsPro: onPro()
                    case .saved: WallpaperMotionStore.shared.noteStillSaved()
                    case .failed: break
                    }
                }
            }
            .disabled(model.state == .saving)
            switch model.state {
            case .idle: EmptyView()
            case .saving: ProgressView().frame(maxWidth: .infinity)
            case .saved: WallpaperSetupSteps(variant: .island, confirmation: "island.saved")
            case .failed(let message): Text(message).font(.subheadline).foregroundStyle(.orange)
            }
        }
    }

    private var howTo: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("island.howto.title").font(.headline)
            ForEach(1...3, id: \.self) { step in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(step)").font(.subheadline.weight(.bold)).foregroundStyle(.black)
                        .frame(width: 24, height: 24).background(Design.accent, in: Circle())
                        .accessibilityHidden(true)
                    Text(L("island.howto.\(step)")).font(.subheadline)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Design.surface, in: RoundedRectangle(cornerRadius: 20))
    }

    private func load(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self),
              let prepared = await IslandComposerView.preparedBase(from: data, device: model.device) else { return }
        pickedImage = prepared
        model.choose(base: .image(prepared))
    }
}

/// The wallpaper at the device's aspect with a simulated island and the Lock Screen clock.
struct IslandPreview: View {
    let model: IslandComposerModel

    var body: some View {
        let size = model.device.pointSize
        Color.clear
            .aspectRatio(size.width / size.height, contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    let scale = proxy.size.width / size.width
                    ZStack(alignment: .topLeading) {
                        IslandWallpaperCanvas(base: model.base, accessory: model.accessory, palette: model.palette,
                                              island: model.islandFrame, size: size)
                        Capsule().fill(.black)
                            .frame(width: model.islandFrame.width, height: model.islandFrame.height)
                            .offset(x: model.islandFrame.minX, y: model.islandFrame.minY)
                        LockScreenClock(compact: false)
                            .frame(width: size.width)
                            .offset(y: model.device.lockScreenKeepOut.minY)
                    }
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                    .scaleEffect(scale, anchor: .topLeading)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 34))
            .overlay(RoundedRectangle(cornerRadius: 34).stroke(.white.opacity(0.12)))
            .accessibilityElement()
            .accessibilityLabel(Text("island.preview"))
    }
}

struct IslandAccessoryTile: View {
    let accessory: IslandAccessory
    let selected: Bool
    let locked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Canvas { context, size in
                    let u = size.height * 0.16
                    let island = CGRect(x: size.width / 2 - 1.7 * u, y: size.height * 0.3, width: 3.4 * u, height: u)
                    IslandArt.draw(accessory, palette: accessory.palettes[0], island: island, in: &context)
                    context.fill(Path(roundedRect: island, cornerRadius: u / 2), with: .color(.black))
                }
                .frame(height: 76)
                .background(Color(red: 0.05, green: 0.05, blue: 0.08))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(alignment: .topTrailing) {
                    if locked {
                        Image(systemName: "lock.fill").font(.caption2).padding(6)
                            .background(.black.opacity(0.55), in: Circle()).padding(5)
                            .accessibilityLabel(Text("island.locked"))
                    }
                }
                Text(LocalizedStringKey(accessory.titleKey)).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(6)
            .background(selected ? Design.accent.opacity(0.14) : Design.surface, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(selected ? Design.accent : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Full-screen check on the real island: the wallpaper fills the screen so the user can nudge the art until it lines up.
struct IslandFitView: View {
    @Bindable var model: IslandComposerModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GeometryReader { proxy in
            let size = model.device.pointSize
            // Display Zoom changes the point size but not the pixels, so scale the device canvas to this screen.
            let scale = proxy.size.width / size.width
            IslandWallpaperCanvas(base: model.base, accessory: model.accessory, palette: model.palette,
                                  island: model.islandFrame, size: size)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
        .overlay(alignment: .bottom) { controls }
        .statusBarHidden()
        .background(.black)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("island.fit.title").font(.headline)
            slider("island.fit.horizontal", value: $model.nudge.dx, range: IslandNudge.offsetRange, step: 0.5)
            slider("island.fit.vertical", value: $model.nudge.dy, range: IslandNudge.offsetRange, step: 0.5)
            slider("island.fit.size", value: $model.nudge.size, range: IslandNudge.sizeRange, step: 0.01)
            HStack {
                Button("island.fit.reset") { model.resetNudge() }
                Spacer()
                Button("island.fit.done") { dismiss() }.font(.headline).foregroundStyle(Design.accent)
            }
            .frame(minHeight: 44)
        }
        .padding(18)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .environment(\.colorScheme, .dark)
    }

    private func slider(_ title: String, value: Binding<CGFloat>, range: ClosedRange<CGFloat>, step: CGFloat) -> some View {
        HStack {
            Text(LocalizedStringKey(title)).font(.subheadline).frame(width: 110, alignment: .leading)
            Slider(value: value, in: range, step: step).tint(Design.accent)
                .accessibilityLabel(Text(LocalizedStringKey(title)))
        }
    }
}
