import SwiftUI

/// The generated wallpaper under the Lock Screen clock, with Save, Regenerate and Change picks.
struct AIStudioResultView: View {
    let model: AIStudioModel
    var onUpgrade: () -> Void
    @State private var islandBase: IslandBaseImage?

    var body: some View {
        ZStack(alignment: .top) {
            artwork
            LockScreenClock(compact: false)
                .padding(.top, 56)
                .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { controls }
        .accessibilityElement(children: .contain)
        .sheet(item: $islandBase) { IslandComposerView(baseImage: $0.image) }
    }

    private var artwork: some View {
        GeometryReader { proxy in
            Group {
                if let image = model.resultImage {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Design.surface
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .accessibilityElement()
        .accessibilityLabel(Text(L("ai.a11y.result")))
        .accessibilityAddTraits(.isImage)
    }

    private var controls: some View {
        VStack(spacing: 12) {
            if let failure = model.failure {
                AIStudioFailureCard(failure: failure, quota: model.quota, onRetry: nil, onUpgrade: onUpgrade)
            }
            saveButton
            HStack(spacing: 12) {
                secondary(title: "ai.regenerate", symbol: "arrow.clockwise") { Task { await model.generate() } }
                    .disabled(model.primaryAction != .generate)
                    .opacity(model.primaryAction == .generate ? 1 : 0.45)
                secondary(title: "ai.change", symbol: "slider.horizontal.3") { model.backToPicks() }
            }
            if IslandBaseImage.isOffered, let image = model.resultImage {
                secondary(title: "wall.island.add", symbol: "capsule.portrait") { islandBase = IslandBaseImage(image: image) }
                    .accessibilityIdentifier("ai.island")
            }
            if let allowance = model.allowanceText {
                Text(allowance).font(.footnote.weight(.medium)).foregroundStyle(.white.opacity(0.8))
            }
        }
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Design.radius))
        .environment(\.colorScheme, .dark)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    @ViewBuilder private var saveButton: some View {
        switch model.saveState {
        case .saved:
            WallpaperSetupSteps(variant: .still, confirmation: "ai.saved")
        case .saving:
            ProgressView().tint(.white).frame(maxWidth: .infinity, minHeight: 56)
        case .failed(let reason):
            VStack(spacing: 8) {
                if reason == .permission {
                    Text(L("ai.error.photos")).font(.footnote).foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(.center)
                }
                PrimaryButton(title: "ai.save", symbol: "square.and.arrow.down") { Task { await save() } }
            }
        case .idle:
            PrimaryButton(title: "ai.save", symbol: "square.and.arrow.down") { Task { await save() } }
        }
    }

    private func save() async {
        await model.save()
        if model.saveState == .saved { WallpaperMotionStore.shared.noteStillSaved() }
    }

    private func secondary(title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(L(title), systemImage: symbol)
                .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.75)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}
