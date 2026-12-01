import SwiftUI

/// One curated pick. The id is the only thing sent to the server, which owns the prompt text.
struct AIStudioOption: Identifiable, Hashable, Sendable {
    enum Kind: String, Sendable { case subject, style, mood }
    let kind: Kind
    let id: String
    let symbol: String
    let colors: [Color]

    var titleKey: String { "ai.\(kind.rawValue).\(id)" }
    var title: String { L(titleKey) }
}

/// Mirrors the id tables in `ai-worker/src/prompts.js`; `AIStudioTests` keeps both in sync.
enum AIStudioCatalog {
    private static func rgb(_ red: Double, _ green: Double, _ blue: Double) -> Color {
        Color(red: red, green: green, blue: blue)
    }

    static let subjects: [AIStudioOption] = [
        .init(kind: .subject, id: "mountains", symbol: "mountain.2.fill", colors: [rgb(0.36, 0.52, 0.78), rgb(0.86, 0.90, 0.96)]),
        .init(kind: .subject, id: "ocean", symbol: "water.waves", colors: [rgb(0.02, 0.33, 0.55), rgb(0.29, 0.80, 0.86)]),
        .init(kind: .subject, id: "forest", symbol: "tree.fill", colors: [rgb(0.07, 0.30, 0.18), rgb(0.49, 0.74, 0.39)]),
        .init(kind: .subject, id: "nebula", symbol: "sparkles", colors: [rgb(0.23, 0.10, 0.45), rgb(0.93, 0.36, 0.67)]),
        .init(kind: .subject, id: "city", symbol: "building.2.fill", colors: [rgb(0.10, 0.12, 0.30), rgb(0.98, 0.62, 0.30)]),
        .init(kind: .subject, id: "desert", symbol: "sun.dust.fill", colors: [rgb(0.80, 0.45, 0.22), rgb(0.98, 0.82, 0.55)]),
        .init(kind: .subject, id: "aurora", symbol: "moon.stars.fill", colors: [rgb(0.03, 0.10, 0.22), rgb(0.25, 0.92, 0.62)]),
        .init(kind: .subject, id: "blossoms", symbol: "camera.macro", colors: [rgb(0.96, 0.66, 0.76), rgb(0.99, 0.91, 0.93)]),
        .init(kind: .subject, id: "jellyfish", symbol: "drop.fill", colors: [rgb(0.04, 0.06, 0.20), rgb(0.53, 0.47, 0.98)]),
        .init(kind: .subject, id: "crystals", symbol: "diamond.fill", colors: [rgb(0.17, 0.20, 0.45), rgb(0.55, 0.90, 0.98)]),
        .init(kind: .subject, id: "fox", symbol: "pawprint.fill", colors: [rgb(0.80, 0.33, 0.12), rgb(0.99, 0.76, 0.42)]),
        .init(kind: .subject, id: "planet", symbol: "globe.americas.fill", colors: [rgb(0.10, 0.08, 0.25), rgb(0.95, 0.62, 0.43)]),
        .init(kind: .subject, id: "waterfall", symbol: "cloud.rain.fill", colors: [rgb(0.12, 0.36, 0.30), rgb(0.73, 0.92, 0.88)]),
        .init(kind: .subject, id: "koi", symbol: "fish.fill", colors: [rgb(0.05, 0.32, 0.36), rgb(0.98, 0.53, 0.30)]),
    ]

    static let styles: [AIStudioOption] = [
        .init(kind: .style, id: "photo", symbol: "camera.fill", colors: [rgb(0.20, 0.24, 0.28), rgb(0.62, 0.68, 0.72)]),
        .init(kind: .style, id: "painting", symbol: "paintbrush.pointed.fill", colors: [rgb(0.45, 0.20, 0.12), rgb(0.96, 0.75, 0.35)]),
        .init(kind: .style, id: "watercolor", symbol: "paintpalette.fill", colors: [rgb(0.55, 0.75, 0.95), rgb(0.98, 0.84, 0.90)]),
        .init(kind: .style, id: "anime", symbol: "pencil.and.scribble", colors: [rgb(0.29, 0.55, 0.98), rgb(0.99, 0.80, 0.55)]),
        .init(kind: .style, id: "lowpoly", symbol: "triangle.fill", colors: [rgb(0.12, 0.40, 0.60), rgb(0.47, 0.90, 0.75)]),
        .init(kind: .style, id: "papercut", symbol: "square.3.layers.3d", colors: [rgb(0.85, 0.45, 0.35), rgb(0.99, 0.93, 0.80)]),
        .init(kind: .style, id: "minimal", symbol: "circle.lefthalf.filled", colors: [rgb(0.15, 0.16, 0.18), rgb(0.88, 0.88, 0.86)]),
        .init(kind: .style, id: "synthwave", symbol: "sun.horizon.fill", colors: [rgb(0.30, 0.06, 0.45), rgb(0.99, 0.35, 0.65)]),
    ]

    static let moods: [AIStudioOption] = [
        .init(kind: .mood, id: "calm", symbol: "leaf.fill", colors: [rgb(0.42, 0.62, 0.66), rgb(0.82, 0.90, 0.88)]),
        .init(kind: .mood, id: "dreamy", symbol: "cloud.fill", colors: [rgb(0.70, 0.62, 0.95), rgb(0.98, 0.85, 0.95)]),
        .init(kind: .mood, id: "dramatic", symbol: "bolt.fill", colors: [rgb(0.08, 0.08, 0.10), rgb(0.85, 0.22, 0.20)]),
        .init(kind: .mood, id: "vibrant", symbol: "sun.max.fill", colors: [rgb(0.99, 0.45, 0.15), rgb(0.99, 0.88, 0.20)]),
        .init(kind: .mood, id: "mysterious", symbol: "smoke.fill", colors: [rgb(0.08, 0.14, 0.20), rgb(0.40, 0.55, 0.62)]),
        .init(kind: .mood, id: "golden", symbol: "sunset.fill", colors: [rgb(0.75, 0.35, 0.30), rgb(0.99, 0.78, 0.40)]),
        .init(kind: .mood, id: "midnight", symbol: "moon.fill", colors: [rgb(0.01, 0.02, 0.06), rgb(0.18, 0.25, 0.55)]),
    ]

    static func options(_ kind: AIStudioOption.Kind) -> [AIStudioOption] {
        switch kind {
        case .subject: subjects
        case .style: styles
        case .mood: moods
        }
    }

    static let defaultSelection = AIStudioSelection(subject: "aurora", style: "photo", mood: "midnight", depth: false)
}

/// Exactly the request body the Worker accepts: three ids and the depth flag.
struct AIStudioSelection: Codable, Equatable, Sendable {
    var subject: String
    var style: String
    var mood: String
    var depth: Bool

    func id(for kind: AIStudioOption.Kind) -> String {
        switch kind {
        case .subject: subject
        case .style: style
        case .mood: mood
        }
    }

    mutating func set(_ id: String, for kind: AIStudioOption.Kind) {
        switch kind {
        case .subject: subject = id
        case .style: style = id
        case .mood: mood = id
        }
    }

    /// Only ids from the curated lists are valid.
    var isValid: Bool {
        AIStudioCatalog.subjects.contains { $0.id == subject }
            && AIStudioCatalog.styles.contains { $0.id == style }
            && AIStudioCatalog.moods.contains { $0.id == mood }
    }
}
