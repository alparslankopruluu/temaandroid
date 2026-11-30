import Observation
import SwiftUI

/// Which full-screen layers (sheets, covers, pushed tools) are showing, so a scene underneath one stops
/// decoding. Each layer marks its content one level deeper; `ScenePreview` pauses while any deeper layer shows.
@MainActor @Observable final class ScenePlayback {
    static let shared = ScenePlayback()
    private(set) var layers: [Int: Int] = [:]

    private init() {}

    func isCovered(depth: Int) -> Bool { Self.covered(depth: depth, layers: layers) }

    nonisolated static func covered(depth: Int, layers: [Int: Int]) -> Bool {
        layers.contains { $0.key > depth && $0.value > 0 }
    }

    fileprivate func show(_ depth: Int) { layers[depth, default: 0] += 1 }
    fileprivate func hide(_ depth: Int) { layers[depth] = max(0, (layers[depth] ?? 0) - 1) }
}

extension EnvironmentValues {
    /// 0 in the tab content; +1 inside each sheet or cover that applies `sceneLayer()`.
    @Entry var sceneDepth = 0
}

private struct SceneLayer: ViewModifier {
    @Environment(\.sceneDepth) private var parent
    func body(content: Content) -> some View {
        content
            .environment(\.sceneDepth, parent + 1)
            .onAppear { ScenePlayback.shared.show(parent + 1) }
            .onDisappear { ScenePlayback.shared.hide(parent + 1) }
    }
}

extension View {
    /// Marks a screen that fully covers what presented it, so scenes underneath pause.
    func sceneLayer() -> some View { modifier(SceneLayer()) }
}
