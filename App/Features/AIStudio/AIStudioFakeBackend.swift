import UIKit

/// Offline stand-in for tests and previews. It enforces the same allowance arithmetic as the Worker
/// and paints a gradient from the selected options instead of calling a model.
actor FakeAIStudioBackend: AIStudioBackend {
    enum Script: Sendable { case succeed, fail(AIStudioFailure) }

    private(set) var quotaState: AIStudioQuota
    private(set) var requests: [AIStudioSelection] = []
    private var script: Script
    private let delay: Duration

    init(plan: AIStudioQuota.Plan = .free, used: Int = 0, script: Script = .succeed, delay: Duration = .zero) {
        let limit = plan == .pro ? 20 : 2
        quotaState = AIStudioQuota(plan: plan, limit: limit, used: used, remaining: max(0, limit - used),
                                   resetsAt: plan == .pro ? Date(timeIntervalSince1970: 1_798_761_600) : nil, available: true)
        self.script = script
        self.delay = delay
    }

    func setScript(_ script: Script) { self.script = script }

    func quota() async throws -> AIStudioQuota {
        if case .fail(let failure) = script, failure != .busy { throw failure }
        return quotaState
    }

    func generate(_ selection: AIStudioSelection) async throws -> AIStudioImage {
        requests.append(selection)
        if delay > .zero { try await Task.sleep(for: delay) }
        if case .fail(let failure) = script { throw failure }
        guard quotaState.remaining > 0 else { throw AIStudioFailure.quotaReached(quotaState) }
        quotaState.used += 1
        quotaState.remaining -= 1
        guard let data = Self.paint(selection) else { throw AIStudioFailure.generationFailed }
        return AIStudioImage(data: data, contentType: "image/jpeg", quota: quotaState)
    }

    /// A deterministic placeholder wallpaper at the Worker's output size.
    static func paint(_ selection: AIStudioSelection, size: CGSize = CGSize(width: 768, height: 1664)) -> Data? {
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
