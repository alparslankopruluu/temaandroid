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
    /// Refreshes RevenueCat's customer info and returns whether the user is Pro afterwards.
    @ObservationIgnored var refreshEntitlements: (@MainActor () async -> Bool)?
    @ObservationIgnored private var generation: Task<Void, Never>?
    /// The picks the current result was made from (the pickers may have changed since).
    @ObservationIgnored private var resultSelection: AIStudioSelection?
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

    /// Starts a generation the user can cancel from the generating overlay.
    func startGeneration() {
        guard phase != .generating else { return }
        generation = Task { await generate() }
    }

    /// Stops waiting. The request id is kept, so trying the same picks again collects an image the server finished.
    func cancelGeneration() { generation?.cancel() }

    func generate() async {
        guard let backend, phase != .generating, primaryAction == .generate, selection.isValid else { return }
        let hadResult = resultImage != nil
        let requested = selection
        let requestID = AIStudioRules.requestID(pending: pending, selection: requested)
        pending = (requestID, requested)
        failure = nil
        phase = .generating
        log(.generateStarted, Self.parameters(requested))
        await prepare?()
        do {
            let generated = try await generateCheckingPro(backend, requested, requestID: requestID)
            let image = await Task.detached(priority: .userInitiated) {
                UIImage(data: generated.data)?.preparingForDisplay()
            }.value
            guard let image else { throw AIStudioFailure.invalidResponse }
            pending = nil
            quota = generated.quota
            resultData = generated.data
            resultImage = image
            resultSelection = requested
            saveState = .idle
            phase = .result
            log(.generateCompleted, Self.parameters(requested))
        } catch {
            if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled {
                failure = nil
                phase = hadResult ? .result : .composing
                log(.generateCancelled, Self.parameters(requested))
                return
            }
            let mapped = AIStudioResponseRules.failure(for: error)
            if mapped == .proNotRecognized { log(.proMismatch, nil) }
            if !mapped.keepsRequestID { pending = nil }
            if case .quotaReached(let latest) = mapped, let latest { quota = latest }
            failure = mapped
            phase = hadResult ? .result : .composing
            log(.generateFailed, ["reason": mapped.reason])
        }
    }

    /// A Pro user whom the server does not yet see as Pro: refresh the entitlement once and retry once.
    private func generateCheckingPro(_ backend: AIStudioBackend, _ requested: AIStudioSelection,
                                     requestID: String) async throws -> AIStudioImage {
        do {
            return try await backend.generate(requested, requestID: requestID, refresh: isPro)
        } catch AIStudioFailure.proRequired where isPro {
            // Retry only after a real entitlement refresh; without one the server's answer stands.
            guard let refreshEntitlements else { throw AIStudioFailure.proRequired }
            isPro = await refreshEntitlements()
            guard isPro else { throw AIStudioFailure.proRequired }
            do {
                return try await backend.generate(requested, requestID: requestID, refresh: true)
            } catch AIStudioFailure.proRequired {
                throw AIStudioFailure.proNotRecognized
            }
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
            log(.saved, Self.parameters(resultSelection ?? selection))
        } catch {
            saveState = .failed(error as? AIStudioSaveFailure ?? .failed)
        }
    }

    func paywallOpened() { log(.paywallOpened, nil) }

    private static func parameters(_ selection: AIStudioSelection) -> [String: String] {
        ["subject": selection.subject, "style": selection.style, "mood": selection.mood, "depth": selection.depth ? "1" : "0"]
    }
}
