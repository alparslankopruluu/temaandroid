import SwiftUI
import XCTest
@testable import ScreenMotion

final class IconThemesTests: XCTestCase {
    // MARK: App table

    @MainActor func testTableCoversEveryPackIconAndFitsTheQueryLimit() {
        XCTAssertEqual(IconThemeAppTable.candidates.count, IconExportService.count)
        XCTAssertTrue(IconThemeAppTable.candidates.allSatisfy { !$0.isEmpty })
        let schemes = IconThemeAppTable.querySchemes
        XCTAssertLessThanOrEqual(schemes.count, 50, "LSApplicationQueriesSchemes is capped at 50")
        XCTAssertEqual(Set(schemes).count, schemes.count)
        for slot in IconThemeAppTable.candidates {
            XCTAssertEqual(Set(slot.map(\.bundleID)).count, slot.count)
            for app in slot where app.scheme != nil { XCTAssertNotNil(app.launchURL, app.bundleID) }
        }
    }

    func testAvailabilityUsesCanOpenOnlyForDeclaredSchemes() {
        let declared: Set<String> = ["spotify", "music"]
        XCTAssertEqual(IconThemeAvailability.resolve(scheme: "spotify", declaredSchemes: declared) { _ in true }, .installed)
        XCTAssertEqual(IconThemeAvailability.resolve(scheme: "music", declaredSchemes: declared) { _ in false }, .missing)
        XCTAssertEqual(IconThemeAvailability.resolve(scheme: "instagram", declaredSchemes: declared) { _ in XCTFail("not declared"); return true }, .unknown)
        XCTAssertEqual(IconThemeAvailability.resolve(scheme: nil, declaredSchemes: declared) { _ in true }, .needsShortcuts)
        XCTAssertFalse(IconThemeAvailability.missing.isSelectable)
        XCTAssertFalse(IconThemeAvailability.needsShortcuts.isSelectable)
    }

    func testDefaultChoiceNeverPicksAMissingApp() {
        let music = IconThemeApp.apple("com.apple.Music", "icon.6", "music")
        let spotify = IconThemeApp.other("com.spotify.client", "Spotify", "spotify")
        let candidates = [music, spotify]
        XCTAssertEqual(iconThemeDefaultChoice(candidates) { $0 == spotify ? .installed : .missing }, spotify)
        XCTAssertEqual(iconThemeDefaultChoice(candidates) { _ in .unknown }, music, "Apple apps ship on the device")
        XCTAssertNil(iconThemeDefaultChoice([spotify]) { _ in .unknown }, "unchecked third-party apps start unselected")
        XCTAssertNil(iconThemeDefaultChoice(candidates) { _ in .missing })
    }

    // MARK: Profile builder

    func testProfileIsAValidWebClipProfileWithStableIdentifiers() throws {
        let clips = [Self.clip(slot: 6, scheme: "spotify", bundle: "com.spotify.client"), Self.clip(slot: 1, scheme: "sms", bundle: "com.apple.MobileSMS")]
        let data = try IconThemeProfileBuilder().build(clips: clips, text: Self.text)
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        XCTAssertEqual(plist["PayloadType"] as? String, "Configuration")
        XCTAssertEqual(plist["PayloadIdentifier"] as? String, "com.screenmotion.studio.icontheme")
        XCTAssertEqual(plist["PayloadDisplayName"] as? String, "Icons")
        XCTAssertEqual((plist["ConsentText"] as? [String: String])?["default"], "Only icons")
        let payloads = try XCTUnwrap(plist["PayloadContent"] as? [[String: Any]])
        XCTAssertEqual(payloads.count, 2)
        let first = payloads[0]
        XCTAssertEqual(first["PayloadType"] as? String, "com.apple.webClip.managed")
        XCTAssertEqual(first["PayloadIdentifier"] as? String, "com.screenmotion.studio.icontheme.clip.1")
        XCTAssertEqual(first["URL"] as? String, "sms://")
        XCTAssertEqual(first["Label"] as? String, "App 1")
        XCTAssertEqual(first["TargetApplicationBundleIdentifier"] as? String, "com.apple.MobileSMS")
        XCTAssertNotNil(first["Icon"] as? Data)
        XCTAssertNil(first["IsRemovable"], "MDM-only key; manual installs keep the default")
        XCTAssertNil(first["FullScreen"], "MDM-only key")
        let uuids = payloads.compactMap { $0["PayloadUUID"] as? String } + [plist["PayloadUUID"] as? String].compactMap { $0 }
        XCTAssertEqual(Set(uuids).count, 3)
        // Same input, same bytes: a reinstall replaces instead of duplicating.
        XCTAssertEqual(try IconThemeProfileBuilder().build(clips: clips.reversed(), text: Self.text), data)
    }

