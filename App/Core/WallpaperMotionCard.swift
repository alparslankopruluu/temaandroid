import StoreKit
import SwiftUI

/// "Did your wallpaper move?" after the user returns from Photos. Shown on the saved screen when it is still
/// open, otherwise as a compact card on Discover. Rules live in `WallpaperMotionRules`.
struct WallpaperMotionCard: View {
    @Environment(ContentStore.self) private var contentStore
    @Environment(\.requestReview) private var requestReview
    @Environment(\.openURL) private var openURL
    @State private var store = WallpaperMotionStore.shared
    @State private var service = ExportService()
    @State private var phase = Phase.question
    @State private var error: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Phase: Equatable { case question, thanks, failed(next: LivePhotoCompatibility?), saving, resaved }

    var body: some View {
        if store.shouldAsk || phase != .question {
            VStack(alignment: .leading, spacing: 14) { content(for: phase) }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Design.surface, in: RoundedRectangle(cornerRadius: 20))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("motion.card")
                .onChange(of: store.shouldAsk) { _, ask in if ask { phase = .question } }
        }
    }

    @ViewBuilder private func content(for phase: Phase) -> some View {
        switch phase {
        case .question:
            Label("motion.question", systemImage: "livephoto.play").font(.headline)
            Text("motion.question.detail").font(.subheadline).foregroundStyle(Design.muted)
            HStack(spacing: 12) {
                Button { answerYes() } label: { Text("motion.yes").font(.headline).frame(maxWidth: .infinity, minHeight: 48) }
                    .foregroundStyle(.black).background(Design.accent, in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityIdentifier("motion.yes")
                Button { self.phase = .failed(next: store.answerNo()) } label: { Text("motion.no").font(.headline).frame(maxWidth: .infinity, minHeight: 48) }
                    .background(Design.background, in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityIdentifier("motion.no")
            }
            Button("motion.notNow") { store.dismiss() }
                .font(.subheadline).foregroundStyle(Design.muted)
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityIdentifier("motion.notNow")
        case .thanks:
            Label("motion.thanks", systemImage: "checkmark.circle.fill").font(.headline).foregroundStyle(Design.accent)
                // A confirmation only: it clears itself after a few seconds.
                .task {
                    try? await Task.sleep(for: .seconds(4))
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { self.phase = .question }
                }
        case .failed(let next?):
            Text("motion.trouble.title").font(.headline)
            Text("motion.trouble.body").font(.subheadline).foregroundStyle(Design.muted)
            if let error { Text(error).font(.footnote).foregroundStyle(Design.warning) }
            PrimaryButton(title: "motion.resave", symbol: "arrow.clockwise") { resave(with: next) }
                .accessibilityIdentifier("motion.resave")
            closeButton
        case .failed(nil):
            Text("motion.closing.title").font(.headline)
            Text("motion.closing.body").font(.subheadline).foregroundStyle(Design.muted)
            closeButton
        case .saving:
            Text("motion.saving").font(.headline)
            ProgressView(value: service.progress)
        case .resaved:
            Label("motion.resaved", systemImage: "checkmark.circle.fill").font(.subheadline.bold())
            PrimaryButton(title: "setup.openPhotos", symbol: "photo.on.rectangle") { openPhotos() }
        }
    }

    private var closeButton: some View {
        Button("action.close") { store.dismiss(); phase = .question }
            .frame(maxWidth: .infinity, minHeight: 44)
            .accessibilityIdentifier("motion.close")
    }

    private func answerYes() {
        let rate = store.answerYes()
        phase = .thanks
        if rate {
            AppTelemetry.log(.reviewRequested)
            requestReview()
        }
    }

    private func resave(with next: LivePhotoCompatibility) {
        guard let check = store.check else { return }
        error = nil
        phase = .saving
        Task {
            do {
                switch check.source {
                case let .scene(themeID, configuration):
                    guard let theme = contentStore.catalog.themes.first(where: { $0.id == themeID }) else { throw ExportFailure.renderer }
                    _ = try await service.export(theme: theme, configuration: configuration, format: .livePhoto, compatibility: next)
                case let .clip(path, start, fit):
                    let file = MotionClipStore.url(for: path)
                    guard FileManager.default.fileExists(atPath: file.path) else {
                        error = L("motion.clipMissing")
                        phase = .failed(next: next)
                        return
                    }
                    _ = try await service.exportClip(file, start: start, fit: fit, compatibility: next)
                }
                store.registerSave(check.source, recipe: next, kind: check.kind, save: check.save)
                AppTelemetry.log(.wallpaperMotionResaved, WallpaperMotionStore.parameters(store.check ?? check))
                phase = .resaved
            } catch {
                AppTelemetry.record(.export, underlying: error)
                self.error = error.localizedDescription
                phase = .failed(next: next)
            }
        }
    }

    private func openPhotos() {
        AppTelemetry.log(.setupPhotosOpened)
        if let url = URL(string: "photos-redirect://") { openURL(url) }
    }
}

/// Notes when the user leaves the app after a save, so the question waits for their return from Photos.
struct WallpaperMotionReturn: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content.onChange(of: scenePhase) { _, phase in
            if phase == .background { WallpaperMotionStore.shared.noteLeftApp() }
        }
    }
}
