import SwiftUI
import XCTest
@testable import ScreenMotion

final class AIStudioTests: XCTestCase {
    // MARK: Catalog

    func testCatalogMeetsSizeFloorAndMatchesWorkerTables() throws {
        XCTAssertGreaterThanOrEqual(AIStudioCatalog.subjects.count, 10)
        XCTAssertGreaterThanOrEqual(AIStudioCatalog.styles.count, 6)
        XCTAssertGreaterThanOrEqual(AIStudioCatalog.moods.count, 6)
        let source = try String(contentsOf: Self.repoRoot.appending(path: "ai-worker/src/prompts.js"), encoding: .utf8)
        XCTAssertEqual(AIStudioCatalog.subjects.map(\.id), Self.ids(in: source, table: "SUBJECTS"))
        XCTAssertEqual(AIStudioCatalog.styles.map(\.id), Self.ids(in: source, table: "STYLES"))
        XCTAssertEqual(AIStudioCatalog.moods.map(\.id), Self.ids(in: source, table: "MOODS"))
        XCTAssertTrue(AIStudioCatalog.defaultSelection.isValid)
    }

    func testEveryOptionHasALocalizedTitleAndSymbol() {
        for kind in [AIStudioOption.Kind.subject, .style, .mood] {
            for option in AIStudioCatalog.options(kind) {
                XCTAssertNotEqual(option.title, option.titleKey, option.titleKey)
                XCTAssertNotNil(UIImage(systemName: option.symbol), option.symbol)
            }
        }
    }