    func testEveryPackSharesOneProfileIdentifierSoInstallsReplace() throws {
        let one = try IconThemeProfileBuilder().build(clips: [Self.clip(slot: 0)], text: Self.text)
        let other = try IconThemeProfileBuilder().build(clips: [Self.clip(slot: 0, label: "Other pack")], text: Self.text)
        let ids = try [one, other].map { try XCTUnwrap(PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any]) }
            .map { [$0["PayloadIdentifier"] as? String, $0["PayloadUUID"] as? String] }
        XCTAssertEqual(ids[0], ids[1])
    }

    func testBundleKeyCanBeLeftOut() throws {
        var builder = IconThemeProfileBuilder()
        builder.includeTargetBundleIdentifier = false
        let data = try builder.build(clips: [Self.clip(slot: 3)], text: Self.text)
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        let payload = try XCTUnwrap((plist["PayloadContent"] as? [[String: Any]])?.first)
        XCTAssertNil(payload["TargetApplicationBundleIdentifier"])
        XCTAssertEqual(payload["URL"] as? String, "app3://")
    }

    func testBuilderRejectsBadInput() {
        let builder = IconThemeProfileBuilder()
        XCTAssertThrowsError(try builder.build(clips: [], text: Self.text)) { XCTAssertEqual($0 as? IconThemeProfileError, .noClips) }
        XCTAssertThrowsError(try builder.build(clips: [Self.clip(slot: 2), Self.clip(slot: 2)], text: Self.text)) {
            XCTAssertEqual($0 as? IconThemeProfileError, .duplicateSlot(2))
        }
        let notPNG = WebClipSpec(slot: 4, label: "x", iconPNG: Data("nope".utf8), url: URL(string: "x://")!, bundleID: "x")
        XCTAssertThrowsError(try builder.build(clips: [notPNG], text: Self.text)) { XCTAssertEqual($0 as? IconThemeProfileError, .notPNG(slot: 4)) }
        XCTAssertThrowsError(try builder.build(clips: [Self.clip(slot: 5, pixels: 401)], text: Self.text)) {
            XCTAssertEqual($0 as? IconThemeProfileError, .iconTooLarge(slot: 5))
        }
        let heavy = (0..<6).map { Self.clip(slot: $0, padding: 900_000) }
        XCTAssertThrowsError(try builder.build(clips: heavy, text: Self.text)) {
            guard case .profileTooLarge = $0 as? IconThemeProfileError else { return XCTFail("\($0)") }
        }
    }

    func testNameBasedUUIDAndPNGHeader() {
        let uuid = IconThemeProfileBuilder.uuid("com.screenmotion.studio.icontheme")
        XCTAssertEqual(uuid, IconThemeProfileBuilder.uuid("com.screenmotion.studio.icontheme"))
        XCTAssertNotNil(UUID(uuidString: uuid))
        XCTAssertEqual(Array(uuid)[14], "5", "version 5")
        XCTAssertNotEqual(uuid, IconThemeProfileBuilder.uuid("other"))
        let size = IconThemeProfileBuilder.pngSize(Self.png(pixels: 321))
        XCTAssertEqual(size?.width, 321)
        XCTAssertEqual(size?.height, 321)
        XCTAssertNil(IconThemeProfileBuilder.pngSize(Data(repeating: 0, count: 40)))
    }

    @MainActor func testRealPackFitsTheLimitsForEveryCollection() throws {
        for collection in ThemeCollection.allCases {
            let clips = try (0..<IconExportService.count).map { index in
                let png = try XCTUnwrap(IconThemeInstallViewModel.renderIcon(index: index, collection: collection))
                XCTAssertEqual(IconThemeProfileBuilder.pngSize(png)?.width, 256)
                return WebClipSpec(slot: index, label: "Icon \(index)", iconPNG: png, url: URL(string: "app\(index)://")!, bundleID: "b.\(index)")
            }
            let data = try IconThemeProfileBuilder().build(clips: clips, text: Self.text)
            XCTAssertLessThan(data.count, 3_000_000, "a full pack should download in a moment")
            if let directory = Self.renderDirectory {
                try data.write(to: directory.appendingPathComponent("ScreenMotion-Icons-\(collection.rawValue).mobileconfig"))
            }
        }
    }

    // MARK: Loopback HTTP

    func testHTTPRepliesServeTheFileOnlyOnTheSecretPath() {
        let body = Data("profile".utf8)
        let get = LoopbackHTTP.reply(to: Data("GET /a.mobileconfig HTTP/1.1\r\nHost: x\r\n\r\n".utf8), path: "/a.mobileconfig", body: body, filename: "a.mobileconfig")
        XCTAssertTrue(get.deliversBody)
        let text = String(decoding: get.data, as: UTF8.self)
        XCTAssertTrue(text.hasPrefix("HTTP/1.1 200 OK\r\n"))
        XCTAssertTrue(text.contains("Content-Type: application/x-apple-aspen-config\r\n"))
        XCTAssertTrue(text.contains("Content-Length: 7\r\n"))
        XCTAssertTrue(text.hasSuffix("\r\n\r\nprofile"))
        let head = LoopbackHTTP.reply(to: Data("HEAD /a.mobileconfig?x=1 HTTP/1.1\r\n\r\n".utf8), path: "/a.mobileconfig", body: body, filename: "a")
        XCTAssertFalse(head.deliversBody)
        XCTAssertFalse(String(decoding: head.data, as: UTF8.self).hasSuffix("profile"))
        func status(_ request: String) -> String {
            String(String(decoding: LoopbackHTTP.reply(to: Data(request.utf8), path: "/a.mobileconfig", body: body, filename: "a").data, as: UTF8.self).prefix(12))
        }
        XCTAssertEqual(status("GET /favicon.ico HTTP/1.1\r\n\r\n"), "HTTP/1.1 404")
        XCTAssertEqual(status("POST /a.mobileconfig HTTP/1.1\r\n\r\n"), "HTTP/1.1 405")
        XCTAssertEqual(status("garbage\r\n\r\n"), "HTTP/1.1 400")
        XCTAssertFalse(LoopbackHTTP.isComplete(Data("GET / HTTP/1.1\r\n".utf8)))
    }

    func testServerServesOnceOverLoopbackThenStops() async throws {
        let body = Data(repeating: 7, count: 300_000)
        let server = LoopbackProfileServer(body: body, filename: "t.mobileconfig", lifetime: 20)
        let url = try await server.start()
        XCTAssertEqual(url.host, "127.0.0.1")
        XCTAssertTrue(url.path.hasSuffix(".mobileconfig"))
        let session = URLSession(configuration: .ephemeral)
        var wrong = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        wrong.path = "/guess.mobileconfig"
        let (_, notFound) = try await session.data(from: wrong.url!)
        XCTAssertEqual((notFound as? HTTPURLResponse)?.statusCode, 404)
        let (data, response) = try await session.data(from: url)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertEqual((response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type"), LoopbackHTTP.profileContentType)
        XCTAssertEqual(data, body)
        let served = await server.waitUntilServed()
        XCTAssertTrue(served)
        do {
            _ = try await session.data(from: url)
            XCTFail("the listener should be closed after one download")
        } catch {}
    }

    func testServerGivesUpAfterItsLifetime() async throws {
        let server = LoopbackProfileServer(body: Data("x".utf8), filename: "t.mobileconfig", lifetime: 0.3)
        _ = try await server.start()
        let served = await server.waitUntilServed()
        XCTAssertFalse(served)
    }

    // MARK: View model

    @MainActor func testInstallServesProfileAndHoldsBackgroundTimeUntilDownloaded() async throws {
        let system = FakeSystem()
        var events: [IconThemeEvent] = []
        let server = FakeServer(delivered: true)
        let model = Self.model(probe: FakeProbe(installed: ["spotify"]), system: system, server: server) { events.append($0) }
        XCTAssertEqual(model.slots[6].choice?.bundleID, "com.spotify.client", "installed third-party app beats an unchecked default")
        XCTAssertNil(model.slots[7].choice, "Settings has no scheme")
        XCTAssertNil(model.slots[21].choice, "unchecked third-party apps start unselected")
        await model.install()
        XCTAssertEqual(model.phase, .downloaded)
        XCTAssertEqual(system.opened, [FakeServer.url])
        XCTAssertEqual(system.begun, 1)
        XCTAssertEqual(system.ended, [UIBackgroundTaskIdentifier(rawValue: 42)])
        XCTAssertEqual(events, [.installStarted, .profileServed])
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: XCTUnwrap(server.body), format: nil) as? [String: Any])
        XCTAssertEqual((plist["PayloadContent"] as? [Any])?.count, model.selectedCount)
    }

    @MainActor func testInstallReportsTimeoutAndEmptySelection() async {
        let model = Self.model(probe: FakeProbe(installed: []), system: FakeSystem(), server: FakeServer(delivered: false)) { _ in }
        await model.install()
        XCTAssertEqual(model.phase, .failed(L("icontheme.error.timeout")))
        model.reset()
        XCTAssertEqual(model.phase, .choosing)
        for slot in model.slots { model.choose(nil, for: slot.index) }
        XCTAssertEqual(model.selectedCount, 0)
        await model.install()
        XCTAssertEqual(model.phase, .failed(L("icontheme.error.none")))
    }

    @MainActor func testChoosingAMissingAppIsIgnored() {
        let model = Self.model(probe: FakeProbe(installed: [], missing: ["spotify"]), system: FakeSystem(), server: FakeServer(delivered: true)) { _ in }
        let spotify = IconThemeAppTable.candidates[6][1]
        model.choose(spotify, for: 6)
        XCTAssertEqual(model.slots[6].choice?.bundleID, "com.apple.Music")
        let youtube = IconThemeAppTable.candidates[18][0]
        model.choose(youtube, for: 18)
        XCTAssertEqual(model.slots[18].choice, youtube, "unknown availability stays selectable on request")
    }

    // MARK: Renders for review (written only when ICON_THEME_RENDER_DIR is set)

    @MainActor func testRenderFlowScreens() async throws {
        guard let directory = Self.renderDirectory else { throw XCTSkip("Set ICON_THEME_RENDER_DIR to write renders") }
        let model = Self.model(probe: FakeProbe(installed: ["spotify", "instagram", "comgooglemaps", "youtube"], missing: ["whatsapp", "tg"]),
                               system: FakeSystem(), server: FakeServer(delivered: true)) { _ in }
        func render<V: View>(_ name: String, width: CGFloat = 393, _ view: V) throws {
            let renderer = ImageRenderer(content: view.frame(width: width).background(Design.background))
            renderer.scale = 2
            renderer.proposedSize = ProposedViewSize(width: width, height: nil)
            let data = try XCTUnwrap(renderer.uiImage?.pngData(), name)
            try data.write(to: directory.appendingPathComponent(name + ".png"))
        }
        let page = IconThemeInstallSections(model: model, interactive: false) { EmptyView() }.padding(Design.padding)
        try render("01-page", page)
        try render("01-page-en", page.environment(\.locale, Locale(identifier: "en")))
        try render("02-page-large-type", page.environment(\.dynamicTypeSize, .xxxLarge))
        try render("03-page-rtl", page.environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "ar")))
        try render("04-bar-choosing", IconThemeActionBar(model: model) {})
        let waiting = Self.model(probe: FakeProbe(installed: []), system: FakeSystem(), server: FakeServer(delivered: true, waitsForever: true)) { _ in }
        let task = Task { await waiting.install() }
        for _ in 0..<50 where waiting.phase == .choosing || waiting.phase == .preparing { try? await Task.sleep(nanoseconds: 20_000_000) }
        try render("05-bar-waiting", IconThemeActionBar(model: waiting) {})
        task.cancel()
        let done = Self.model(probe: FakeProbe(installed: []), system: FakeSystem(), server: FakeServer(delivered: true)) { _ in }
        await done.install()
        try render("06-bar-downloaded", IconThemeActionBar(model: done) {})
        let failed = Self.model(probe: FakeProbe(installed: []), system: FakeSystem(), server: FakeServer(delivered: false)) { _ in }
        await failed.install()
        try render("07-bar-failed", IconThemeActionBar(model: failed) {})
    }
}

