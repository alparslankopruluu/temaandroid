import Observation
import UIKit

/// Presentation state and orchestration for the composer; drawing lives in `IslandArt`, rules in `IslandAccess`.
@MainActor @Observable final class IslandComposerModel {
    enum SaveState: Equatable { case idle, saving, saved, failed(String) }
    enum SaveOutcome: Equatable { case saved, needsPro, failed }

    let device: IslandDevice
    let originalImage: UIImage?
    private(set) var base: IslandBase
    private(set) var accessory: IslandAccessory = .halo
    var paletteIndex = 0
    private(set) var state: SaveState = .idle
    var nudge: IslandNudge {
        didSet {
            let clamped = nudge.clamped()
            if clamped != nudge { nudge = clamped; return }
            nudgeStore.setNudge(nudge, for: device.id)
        }
    }

    @ObservationIgnored private let saver: IslandPhotoSaving
    @ObservationIgnored private let nudgeStore: IslandNudgeStoring
    @ObservationIgnored private let log: (IslandEvent, [String: String]) -> Void

    init(device: IslandDevice, baseImage: UIImage?, saver: IslandPhotoSaving = IslandPhotoLibrarySaver(),
         nudgeStore: IslandNudgeStoring = IslandNudgeDefaultsStore(),
         log: @escaping (IslandEvent, [String: String]) -> Void = { AppTelemetry.log($0, $1) }) {
        self.device = device
        originalImage = baseImage
        base = baseImage.map(IslandBase.image) ?? .gradient(.dusk)
        self.saver = saver
        self.nudgeStore = nudgeStore
        self.log = log
        nudge = nudgeStore.nudge(for: device.id)
    }

    var palettes: [IslandPalette] { accessory.palettes }
    var palette: IslandPalette { palettes[min(max(paletteIndex, 0), palettes.count - 1)] }
    var islandFrame: CGRect { nudge.apply(to: device.island) }

    func select(_ accessory: IslandAccessory) {
        guard accessory != self.accessory else { return }
        self.accessory = accessory
        paletteIndex = 0
        if state != .saving { state = .idle }
        log(.accessoryChosen, ["accessory": accessory.rawValue])
    }

    func choose(base: IslandBase) {
        self.base = base
        if state != .saving { state = .idle }
    }

    func resetNudge() { nudge = .zero }

    func save(isPro: Bool) async -> SaveOutcome {
        guard state != .saving else { return .failed }
        guard IslandAccess.canSave(accessory, isPro: isPro) else {
            log(.proOffered, ["accessory": accessory.rawValue])
            return .needsPro
        }
        state = .saving
        guard let image = IslandRenderer.render(base: base, accessory: accessory, palette: palette, device: device, nudge: nudge) else {
            state = .failed(ExportFailure.renderer.localizedDescription)
            log(.saveFailed, ["reason": "renderer"])
            return .failed
        }
        do {
            try await saver.save(image)
            state = .saved
            log(.saved, ["accessory": accessory.rawValue, "device": device.id, "nudged": nudge == .zero ? "0" : "1"])
            return .saved
        } catch {
            state = .failed(error.localizedDescription)
            log(.saveFailed, ["reason": ExportFailure.reason(error)])
            return .failed
        }
    }
}
