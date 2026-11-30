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
        let quota = #"{"error":"quota_exceeded","quota":{"plan":"free","limit":2,"used":2,"remaining":0,"resetsAt":null}}"#
        XCTAssertEqual(AIStudioResponseRules.failure(status: 429, body: Data(quota.utf8)),
                       .quotaReached(AIStudioQuota(plan: .free, limit: 2, used: 2, remaining: 0, resetsAt: nil)))
        XCTAssertEqual(AIStudioResponseRules.failure(status: 503, body: Data(#"{"error":"busy"}"#.utf8)), .busy)
        XCTAssertEqual(AIStudioResponseRules.failure(status: 409, body: Data()), .busy)
        XCTAssertEqual(AIStudioResponseRules.failure(status: 401, body: Data()), .unauthorized)
        XCTAssertEqual(AIStudioResponseRules.failure(status: 502, body: Data()), .generationFailed)
        XCTAssertEqual(AIStudioResponseRules.failure(status: 400, body: Data()), .invalidResponse)
        XCTAssertEqual(AIStudioResponseRules.failure(for: URLError(.notConnectedToInternet)), .offline)
        XCTAssertEqual(AIStudioResponseRules.failure(for: URLError(.timedOut)), .busy)
        XCTAssertEqual(AIStudioResponseRules.failure(for: CocoaError(.fileNoSuchFile)), .invalidResponse)
    }

    func testDecodesImageAndQuotaAndRejectsBadPayloads() throws {
        let jpeg = try XCTUnwrap(FakeAIStudioBackend.paint(AIStudioCatalog.defaultSelection, size: CGSize(width: 8, height: 16)))
        let body = #"{"image":"\#(jpeg.base64EncodedString())","contentType":"image/jpeg","width":768,"height":1664,"#
            + #""quota":{"plan":"pro","limit":20,"used":3,"remaining":17,"resetsAt":"2027-01-01T00:00:00.000Z"}}"#
        let image = try AIStudioResponseRules.image(from: Data(body.utf8))
        XCTAssertEqual(image.data, jpeg)
        XCTAssertEqual(image.quota.remaining, 17)
        XCTAssertEqual(image.quota.resetsAt, Date(timeIntervalSince1970: 1_798_761_600))

        let badType = body.replacingOccurrences(of: "image/jpeg", with: "text/html")
        XCTAssertThrowsError(try AIStudioResponseRules.image(from: Data(badType.utf8)))
        XCTAssertThrowsError(try AIStudioResponseRules.image(from: Data(#"{"image":"***","contentType":"image/png"}"#.utf8)))
        let quota = try AIStudioResponseRules.quota(from: Data(#"{"plan":"free","limit":2,"used":1,"remaining":1,"resetsAt":null,"available":false}"#.utf8))
        XCTAssertEqual(quota.available, false)
    }

    // MARK: Pure rules

    func testPrimaryActionFollowsPlanAndAllowance() {
        let free = AIStudioQuota(plan: .free, limit: 2, used: 2, remaining: 0)
        let pro = AIStudioQuota(plan: .pro, limit: 20, used: 20, remaining: 0, resetsAt: Date())
        XCTAssertEqual(AIStudioRules.primaryAction(configured: false, quota: nil), .unavailable)
        XCTAssertEqual(AIStudioRules.primaryAction(configured: true, quota: nil), .generate)
        XCTAssertEqual(AIStudioRules.primaryAction(configured: true, quota: free), .upgrade)
        XCTAssertEqual(AIStudioRules.primaryAction(configured: true, quota: pro), .exhausted)
        XCTAssertEqual(AIStudioRules.standingFailure(configured: true, quota: free), .quotaReached(free))
        var open = AIStudioQuota(plan: .free, limit: 2, used: 0, remaining: 2)
        XCTAssertNil(AIStudioRules.standingFailure(configured: true, quota: open))
        open.available = false
        XCTAssertEqual(AIStudioRules.standingFailure(configured: true, quota: open), .busy)
        XCTAssertEqual(AIStudioRules.standingFailure(configured: false, quota: nil), .unavailable)
    }

    func testAllowanceTextUsesBothNumbers() throws {
        let text = try XCTUnwrap(AIStudioRules.allowanceText(AIStudioQuota(plan: .pro, limit: 20, used: 3, remaining: 17)))
        XCTAssertTrue(text.contains("17") && text.contains("20"), text)
        XCTAssertNil(AIStudioRules.allowanceText(nil))
    }

    // MARK: View model

    @MainActor func testFreeUserGeneratesTwiceThenIsOfferedPro() async {
        var events: [AIStudioEvent] = []
        let backend = FakeAIStudioBackend()
        let model = AIStudioModel(backend: backend, saver: FakeAIStudioSaver(), log: { event, _ in events.append(event) })
        await model.loadQuota()
        XCTAssertEqual(model.quota?.remaining, 2)
        await model.generate()
        XCTAssertEqual(model.phase, .result)
        XCTAssertNotNil(model.resultImage)
        await model.generate()
        XCTAssertEqual(model.quota?.remaining, 0)
        XCTAssertEqual(model.primaryAction, .upgrade)
        await model.generate()
        let requests = await backend.requests.count
        XCTAssertEqual(requests, 2)
        model.backToPicks()
        XCTAssertEqual(model.failure, .quotaReached(model.quota))
        XCTAssertEqual(events.filter { $0 == .generateCompleted }.count, 2)
    }

    @MainActor func testFailuresShowStateAndKeepAnEarlierResult() async {
        let backend = FakeAIStudioBackend(plan: .pro)
        let model = AIStudioModel(backend: backend, saver: FakeAIStudioSaver(), log: { _, _ in })
        await backend.setScript(.fail(.busy))
        await model.generate()
        XCTAssertEqual(model.phase, .composing)
        XCTAssertEqual(model.failure, .busy)
        await backend.setScript(.succeed)
        await model.generate()
        XCTAssertEqual(model.phase, .result)
        XCTAssertNil(model.failure)
        await backend.setScript(.fail(.offline))
        await model.generate()
        XCTAssertEqual(model.phase, .result, "an unsaved wallpaper must not disappear")
        XCTAssertEqual(model.failure, .offline)
    }

    @MainActor func testServerQuotaRejectionUpdatesTheAllowance() async {
        let latest = AIStudioQuota(plan: .free, limit: 2, used: 2, remaining: 0)
        let backend = FakeAIStudioBackend(script: .fail(.quotaReached(latest)))
        let model = AIStudioModel(backend: backend, saver: FakeAIStudioSaver(), log: { _, _ in })
        await model.generate()
        XCTAssertEqual(model.quota, latest)
        XCTAssertEqual(model.primaryAction, .upgrade)
    }

    @MainActor func testUnconfiguredStudioReportsUnavailable() async {
        let model = AIStudioModel(backend: nil, saver: FakeAIStudioSaver(), log: { _, _ in })
        XCTAssertEqual(model.failure, .unavailable)
        XCTAssertEqual(model.primaryAction, .unavailable)
        await model.generate()
        XCTAssertEqual(model.phase, .composing)
    }

    @MainActor func testSaveWritesTheGeneratedBytesAndReportsPermission() async {
        let saver = FakeAIStudioSaver()
        let model = AIStudioModel(backend: FakeAIStudioBackend(), saver: saver, log: { _, _ in })
        await model.generate()
        await model.save()
        XCTAssertEqual(model.saveState, .saved)
        let saved = await saver.saved.count
        XCTAssertEqual(saved, 1)

        let denied = AIStudioModel(backend: FakeAIStudioBackend(), saver: FakeAIStudioSaver(failure: .permission), log: { _, _ in })
        await denied.generate()
        await denied.save()
        XCTAssertEqual(denied.saveState, .failed(.permission))
    }

    // MARK: HTTP client

    func testHTTPClientSendsIdsWithBearerTokenAndRefreshesOnce() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AIStudioStubProtocol.self]
        let session = URLSession(configuration: configuration)
        let tokens = StubTokens()
        let backend = HTTPAIStudioBackend(baseURL: try XCTUnwrap(URL(string: "https://ai.example.com")), tokens: tokens, session: session)
        let jpeg = try XCTUnwrap(FakeAIStudioBackend.paint(AIStudioCatalog.defaultSelection, size: CGSize(width: 8, height: 16)))
        AIStudioStubProtocol.reset { request, attempt in
            if attempt == 0 { return (401, Data(#"{"error":"unauthorized"}"#.utf8)) }
            let body = #"{"image":"\#(jpeg.base64EncodedString())","contentType":"image/jpeg","quota":{"plan":"free","limit":2,"used":1,"remaining":1,"resetsAt":null}}"#
            return (200, Data(body.utf8))
        }
        let image = try await backend.generate(AIStudioSelection(subject: "koi", style: "papercut", mood: "calm", depth: false))
        XCTAssertEqual(image.quota.remaining, 1)
        let requests = AIStudioStubProtocol.requests
        XCTAssertEqual(requests.count, 2)
        XCTAssertEqual(requests.map { $0.url?.path() }, ["/v1/generate", "/v1/generate"])
        XCTAssertEqual(requests.map { $0.value(forHTTPHeaderField: "Authorization") }, ["Bearer token-0", "Bearer token-1"])
        let sent = try XCTUnwrap(AIStudioStubProtocol.bodies.last)
        XCTAssertEqual(try JSONDecoder().decode(AIStudioSelection.self, from: sent),
                       AIStudioSelection(subject: "koi", style: "papercut", mood: "calm", depth: false))
    }

    // MARK: Renders

    @MainActor func testRenderMainAndResultScreens() async throws {
        guard let directory = ProcessInfo.processInfo.environment["AI_RENDER_DIR"], !directory.isEmpty else {
            throw XCTSkip("Set TEST_RUNNER_AI_RENDER_DIR to write renders.")
        }
        let output = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        UserDefaults.standard.set(true, forKey: "demo-clock")
        defer { UserDefaults.standard.removeObject(forKey: "demo-clock") }
        let purchases = PurchasesService()

        let main = AIStudioModel(backend: FakeAIStudioBackend(), saver: FakeAIStudioSaver(), log: { _, _ in })
        await main.loadQuota()
        try await render(AIStudioView(model: main).environment(purchases), to: output.appending(path: "ai-studio-main.png"))

        let result = AIStudioModel(backend: FakeAIStudioBackend(plan: .pro, used: 4), saver: FakeAIStudioSaver(),
                                   selection: AIStudioSelection(subject: "nebula", style: "painting", mood: "dreamy", depth: true),
                                   log: { _, _ in })
        await result.generate()
        try await render(AIStudioView(model: result).environment(purchases), to: output.appending(path: "ai-studio-result.png"))

        let quota = AIStudioModel(backend: FakeAIStudioBackend(used: 2), saver: FakeAIStudioSaver(), log: { _, _ in })
        await quota.loadQuota()
        try await render(AIStudioView(model: quota).environment(purchases), to: output.appending(path: "ai-studio-quota.png"))

        let offline = AIStudioModel(backend: nil, saver: FakeAIStudioSaver(), log: { _, _ in })
        try await render(AIStudioView(model: offline).environment(purchases), to: output.appending(path: "ai-studio-unavailable.png"))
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
    typealias Handler = @Sendable (URLRequest, Int) -> (Int, Data)
    private static let lock = NSLock()
    nonisolated(unsafe) private static var handler: Handler?
    nonisolated(unsafe) private(set) static var requests: [URLRequest] = []
    nonisolated(unsafe) private(set) static var bodies: [Data] = []

    static func reset(_ handler: @escaping Handler) {
        lock.withLock {
            self.handler = handler
            requests = []
            bodies = []
        }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let body = request.httpBody ?? request.httpBodyStream.map(Self.read) ?? Data()
        let (attempt, handler) = Self.lock.withLock { () -> (Int, Handler?) in
            Self.requests.append(request)
            Self.bodies.append(body)
            return (Self.requests.count - 1, Self.handler)
        }
        let (status, data) = handler?(request, attempt) ?? (500, Data())
        let response = HTTPURLResponse(url: request.url ?? URL(fileURLWithPath: "/"), statusCode: status, httpVersion: nil, headerFields: nil)
        if let response { client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed) }
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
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