// MARK: - Helpers

private extension IconThemesTests {
    static let text = IconThemeProfileBuilder.Text(displayName: "Icons", description: "Pack", consent: "Only icons")

    static var renderDirectory: URL? {
        guard let path = ProcessInfo.processInfo.environment["ICON_THEME_RENDER_DIR"], !path.isEmpty else { return nil }
        let url = URL(fileURLWithPath: path, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func png(pixels: Int, padding: Int = 0) -> Data {
        var data = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13])
        data.append(contentsOf: Array("IHDR".utf8))
        for _ in 0..<2 { data.append(contentsOf: withUnsafeBytes(of: UInt32(pixels).bigEndian, Array.init)) }
        data.append(Data(repeating: 0, count: 8 + padding))
        return data
    }

    static func clip(slot: Int, scheme: String? = nil, bundle: String? = nil, label: String? = nil, pixels: Int = 400, padding: Int = 0) -> WebClipSpec {
        WebClipSpec(slot: slot, label: label ?? "App \(slot)", iconPNG: png(pixels: pixels, padding: padding),
                    url: URL(string: "\(scheme ?? "app\(slot)")://")!, bundleID: bundle ?? "com.example.app\(slot)")
    }

    @MainActor static func model(probe: FakeProbe, system: FakeSystem, server: FakeServer,
                                 log: @escaping @MainActor (IconThemeEvent) -> Void) -> IconThemeInstallViewModel {
        IconThemeInstallViewModel(collection: .cosmos, probe: probe, system: system,
                                  iconPNG: { _, _ in IconThemesTests.png(pixels: 64) },
                                  makeServer: { server.body = $0; return server },
                                  log: { event, _ in log(event) })
    }
}

