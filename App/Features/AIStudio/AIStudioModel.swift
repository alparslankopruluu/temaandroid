import Observation
import UIKit

/// Pure client rules: what the main button does and how the allowance reads. Generation is Pro-only.
enum AIStudioRules {
    enum PrimaryAction: Equatable { case generate, upgrade, exhausted, unavailable }

    static func primaryAction(configured: Bool, isPro: Bool, quota: AIStudioQuota?) -> PrimaryAction {
        guard configured else { return .unavailable }
        guard isPro else { return .upgrade }
        if let quota, quota.plan == .pro, quota.remaining <= 0 { return .exhausted }
        return .generate
    }

    /// The failure to show before the user even tries, derived from the quota endpoint.
    static func standingFailure(configured: Bool, quota: AIStudioQuota?) -> AIStudioFailure? {
        guard configured else { return .unavailable }
        guard let quota, quota.plan == .pro else { return nil }
        if quota.remaining <= 0 { return .quotaReached(quota) }
        if quota.available == false { return .busy }
        return nil
    }

    static func allowanceText(isPro: Bool, quota: AIStudioQuota?) -> String? {
        guard isPro else { return L("ai.pro.note") }
        guard let quota, quota.plan == .pro else { return nil }
        let remaining = max(0, min(quota.remaining, quota.limit))
        return String(format: L("ai.allowance.pro"), locale: .current, remaining, quota.limit)
    }

    static func renewalText(_ quota: AIStudioQuota?) -> String? {
        guard let date = quota?.resetsAt else { return nil }
        return String(format: L("ai.error.limit.detail"), locale: .current, date.formatted(.dateTime.month(.wide).day()))
    }

    /// Reuses the pending id only for the same picks, so a retry can collect an image the server already made.
    static func requestID(pending: (id: String, selection: AIStudioSelection)?, selection: AIStudioSelection,
                          makeID: () -> String = { UUID().uuidString }) -> String {
        if let pending, pending.selection == selection { return pending.id }
        return makeID()
    }
}

@MainActor @Observable final class AIStudioModel {
    enum Phase: Equatable { case composing, generating, result }
    enum SaveState: Equatable { case idle, saving, saved, failed(AIStudioSaveFailure) }

    var selection: AIStudioSelection
    /// Mirrors `PurchasesService.isPro`; the view keeps it current.
    var isPro = false
    private(set) var phase: Phase = .composing
    private(set) var quota: AIStudioQuota?
    private(set) var failure: AIStudioFailure?
    private(set) var resultImage: UIImage?
    private(set) var saveState: SaveState = .idle
    /// Runs before any server call; the view uses it to make sure RevenueCat knows the Firebase user.
    @ObservationIgnored var prepare: (@MainActor () async -> Void)?
    @ObservationIgnored private var resultData: Data?
    @ObservationIgnored private var pending: (id: String, selection: AIStudioSelection)?
    @ObservationIgnored private let backend: AIStudioBackend?
    @ObservationIgnored private let saver: AIStudioPhotoSaving
    @ObservationIgnored private let log: @MainActor (AIStudioEvent, [String: String]?) -> Void

    init(backend: AIStudioBackend?, saver: AIStudioPhotoSaving = PhotoLibraryAIStudioSaver(),
         selection: AIStudioSelection = AIStudioCatalog.defaultSelection, isPro: Bool = false,
         log: @escaping @MainActor (AIStudioEvent, [String: String]?) -> Void = { AppTelemetry.log($0, $1) }) {
        self.backend = backend
        self.saver = saver
        self.selection = selection
        self.isPro = isPro
        self.log = log
        if backend == nil { failure = .unavailable }
    }

    static func live() -> AIStudioModel { AIStudioModel(backend: AIStudioConfiguration.liveBackend()) }

    var isConfigured: Bool { backend != nil }
    var primaryAction: AIStudioRules.PrimaryAction {
        AIStudioRules.primaryAction(configured: isConfigured, isPro: isPro, quota: quota)
    }
    var allowanceText: String? { isConfigured ? AIStudioRules.allowanceText(isPro: isPro, quota: quota) : nil }

    func select(_ option: AIStudioOption) {
        selection.set(option.id, for: option.kind)
    }

    func opened() { log(.opened, ["configured": isConfigured ? "1" : "0"]) }

    func loadQuota() async {
        guard let backend else { return }
        await prepare?()
        do {
            let latest = try await backend.quota(refresh: isPro)
            quota = latest
            failure = AIStudioRules.standingFailure(configured: true, quota: latest)
        } catch {
            let mapped = AIStudioResponseRules.failure(for: error)
            // The quota call is advisory; only states the user can act on are shown.
            if mapped == .offline || mapped == .busy { failure = mapped }
        }
    }

    func generate() async {
        guard let backend, phase != .generating, primaryAction == .generate, selection.isValid else { return }
        let hadResult = resultImage != nil
        let requested = selection
        let requestID = AIStudioRules.requestID(pending: pending, selection: requested)
        pending = (requestID, requested)
        failure = nil
        phase = .generating
        log(.generateStarted, parameters)
        await prepare?()
        do {
            let generated = try await backend.generate(requested, requestID: requestID, refresh: isPro)
            let image = await Task.detached(priority: .userInitiated) {
                UIImage(data: generated.data)?.preparingForDisplay()
            }.value
            guard let image else { throw AIStudioFailure.invalidResponse }
            pending = nil
            quota = generated.quota
            resultData = generated.data
            resultImage = image
            saveState = .idle
            phase = .result
            log(.generateCompleted, parameters)
        } catch {
            let mapped = AIStudioResponseRules.failure(for: error)
            if !mapped.keepsRequestID { pending = nil }
            if case .quotaReached(let latest) = mapped, let latest { quota = latest }
            failure = mapped
            phase = hadResult ? .result : .composing
            log(.generateFailed, ["reason": mapped.reason])
        }
    }

    func backToPicks() {
        phase = .composing
        failure = AIStudioRules.standingFailure(configured: isConfigured, quota: quota)
    }

    func dismissFailure() { failure = nil }

    func save() async {
        guard let resultData, saveState != .saving else { return }
        saveState = .saving
        do {
            try await saver.save(resultData)
            saveState = .saved
            log(.saved, parameters)
        } catch {
            saveState = .failed(error as? AIStudioSaveFailure ?? .failed)
        }
    }

    func paywallOpened() { log(.paywallOpened, nil) }

    private var parameters: [String: String] {
        ["subject": selection.subject, "style": selection.style, "mood": selection.mood, "depth": selection.depth ? "1" : "0"]
    }
}
