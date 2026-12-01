import SwiftUI

/// The last mile after a wallpaper is saved: three short steps and one tap into Photos.
/// iOS gives apps no way to set a wallpaper themselves, so this handoff has to be unmistakable.
struct WallpaperSetupSteps: View {
    /// What was saved; only the wording differs.
    enum Variant {
        /// A Live Photo that plays on wake.
        case livePhoto
        /// A still photo (library, AI Studio).
        case still
        /// Island Art: a still that must stay exactly as saved to line up with the island.
        case island

        var titleKey: String { self == .island ? "island.howto.title" : "setup.title" }

        func stepKey(_ step: Int) -> String {
            switch (self, step) {
            case (.livePhoto, _), (.still, 2): "setup.step.\(step)"
            case (.still, _): "setup.still.step.\(step)"
            case (.island, _): "island.howto.\(step)"
            }
        }
    }

    var variant: Variant = .livePhoto
    /// Shown above the steps, for example "Saved to Photos".
    var confirmation: String?
    /// False before anything is saved (Island Art shows its steps up front).
    var opensPhotos = true
    /// The long-form guide, for people who want detail or when Photos cannot be opened. Nil hides the link.
    var onFullGuide: (() -> Void)?
    @Environment(\.openURL) private var openURL

    init(variant: Variant = .livePhoto, confirmation: String? = nil, opensPhotos: Bool = true, onFullGuide: (() -> Void)? = nil) {
        self.variant = variant
        self.confirmation = confirmation
        self.opensPhotos = opensPhotos
        self.onFullGuide = onFullGuide
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let confirmation {
                Label(LocalizedStringKey(confirmation), systemImage: "checkmark.circle.fill")
                    .font(.headline).foregroundStyle(Design.accent)
            }
            Text(LocalizedStringKey(variant.titleKey)).font(.headline)
            ForEach(1...3, id: \.self) { step in
                // Built as a String first: interpolating inside LocalizedStringKey would look up "setup.step.%lld".
                let key: String = variant.stepKey(step)
                HStack(alignment: .top, spacing: 12) {
                    Text(step, format: .number).font(.subheadline.bold().monospacedDigit())
                        .frame(width: 26, height: 26).foregroundStyle(.black).background(Design.accent, in: Circle())
                        .accessibilityHidden(true)
                    Text(LocalizedStringKey(key)).font(.subheadline)
                        .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if opensPhotos { PrimaryButton(title: "setup.openPhotos", symbol: "photo.on.rectangle") { openPhotos() } }
            if let onFullGuide {
                Button("setup.fullGuide", action: onFullGuide).font(.subheadline).frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("setup.fullGuide")
            }
        }
        .padding(18)
        .background(Design.surface, in: RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("setup.steps")
    }

    private func openPhotos() {
        AppTelemetry.log(.setupPhotosOpened)
        guard let url = URL(string: "photos-redirect://") else { onFullGuide?(); return }
        openURL(url) { accepted in if !accepted { onFullGuide?() } }
    }
}