    func testSelectionEncodesOnlyIdsAndTheDepthFlag() throws {
        let selection = AIStudioSelection(subject: "fox", style: "watercolor", mood: "golden", depth: true)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(selection)) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["subject", "style", "mood", "depth"])
        XCTAssertFalse(AIStudioSelection(subject: "a dragon", style: "photo", mood: "calm", depth: false).isValid)
    }

    // MARK: Configuration and response rules

    func testBaseURLRequiresHTTPSAndIsOffWhenEmpty() {
        XCTAssertNil(AIStudioConfiguration.baseURL(from: nil))
        XCTAssertNil(AIStudioConfiguration.baseURL(from: ""))
        XCTAssertNil(AIStudioConfiguration.baseURL(from: "  "))
        XCTAssertNil(AIStudioConfiguration.baseURL(from: "http://ai.example.com"))
        XCTAssertNil(AIStudioConfiguration.baseURL(from: "https://ai.example.com?x=1"))
        XCTAssertNil(AIStudioConfiguration.baseURL(from: "https://user:pass@ai.example.com"))
        XCTAssertNil(AIStudioConfiguration.baseURL(from: 42))
        XCTAssertEqual(AIStudioConfiguration.baseURL(from: " https://screenmotion-ai.example.workers.dev ")?.host(),
                       "screenmotion-ai.example.workers.dev")
    }

    func testStatusCodesMapToClearStates() {
        let quota = #"{"error":"quota_exceeded","quota":{"plan":"pro","limit":20,"used":20,"remaining":0,"resetsAt":null}}"#
        XCTAssertEqual(AIStudioResponseRules.failure(status: 429, body: Data(quota.utf8)),
                       .quotaReached(AIStudioQuota(plan: .pro, limit: 20, used: 20, remaining: 0, resetsAt: nil)))
        XCTAssertEqual(AIStudioResponseRules.failure(status: 403, body: Data(#"{"error":"pro_required"}"#.utf8)), .proRequired)
        XCTAssertEqual(AIStudioResponseRules.failure(status: 403, body: Data(#"{"error":"forbidden"}"#.utf8)), .unauthorized)
        XCTAssertEqual(AIStudioResponseRules.failure(status: 429, body: Data(#"{"error":"rate_limited"}"#.utf8)), .busy)
        XCTAssertEqual(AIStudioResponseRules.failure(status: 503, body: Data(#"{"error":"busy"}"#.utf8)), .busy)
        XCTAssertEqual(AIStudioResponseRules.failure(status: 409, body: Data()), .inProgress)
        XCTAssertEqual(AIStudioResponseRules.failure(status: 401, body: Data()), .unauthorized)
        XCTAssertEqual(AIStudioResponseRules.failure(status: 502, body: Data()), .generationFailed)
        XCTAssertEqual(AIStudioResponseRules.failure(status: 422, body: Data(#"{"error":"retry_limit"}"#.utf8)), .generationFailed)
        XCTAssertEqual(AIStudioResponseRules.failure(status: 400, body: Data()), .invalidResponse)
        XCTAssertEqual(AIStudioResponseRules.failure(for: URLError(.notConnectedToInternet)), .offline)
        XCTAssertEqual(AIStudioResponseRules.failure(for: URLError(.timedOut)), .busy)
        XCTAssertEqual(AIStudioResponseRules.failure(for: CocoaError(.fileNoSuchFile)), .invalidResponse)
        XCTAssertTrue(AIStudioResponseRules.shouldRetry(.busy))
        XCTAssertTrue(AIStudioResponseRules.shouldRetry(.invalidResponse))
        XCTAssertFalse(AIStudioResponseRules.shouldRetry(.proRequired))
        XCTAssertFalse(AIStudioResponseRules.shouldRetry(.generationFailed))
    }

    func testDecodesImageAndQuotaAndRejectsBadPayloads() throws {
        let jpeg = try XCTUnwrap(FakeAIStudioBackend.paint(AIStudioCatalog.defaultSelection, size: CGSize(width: 8, height: 16)))
        let body = #"{"image":"\#(jpeg.base64EncodedString())","contentType":"image/jpeg","width":880,"height":1904,"#
            + #""quota":{"plan":"pro","limit":20,"used":3,"remaining":17,"resetsAt":"2027-01-01T00:00:00.000Z"}}"#
        let image = try AIStudioResponseRules.image(from: Data(body.utf8))
        XCTAssertEqual(image.data, jpeg)
        XCTAssertEqual(image.quota.remaining, 17)
        XCTAssertEqual(image.quota.resetsAt, Date(timeIntervalSince1970: 1_798_761_600))
        let badType = body.replacingOccurrences(of: "image/jpeg", with: "text/html")
        XCTAssertThrowsError(try AIStudioResponseRules.image(from: Data(badType.utf8)))
        XCTAssertThrowsError(try AIStudioResponseRules.image(from: Data(#"{"image":"***","contentType":"image/png"}"#.utf8)))
        let quota = try AIStudioResponseRules.quota(from: Data(#"{"plan":"free","limit":0,"used":0,"remaining":0,"resetsAt":null,"available":false}"#.utf8))
        XCTAssertEqual(quota.plan, .free)
        XCTAssertEqual(quota.available, false)
    }

    // MARK: Pure rules

    func testGenerationIsProOnly() {
        let exhausted = AIStudioQuota(plan: .pro, limit: 20, used: 20, remaining: 0, resetsAt: Date())
        let free = AIStudioQuota(plan: .free, limit: 0, used: 0, remaining: 0)
        XCTAssertEqual(AIStudioRules.primaryAction(configured: false, isPro: true, quota: nil), .unavailable)
        XCTAssertEqual(AIStudioRules.primaryAction(configured: true, isPro: false, quota: nil), .upgrade)
        XCTAssertEqual(AIStudioRules.primaryAction(configured: true, isPro: false, quota: free), .upgrade)
        XCTAssertEqual(AIStudioRules.primaryAction(configured: true, isPro: true, quota: nil), .generate)
        XCTAssertEqual(AIStudioRules.primaryAction(configured: true, isPro: true, quota: free), .generate,
                       "a fresh buyer is let through; the server re-checks with refresh=1")
        XCTAssertEqual(AIStudioRules.primaryAction(configured: true, isPro: true, quota: exhausted), .exhausted)
        XCTAssertEqual(AIStudioRules.standingFailure(configured: true, quota: exhausted), .quotaReached(exhausted))
        XCTAssertNil(AIStudioRules.standingFailure(configured: true, quota: free))
        var open = AIStudioQuota(plan: .pro, limit: 20, used: 0, remaining: 20)
        XCTAssertNil(AIStudioRules.standingFailure(configured: true, quota: open))
        open.available = false
        XCTAssertEqual(AIStudioRules.standingFailure(configured: true, quota: open), .busy)
        XCTAssertEqual(AIStudioRules.standingFailure(configured: false, quota: nil), .unavailable)
    }

    func testAllowanceText() throws {
        let text = try XCTUnwrap(AIStudioRules.allowanceText(isPro: true, quota: AIStudioQuota(plan: .pro, limit: 20, used: 3, remaining: 17)))
        XCTAssertTrue(text.contains("17") && text.contains("20"), text)
        XCTAssertEqual(AIStudioRules.allowanceText(isPro: false, quota: nil), L("ai.pro.note"))
        XCTAssertNil(AIStudioRules.allowanceText(isPro: true, quota: nil))
    }

    func testRequestIDIsReusedOnlyForTheSamePicks() {
        let picks = AIStudioCatalog.defaultSelection
        var other = picks
        other.depth.toggle()
        XCTAssertEqual(AIStudioRules.requestID(pending: ("kept", picks), selection: picks, makeID: { "new" }), "kept")
        XCTAssertEqual(AIStudioRules.requestID(pending: ("kept", picks), selection: other, makeID: { "new" }), "new")
        XCTAssertEqual(AIStudioRules.requestID(pending: nil, selection: picks, makeID: { "new" }), "new")
    }

    // MARK: View model

    @MainActor private func model(_ backend: FakeAIStudioBackend?, isPro: Bool = true, saver: FakeAIStudioSaver = FakeAIStudioSaver(),
                                  selection: AIStudioSelection = AIStudioCatalog.defaultSelection) -> AIStudioModel {
        let model = AIStudioModel(backend: backend, saver: saver, selection: selection, isPro: isPro, log: { _, _ in })
        model.prepare = {}
        return model
    }

    @MainActor func testUserWithoutProCanChoosePicksButIsOfferedProOnGenerate() async {
        let backend = FakeAIStudioBackend(isPro: false)
        let model = model(backend, isPro: false)
        await model.loadQuota()
        model.select(AIStudioCatalog.subjects[2])
        XCTAssertEqual(model.selection.subject, AIStudioCatalog.subjects[2].id)
        XCTAssertEqual(model.primaryAction, .upgrade)
        XCTAssertNil(model.failure)
        await model.generate()
        let calls = await backend.requestIDs.count
        XCTAssertEqual(calls, 0, "no server call without Pro")
        XCTAssertEqual(model.phase, .composing)
    }

    @MainActor func testServerProRequiredIsShownAsAnUpgrade() async {
        let backend = FakeAIStudioBackend(isPro: false)
        let model = model(backend, isPro: true) // the app thinks Pro, the server disagrees
        await model.generate()
        XCTAssertEqual(model.failure, .proRequired)
        let refresh = await backend.refreshFlags
        XCTAssertEqual(refresh, [true])
    }

    @MainActor func testProUserGeneratesAndTheAllowanceCountsDown() async {
        var events: [AIStudioEvent] = []
        let backend = FakeAIStudioBackend(used: 19)
        let model = AIStudioModel(backend: backend, saver: FakeAIStudioSaver(), isPro: true, log: { event, _ in events.append(event) })
        model.prepare = {}
        await model.loadQuota()
        XCTAssertEqual(model.quota?.remaining, 1)
        await model.generate()
        XCTAssertEqual(model.phase, .result)
        XCTAssertNotNil(model.resultImage)
        XCTAssertEqual(model.primaryAction, .exhausted)
        model.backToPicks()
        XCTAssertEqual(model.failure, .quotaReached(model.quota))
        XCTAssertEqual(events.filter { $0 == .generateCompleted }.count, 1)
    }

    @MainActor func testIdentityIsEstablishedBeforeEveryServerCall() async {
        var prepared = 0
        let model = model(FakeAIStudioBackend())
        model.prepare = { prepared += 1 }
        await model.loadQuota()
        await model.generate()
        XCTAssertEqual(prepared, 2)
    }

    @MainActor func testARetryAfterALostAnswerReusesTheRequestID() async {
        let backend = FakeAIStudioBackend()
        let model = model(backend)
        await backend.setScript(.fail(.offline))
        await model.generate()
        XCTAssertEqual(model.failure, .offline)
        await backend.setScript(.succeed)
        await model.generate()
        XCTAssertEqual(model.phase, .result)
        model.selection.depth.toggle()
        await model.generate()
        let ids = await backend.requestIDs
        XCTAssertEqual(ids.count, 3)
        XCTAssertEqual(ids[0], ids[1], "same picks after a lost answer keep the id")
        XCTAssertNotEqual(ids[1], ids[2], "a finished request is never reused")
    }

    @MainActor func testFailuresShowStateAndKeepAnEarlierResult() async {
        let backend = FakeAIStudioBackend()
        let model = model(backend)
        await backend.setScript(.fail(.busy))
        await model.generate()
        XCTAssertEqual(model.phase, .composing)
        XCTAssertEqual(model.failure, .busy)
        await backend.setScript(.succeed)
        await model.generate()
        XCTAssertEqual(model.phase, .result)
        XCTAssertNil(model.failure)
        model.selection.mood = "golden"
        await backend.setScript(.fail(.generationFailed))
        await model.generate()
        XCTAssertEqual(model.phase, .result, "an unsaved wallpaper must not disappear")
        XCTAssertEqual(model.failure, .generationFailed)
    }

    @MainActor func testProUserTheServerDoesNotKnowIsRefreshedOnceAndRetried() async {
        let backend = FakeAIStudioBackend(isPro: false)
        var events: [AIStudioEvent] = []
        let model = AIStudioModel(backend: backend, saver: FakeAIStudioSaver(), isPro: true, log: { event, _ in events.append(event) })
        model.prepare = {}
        var refreshes = 0
        model.refreshEntitlements = { refreshes += 1; await backend.setPro(true); return true }
        await model.generate()
        XCTAssertEqual(model.phase, .result)
        XCTAssertEqual(refreshes, 1)
        let ids = await backend.requestIDs
        XCTAssertEqual(ids.count, 2)
        XCTAssertEqual(Set(ids).count, 1, "the retry reuses the request id")
        XCTAssertFalse(events.contains(.proMismatch))
    }

    @MainActor func testPersistentProMismatchOffersRestoreAndIsLogged() async {
        let backend = FakeAIStudioBackend(isPro: false)
        var events: [AIStudioEvent] = []
        let model = AIStudioModel(backend: backend, saver: FakeAIStudioSaver(), isPro: true, log: { event, _ in events.append(event) })
        model.prepare = {}
        model.refreshEntitlements = { true }
        await model.generate()
        XCTAssertEqual(model.failure, .proNotRecognized)
        XCTAssertTrue(events.contains(.proMismatch))
        let attempts = await backend.requestIDs.count
        XCTAssertEqual(attempts, 2, "one retry, never more")
    }

    @MainActor func testTelemetryLogsTheRequestedPicksNotTheCurrentOnes() async throws {
        let backend = FakeAIStudioBackend(delay: .milliseconds(200))
        var logged: [(AIStudioEvent, [String: String]?)] = []
        let requested = AIStudioSelection(subject: "koi", style: "papercut", mood: "calm", depth: false)
        let model = AIStudioModel(backend: backend, saver: FakeAIStudioSaver(), selection: requested, isPro: true,
                                  log: { logged.append(($0, $1)) })
        model.prepare = {}
        let running = Task { await model.generate() }
        try await Task.sleep(for: .milliseconds(50))
        model.selection = AIStudioSelection(subject: "fox", style: "anime", mood: "golden", depth: true)
        await running.value
        await model.save()
        for event in [AIStudioEvent.generateStarted, .generateCompleted, .saved] {
            let parameters = try XCTUnwrap(logged.last { $0.0 == event }?.1, "\(event)")
            XCTAssertEqual(parameters["subject"], "koi", "\(event)")
            XCTAssertEqual(parameters["mood"], "calm", "\(event)")
        }
    }

    @MainActor func testCancelStopsWaitingAndKeepsTheRequestID() async throws {
        let backend = FakeAIStudioBackend(delay: .seconds(5))
        var events: [AIStudioEvent] = []
        let model = AIStudioModel(backend: backend, saver: FakeAIStudioSaver(), isPro: true, log: { event, _ in events.append(event) })
        model.prepare = {}
        model.startGeneration()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(model.phase, .generating)
        model.cancelGeneration()
        for _ in 0..<50 where model.phase == .generating { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(model.phase, .composing)
        XCTAssertNil(model.failure)
        XCTAssertTrue(events.contains(.generateCancelled))
    }

    func testClientWaitsAtMostTwoAttemptsOf45Seconds() throws {
        let backend = HTTPAIStudioBackend(baseURL: try XCTUnwrap(URL(string: "https://ai.example.com")), tokens: StubTokens())
        XCTAssertEqual(backend.attempts, 2)
        XCTAssertEqual(backend.generateTimeout, 45)
    }

    @MainActor func testUnconfiguredStudioReportsUnavailable() async {
        let model = model(nil)
        XCTAssertEqual(model.failure, .unavailable)
        XCTAssertEqual(model.primaryAction, .unavailable)
        await model.generate()
        XCTAssertEqual(model.phase, .composing)
    }

    @MainActor func testSaveWritesTheGeneratedBytesAndReportsPermission() async {
        let saver = FakeAIStudioSaver()
        let model = model(FakeAIStudioBackend(), saver: saver)
        await model.generate()
        await model.save()
        XCTAssertEqual(model.saveState, .saved)
        let saved = await saver.saved.count
        XCTAssertEqual(saved, 1)
        let denied = self.model(FakeAIStudioBackend(), saver: FakeAIStudioSaver(failure: .permission))
        await denied.generate()
        await denied.save()
        XCTAssertEqual(denied.saveState, .failed(.permission))
    }

    // MARK: HTTP client

    private func stubbedBackend(attempts: Int = 3) throws -> HTTPAIStudioBackend {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AIStudioStubProtocol.self]
        var backend = HTTPAIStudioBackend(baseURL: try XCTUnwrap(URL(string: "https://ai.example.com")), tokens: StubTokens(),
                                          session: URLSession(configuration: configuration))
        backend.attempts = attempts
        backend.retryDelay = .zero
        return backend
    }

    private func imageBody() throws -> Data {
        let jpeg = try XCTUnwrap(FakeAIStudioBackend.paint(AIStudioCatalog.defaultSelection, size: CGSize(width: 8, height: 16)))
        return Data(#"{"image":"\#(jpeg.base64EncodedString())","contentType":"image/jpeg","quota":{"plan":"pro","limit":20,"used":1,"remaining":19,"resetsAt":null}}"#.utf8)
    }

    private func requestIDs() -> [String?] {
        AIStudioStubProtocol.bodies.map { body in
            ((try? JSONSerialization.jsonObject(with: body)) as? [String: Any])?["requestId"] as? String
        }
    }

    func testHTTPClientSendsIdsWithBearerTokenAndRefreshesTokenOnce() async throws {
        let backend = try stubbedBackend()
        let success = try imageBody()
        AIStudioStubProtocol.reset { _, attempt in
            attempt == 0 ? .status(401, Data(#"{"error":"unauthorized"}"#.utf8)) : .status(200, success)
        }
        let image = try await backend.generate(AIStudioSelection(subject: "koi", style: "papercut", mood: "calm", depth: false),
                                               requestID: "11111111-2222-3333-4444-555555555555", refresh: true)
        XCTAssertEqual(image.quota.remaining, 19)
        let requests = AIStudioStubProtocol.requests
        XCTAssertEqual(requests.map { $0.url?.path() }, ["/v1/generate", "/v1/generate"])
        XCTAssertEqual(requests.first?.url?.query(), "refresh=1")
        XCTAssertEqual(requests.map { $0.value(forHTTPHeaderField: "Authorization") }, ["Bearer token-0", "Bearer token-1"])
        let sent = try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(AIStudioStubProtocol.bodies.last)) as? [String: Any])
        XCTAssertEqual(Set(sent.keys), ["subject", "style", "mood", "depth", "requestId"])
        XCTAssertEqual(sent["requestId"] as? String, "11111111-2222-3333-4444-555555555555")
    }

    func testHTTPClientRetriesTimeoutsAndUnreadableAnswersWithTheSameRequestID() async throws {
        let backend = try stubbedBackend()
        let success = try imageBody()
        AIStudioStubProtocol.reset { _, attempt in
            switch attempt {
            case 0: .error(URLError(.timedOut))
            case 1: .status(200, Data("{\"image\":".utf8)) // cut off mid-answer
            default: .status(200, success)
            }
        }
        _ = try await backend.generate(AIStudioCatalog.defaultSelection, requestID: "retry-0000000000000000", refresh: false)
        XCTAssertEqual(requestIDs(), Array(repeating: "retry-0000000000000000", count: 3))
    }

    func testHTTPClientStopsAfterTheAttemptLimitAndNeverRetriesProRequired() async throws {
        let backend = try stubbedBackend(attempts: 2)
        AIStudioStubProtocol.reset { _, _ in .status(409, Data(#"{"error":"in_progress"}"#.utf8)) }
        do {
            _ = try await backend.generate(AIStudioCatalog.defaultSelection, requestID: "limit-0000000000000000", refresh: false)
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? AIStudioFailure, .inProgress)
        }
        XCTAssertEqual(AIStudioStubProtocol.requests.count, 2)
        AIStudioStubProtocol.reset { _, _ in .status(403, Data(#"{"error":"pro_required"}"#.utf8)) }
        do {
            _ = try await backend.generate(AIStudioCatalog.defaultSelection, requestID: "pro-00000000000000000", refresh: false)
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? AIStudioFailure, .proRequired)
        }
        XCTAssertEqual(AIStudioStubProtocol.requests.count, 1)
    }

    // MARK: Renders

    @MainActor func testRenderScreens() async throws {
        guard let directory = ProcessInfo.processInfo.environment["AI_RENDER_DIR"], !directory.isEmpty else {
            throw XCTSkip("Set TEST_RUNNER_AI_RENDER_DIR to write renders.")
        }
        let output = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        UserDefaults.standard.set(true, forKey: "demo-clock")
        defer { UserDefaults.standard.removeObject(forKey: "demo-clock") }
        let purchases = PurchasesService()

        let free = model(FakeAIStudioBackend(isPro: false), isPro: false)
        await free.loadQuota()
        try await render(AIStudioView(model: free, proOverride: false).environment(purchases), to: output.appending(path: "ai-studio-main.png"))

        let pro = model(FakeAIStudioBackend(used: 4))
        await pro.loadQuota()
        try await render(AIStudioView(model: pro, proOverride: true).environment(purchases), to: output.appending(path: "ai-studio-main-pro.png"))

        let result = model(FakeAIStudioBackend(used: 4), selection: AIStudioSelection(subject: "nebula", style: "painting", mood: "dreamy", depth: true))
        await result.generate()
        try await render(AIStudioView(model: result, proOverride: true).environment(purchases), to: output.appending(path: "ai-studio-result.png"))

        let limit = model(FakeAIStudioBackend(used: 20))
        await limit.loadQuota()
        try await render(AIStudioView(model: limit, proOverride: true).environment(purchases), to: output.appending(path: "ai-studio-limit.png"))

        let off = model(nil)
        try await render(AIStudioView(model: off, proOverride: true).environment(purchases), to: output.appending(path: "ai-studio-unavailable.png"))
    }

    @MainActor private func render(_ view: some View, to url: URL) async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        window.windowLevel = .alert + 1
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(900))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        try XCTUnwrap(image.pngData()).write(to: url)
        window.isHidden = true
    }

    // MARK: Helpers

    private static let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    private static func ids(in source: String, table: String) -> [String] {
        guard let start = source.range(of: "export const \(table) = Object.freeze({"),
              let end = source.range(of: "});", range: start.upperBound..<source.endIndex) else { return [] }
        return source[start.upperBound..<end.lowerBound].split(separator: "\n").compactMap { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard let colon = trimmed.firstIndex(of: ":") else { return nil }
            let key = String(trimmed[..<colon])
            return key.allSatisfy(\.isLetter) && !key.isEmpty ? key : nil
        }
    }
}

private actor StubTokens: AIStudioTokenProvider {
    private var issued = 0
    func idToken(forceRefresh: Bool) async throws -> String {
        defer { issued += 1 }
        return "token-\(issued)"
    }
}

private final class AIStudioStubProtocol: URLProtocol {
    enum Reply: Sendable {
        case status(Int, Data)
        case error(URLError)
    }
    typealias Handler = @Sendable (URLRequest, Int) -> Reply
    private static let lock = NSLock()
    nonisolated(unsafe) private static var handler: Handler?
    nonisolated(unsafe) private static var storedRequests: [URLRequest] = []
    nonisolated(unsafe) private static var storedBodies: [Data] = []

    static var requests: [URLRequest] { lock.withLock { storedRequests } }
    static var bodies: [Data] { lock.withLock { storedBodies } }

    static func reset(_ handler: @escaping Handler) {
        lock.withLock {
            self.handler = handler
            storedRequests = []
            storedBodies = []
        }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let body = request.httpBody ?? request.httpBodyStream.map(Self.read) ?? Data()
        let (attempt, handler) = Self.lock.withLock { () -> (Int, Handler?) in
            Self.storedRequests.append(request)
            Self.storedBodies.append(body)
            return (Self.storedRequests.count - 1, Self.handler)
        }
        switch handler?(request, attempt) ?? .status(500, Data()) {
        case .error(let error):
            client?.urlProtocol(self, didFailWithError: error)
        case .status(let status, let data):
            let response = HTTPURLResponse(url: request.url ?? URL(fileURLWithPath: "/"), statusCode: status, httpVersion: nil, headerFields: nil)
            if let response { client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed) }
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}

    private static func read(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
