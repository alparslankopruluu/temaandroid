import UIKit

/// Offline stand-in for tests and previews. It follows the Worker's rules (Pro only, 20 a month,
/// one charge per request id) and paints a gradient from the selected options instead of calling a model.
actor FakeAIStudioBackend: AIStudioBackend {
    enum Script: Sendable { case succeed, fail(AIStudioFailure) }

    private(set) var quotaState: AIStudioQuota
    private(set) var requestIDs: [String] = []
    private(set) var refreshFlags: [Bool] = []
    private var finished: [String: AIStudioImage] = [:]
    private var isPro: Bool
    private var script: Script
    private let delay: Duration

    init(isPro: Bool = true, used: Int = 0, script: Script = .succeed, delay: Duration = .zero) {
        quotaState = AIStudioQuota(plan: .pro, limit: 20, used: used, remaining: max(0, 20 - used),
                                   resetsAt: Date(timeIntervalSince1970: 1_798_761_600), available: true)
        self.isPro = isPro
        self.script = script
        self.delay = delay
    }

    func setScript(_ script: Script) { self.script = script }
    func setPro(_ value: Bool) { isPro = value }

    func quota(refresh: Bool) async throws -> AIStudioQuota {
        refreshFlags.append(refresh)
        if case .fail(let failure) = script, failure == .offline { throw failure }
        return isPro ? quotaState : AIStudioQuota(plan: .free, limit: 0, used: 0, remaining: 0, resetsAt: nil, available: true)
    }

    func generate(_ selection: AIStudioSelection, requestID: String, refresh: Bool) async throws -> AIStudioImage {
        requestIDs.append(requestID)
        refreshFlags.append(refresh)
        if delay > .zero { try await Task.sleep(for: delay) }
        if let earlier = finished[requestID] { return earlier }
        if case .fail(let failure) = script { throw failure }
        guard isPro else { throw AIStudioFailure.proRequired }
        guard quotaState.remaining > 0 else { throw AIStudioFailure.quotaReached(quotaState) }
        quotaState.used += 1
        quotaState.remaining -= 1
        guard let data = Self.paint(selection) else { throw AIStudioFailure.generationFailed }
        let image = AIStudioImage(data: data, contentType: "image/jpeg", quota: quotaState)
        finished[requestID] = image
        return image
    }

    /// A deterministic placeholder wallpaper at the Worker's output size.
    static func paint(_ selection: AIStudioSelection, size: CGSize = CGSize(width: 880, height: 1904)) -> Data? {
        let subject = AIStudioCatalog.subjects.first { $0.id == selection.subject }
        let mood = AIStudioCatalog.moods.first { $0.id == selection.mood }
        let top = UIColor(mood?.colors.first ?? .black)
        let middle = UIColor(subject?.colors.first ?? .purple)
        let glow = UIColor(subject?.colors.last ?? .white)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let colors = [top.cgColor, middle.cgColor, top.cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.65, 1]) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
            let center = CGPoint(x: size.width / 2, y: size.height * (selection.depth ? 0.42 : 0.62))
            let halo = [glow.withAlphaComponent(0.85).cgColor, glow.withAlphaComponent(0).cgColor] as CFArray
            if let radial = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: halo, locations: [0, 1]) {
                cg.drawRadialGradient(radial, startCenter: center, startRadius: 0, endCenter: center,
                                      endRadius: size.width * 0.55, options: [])
            }
            cg.setFillColor(UIColor.black.withAlphaComponent(0.35).cgColor)
            cg.fillEllipse(in: CGRect(x: -size.width * 0.3, y: size.height * 0.78, width: size.width * 1.6, height: size.height * 0.5))
        }
        return image.jpegData(compressionQuality: 0.85)
    }
}