@MainActor private struct FakeProbe: AppAvailabilityProbing {
    var installed: Set<String>
    var missing: Set<String> = []
    func availability(of app: IconThemeApp) -> IconThemeAvailability {
        IconThemeAvailability.resolve(scheme: app.scheme, declaredSchemes: installed.union(missing)) { installed.contains($0.scheme ?? "") }
    }
}

@MainActor private final class FakeSystem: IconThemeSystem {
    var opened: [URL] = []
    var begun = 0
    var ended: [UIBackgroundTaskIdentifier] = []
    func open(_ url: URL) async -> Bool { opened.append(url); return true }
    func beginBackgroundWork(onExpire: @escaping @MainActor @Sendable () -> Void) -> UIBackgroundTaskIdentifier {
        begun += 1
        return UIBackgroundTaskIdentifier(rawValue: 42)
    }
    func endBackgroundWork(_ token: UIBackgroundTaskIdentifier) { if token != .invalid { ended.append(token) } }
    func copy(_ text: String) {}
}

/// Test double; `body` is written once on the main actor before `start`.
private final class FakeServer: ProfileServing, @unchecked Sendable {
    static let url = URL(string: "http://127.0.0.1:9/fake.mobileconfig")!
    let delivered: Bool
    let waitsForever: Bool
    var body: Data?
    init(delivered: Bool, waitsForever: Bool = false) { self.delivered = delivered; self.waitsForever = waitsForever }
    func start() async throws -> URL { Self.url }
    func waitUntilServed() async -> Bool {
        if waitsForever { try? await Task.sleep(nanoseconds: 5_000_000_000) }
        return delivered
    }
    func stop() {}

    @MainActor func testInfoPlistDeclaresEveryQueryScheme() {
        let declared = Bundle.main.object(forInfoDictionaryKey: "LSApplicationQueriesSchemes") as? [String]
        XCTAssertEqual(declared, IconThemeAppTable.querySchemes, "App/Info.plist must list exactly the table's schemes")
    }
}
