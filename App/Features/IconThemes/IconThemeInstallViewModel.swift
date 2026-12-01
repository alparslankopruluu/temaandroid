import Observation
import UIKit

@MainActor @Observable final class IconThemeInstallViewModel {
    struct Slot: Identifiable {
        let index: Int
        let options: [(app: IconThemeApp, availability: IconThemeAvailability)]
        var choice: IconThemeApp?
        var id: Int { index }
        var selectableOptions: [IconThemeApp] { options.filter { $0.availability.isSelectable }.map(\.app) }
        func availability(of app: IconThemeApp) -> IconThemeAvailability {
            options.first { $0.app == app }?.availability ?? .needsShortcuts
        }
    }

    enum Phase: Equatable {
        case choosing
        case preparing
        /// Safari was asked to open `url`; the listener waits for the download.
        case waiting(URL)
        case downloaded
        case failed(String)
    }

    typealias Logger = @MainActor (IconThemeEvent, [String: String]?) -> Void

    let collection: ThemeCollection
    /// Small previews from the pack's existing renderer, drawn once.
    let thumbnails: [UIImage]
    private(set) var slots: [Slot]
    private(set) var phase: Phase = .choosing
    private let system: IconThemeSystem
    private let iconPNG: @MainActor (Int, ThemeCollection) -> Data?
    private let makeServer: (Data) -> ProfileServing
    private let builder: IconThemeProfileBuilder
    private let log: Logger
    private var server: ProfileServing?
    private var backgroundToken: UIBackgroundTaskIdentifier = .invalid

    init(
        collection: ThemeCollection,
        probe: AppAvailabilityProbing,
        system: IconThemeSystem,
        iconPNG: @escaping @MainActor (Int, ThemeCollection) -> Data? = IconThemeInstallViewModel.renderIcon,
        makeServer: @escaping (Data) -> ProfileServing = { LoopbackProfileServer(body: $0, filename: "ScreenMotion-Icons.mobileconfig") },
        builder: IconThemeProfileBuilder = .init(),
        log: @escaping Logger = { AppTelemetry.log($0, $1) }
    ) {
        self.collection = collection
        thumbnails = (0..<IconExportService.count).map { IconExportService.image(index: $0, collection: collection, size: 96) }
        self.system = system
        self.iconPNG = iconPNG
        self.makeServer = makeServer
        self.builder = builder
        self.log = log
        slots = IconThemeAppTable.candidates.enumerated().map { index, apps in
            let options = apps.map { (app: $0, availability: probe.availability(of: $0)) }
            let choice = iconThemeDefaultChoice(apps) { app in options.first { $0.app == app }?.availability ?? .needsShortcuts }
            return Slot(index: index, options: options, choice: choice)
        }
    }

    var selectedCount: Int { slots.filter { $0.choice != nil }.count }
    var isBusy: Bool { phase == .preparing }

    func choose(_ app: IconThemeApp?, for index: Int) {
        guard slots.indices.contains(index) else { return }
        if let app, !slots[index].availability(of: app).isSelectable { return }
        slots[index].choice = app
    }

    /// Renders the chosen icons, yielding between them so the screen stays responsive.
    func clips() async -> [WebClipSpec] {
        var result: [WebClipSpec] = []
        for slot in slots {
            guard let app = slot.choice, let url = app.launchURL, let png = iconPNG(slot.index, collection) else { continue }
            result.append(WebClipSpec(slot: slot.index, label: app.label, iconPNG: png, url: url, bundleID: app.bundleID))
            await Task.yield()
        }
        return result
    }

    func install() async {
        guard phase != .preparing else { return }
        guard selectedCount > 0 else { phase = .failed(L("icontheme.error.none")); return }
        phase = .preparing
        log(.installStarted, ["pack": collection.rawValue, "count": String(selectedCount)])
        server?.stop()
        let clips = await clips()
        let profile: Data
        do {
            profile = try builder.build(clips: clips, text: .init(
                displayName: L("icontheme.profile.name"),
                description: L("icontheme.profile.description"),
                consent: L("icontheme.profile.consent")))
        } catch {
            fail(reason: "build")
            return
        }
        let server = makeServer(profile)
        self.server = server
        do {
            let url = try await server.start()
            backgroundToken = system.beginBackgroundWork { [weak self] in self?.backgroundExpired() }
            phase = .waiting(url)
            let opened = await system.open(url)
            if !opened { log(.failed, ["reason": "open"]) }
            let delivered = await server.waitUntilServed()
            finishBackgroundWork()
            guard case .waiting = phase else { return }
            if delivered {
                phase = .downloaded
                log(.profileServed, ["pack": collection.rawValue])
            } else {
                log(.profileNotServed, ["pack": collection.rawValue])
                phase = .failed(L("icontheme.error.timeout"))
            }
        } catch {
            fail(reason: "listen")
        }
    }

    func copyLink() {
        guard case .waiting(let url) = phase else { return }
        system.copy(url.absoluteString)
        log(.linkCopied, nil)
    }

    func reset() {
        server?.stop()
        server = nil
        finishBackgroundWork()
        phase = .choosing
    }

    func viewed() { log(.viewed, ["pack": collection.rawValue]) }

    func fallbackOpened() { log(.fallbackOpened, ["pack": collection.rawValue]) }

    private func fail(reason: String) {
        log(.failed, ["reason": reason])
        phase = .failed(L("icontheme.error.generic"))
    }

    private func backgroundExpired() {
        server?.stop()
        finishBackgroundWork()
    }

    private func finishBackgroundWork() {
        system.endBackgroundWork(backgroundToken)
        backgroundToken = .invalid
    }

    /// Home Screen icons draw at 180 px on 3x screens; 256 px stays sharp and keeps a full pack near 2 MB
    /// (400 px, Apple's upper bound, made a 4.6 MB profile).
    static let iconPixels: CGFloat = 256

    /// The pack's existing renderer.
    static func renderIcon(index: Int, collection: ThemeCollection) -> Data? {
        IconExportService.image(index: index, collection: collection, size: iconPixels).pngData()
    }
}
