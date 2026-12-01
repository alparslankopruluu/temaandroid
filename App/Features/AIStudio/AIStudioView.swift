import SwiftUI

/// AI Studio root. Works presented in a sheet or pushed on a navigation stack.
/// Requires `PurchasesService` and `ContentStore` in the environment (the paywall reads both).
struct AIStudioView: View {
    @Environment(PurchasesService.self) private var purchases
    @Environment(\.dismiss) private var dismiss
    @State private var model: AIStudioModel
    @State private var showPaywall = false
    private let showsClose: Bool
    private var proOverride: Bool?

    init(showsClose: Bool = true) {
        _model = State(initialValue: AIStudioModel.live())
        self.showsClose = showsClose
    }

    /// For tests and previews: an injected model, and optionally a fixed Pro state.
    init(model: AIStudioModel, showsClose: Bool = true, proOverride: Bool? = nil) {
        _model = State(initialValue: model)
        self.showsClose = showsClose
        self.proOverride = proOverride
    }

    var body: some View {
        ZStack {
            Design.background.ignoresSafeArea()
            if model.phase == .result {
                AIStudioResultView(model: model, onUpgrade: openPaywall)
                    .transition(.opacity)
            } else {
                AIStudioComposerView(model: model, showsClose: showsClose, onClose: { dismiss() }, onUpgrade: openPaywall,
                                     onRestore: restore)
            }
            if model.phase == .generating {
                AIStudioGeneratingView(selection: model.selection) { model.cancelGeneration() }
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: model.phase)
        .preferredColorScheme(.dark)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showPaywall) { ProPaywallView(source: .discover) }
        .task {
            model.isPro = proOverride ?? purchases.isPro
            // The Worker checks Pro by Firebase UID, so RevenueCat must be logged in with it first.
            if model.prepare == nil {
                let purchases = purchases
                model.prepare = { await purchases.identifyAnonymousUser() }
            }
            if model.refreshEntitlements == nil {
                let purchases = purchases
                // `load` re-reads RevenueCat's customer info through the existing service API.
                model.refreshEntitlements = {
                    await purchases.identifyAnonymousUser()
                    await purchases.load()
                    return purchases.isPro
                }
            }
            model.opened()
            await model.loadQuota()
        }
        .onChange(of: purchases.isPro) {
            model.isPro = proOverride ?? purchases.isPro
            Task { await model.loadQuota() }
        }
    }

    private func restore() {
        Task {
            await purchases.restore()
            model.isPro = proOverride ?? purchases.isPro
            model.dismissFailure()
            await model.loadQuota()
        }
    }

    private func openPaywall() {
        model.paywallOpened()
        showPaywall = true
    }
}

/// Subject, style and mood pickers, the depth switch and the Generate button.
struct AIStudioComposerView: View {
    @Bindable var model: AIStudioModel
    var showsClose: Bool
    var onClose: () -> Void
    var onUpgrade: () -> Void
    var onRestore: () -> Void = {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                header
                AIStudioOptionSection(kind: .subject, selectedID: model.selection.subject, onSelect: model.select)
                AIStudioOptionSection(kind: .style, selectedID: model.selection.style, onSelect: model.select)
                AIStudioOptionSection(kind: .mood, selectedID: model.selection.mood, onSelect: model.select)
                depthCard
                Label(L("ai.notice"), systemImage: "checkmark.shield")
                    .font(.footnote).foregroundStyle(Design.muted)
                    .padding(.horizontal, Design.padding)
            }
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) { footer }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(L("ai.title")).font(.largeTitle.bold()).foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if showsClose {
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(.body.weight(.semibold)).foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Design.surface, in: Circle())
                    }
                    .accessibilityLabel(Text(L("ai.done")))
                }
            }
            Text(L("ai.subtitle")).font(.body).foregroundStyle(Design.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Design.padding)
    }

    private var depthCard: some View {
        Toggle(isOn: $model.selection.depth) {
            VStack(alignment: .leading, spacing: 4) {
                Label(L("ai.depth.title"), systemImage: "square.3.layers.3d.top.filled")
                    .font(.headline).foregroundStyle(.white)
                Text(L("ai.depth.detail")).font(.footnote).foregroundStyle(Design.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(Design.accent)
        .padding(18)
        .background(Design.surface, in: RoundedRectangle(cornerRadius: 20))
        .padding(.horizontal, Design.padding)
    }

    private var footer: some View {
        VStack(spacing: 12) {
            if let failure = model.failure {
                AIStudioFailureCard(failure: failure, quota: model.quota, onRetry: retry(for: failure), onUpgrade: nil,
                                    onRestore: onRestore)
            }
            primaryButton
            if let allowance = model.allowanceText {
                Text(allowance).font(.footnote.weight(.medium)).foregroundStyle(Design.muted)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, Design.padding)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background {
            Design.background
                .overlay(alignment: .top) {
                    LinearGradient(colors: [Design.background.opacity(0), Design.background], startPoint: .top, endPoint: .bottom)
                        .frame(height: 28)
                        .offset(y: -28)
                }
                .ignoresSafeArea()
        }
    }

    @ViewBuilder private var primaryButton: some View {
        switch model.primaryAction {
        case .generate:
            PrimaryButton(title: "ai.generate", symbol: "wand.and.stars") { model.startGeneration() }
        case .upgrade:
            // Everyone can choose picks; Generate offers Pro to users without it.
            PrimaryButton(title: "ai.generate", symbol: "crown.fill", action: onUpgrade)
        case .exhausted, .unavailable:
            PrimaryButton(title: "ai.generate", symbol: "wand.and.stars") {}
                .disabled(true).opacity(0.4)
        }
    }

    private func retry(for failure: AIStudioFailure) -> (() -> Void)? {
        switch failure {
        case .offline, .busy, .inProgress, .generationFailed, .invalidResponse, .unauthorized:
            return { Task { await model.loadQuota() } }
        case .quotaReached, .unavailable, .proRequired, .proNotRecognized:
            return nil
        }
    }
}

#Preview("Composer") {
    AIStudioComposerView(model: AIStudioModel(backend: FakeAIStudioBackend(), saver: FakeAIStudioSaver(), log: { _, _ in }),
                         showsClose: true, onClose: {}, onUpgrade: {})
        .background(Design.background)
        .preferredColorScheme(.dark)
}
