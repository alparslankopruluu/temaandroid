import SwiftUI
import StoreKit

/// The last mile after a Live Photo is saved: three short steps and one tap into Photos.
/// iOS gives apps no way to set a wallpaper themselves, so this handoff has to be unmistakable.
struct WallpaperSetupSteps: View {
    /// The long-form guide, for people who want detail or when Photos cannot be opened.
    var onFullGuide: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("setup.title").font(.headline)
            ForEach(1...3, id: \.self) { step in
                // Built as a String first: interpolating inside LocalizedStringKey would look up "setup.step.%lld".
                let key: String = "setup.step.\(step)"
                HStack(alignment: .top, spacing: 12) {
                    Text(step, format: .number).font(.subheadline.bold().monospacedDigit())
                        .frame(width: 26, height: 26).foregroundStyle(.black).background(Design.accent, in: Circle())
                        .accessibilityHidden(true)
                    Text(LocalizedStringKey(key)).font(.subheadline)
                        .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
                }
            }
            PrimaryButton(title: "setup.openPhotos", symbol: "photo.on.rectangle") { openPhotos() }
            Button("setup.fullGuide", action: onFullGuide).font(.subheadline).frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityIdentifier("setup.fullGuide")
        }
        .padding(18)
        .background(Design.surface, in: RoundedRectangle(cornerRadius: 20))
    }

    private func openPhotos() {
        AppTelemetry.log(.setupPhotosOpened)
        guard let url = URL(string: "photos-redirect://") else { return onFullGuide() }
        openURL(url) { accepted in if !accepted { onFullGuide() } }
    }
}

/// Asks for a rating when the user returns after a save that earned one. They have just seen the scene
/// on their Lock Screen, and the prompt no longer lands on top of the setup steps.
struct ReviewOnReturn: ViewModifier {
    @Environment(LibraryStore.self) private var library
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview
    @State private var wasAway = false

    func body(content: Content) -> some View {
        content
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { wasAway = true }
                guard phase == .active, wasAway else { return }
                wasAway = false
                askIfEarned()
            }
            .task {
                // A save from an earlier session: the user quit before returning, and reopening the app is that return.
                try? await Task.sleep(for: .seconds(2))
                askIfEarned()
            }
    }

    private func askIfEarned() {
        guard library.takePendingReview() else { return }
        AppTelemetry.log(.reviewRequested)
        requestReview()
    }
}
