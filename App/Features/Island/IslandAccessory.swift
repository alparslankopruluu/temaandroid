import SwiftUI

/// Original code-drawn art that uses the Dynamic Island as part of the picture.
enum IslandAccessory: String, CaseIterable, Identifiable, Sendable {
    case halo, neon, cat, whiskers, planet, lights, vines, spider, ufo, bow

    var id: String { rawValue }
    var titleKey: String { "island.acc.\(rawValue)" }
    var palettes: [IslandPalette] { IslandPalette.options(for: self) }
}

/// Three colours an accessory draws with: main, second and a small highlight.
struct IslandPalette: Equatable, Sendable {
    let primary: RGB
    let secondary: RGB
    let accent: RGB

    struct RGB: Equatable, Sendable {
        let red: Double, green: Double, blue: Double
        init(_ hex: UInt32) {
            red = Double((hex >> 16) & 0xFF) / 255
            green = Double((hex >> 8) & 0xFF) / 255
            blue = Double(hex & 0xFF) / 255
        }
        var color: Color { Color(red: red, green: green, blue: blue) }
    }

    init(_ primary: UInt32, _ secondary: UInt32, _ accent: UInt32) {
        self.primary = RGB(primary)
        self.secondary = RGB(secondary)
        self.accent = RGB(accent)
    }

    var main: Color { primary.color }
    var second: Color { secondary.color }
    var highlight: Color { accent.color }

    static func options(for accessory: IslandAccessory) -> [IslandPalette] {
        switch accessory {
        case .halo: [.init(0xFFD66B, 0xFFF4C2, 0xFFFFFF), .init(0x9FE7FF, 0xE4F8FF, 0xFFFFFF),
                     .init(0xFF9EC7, 0xFFE0EE, 0xFFFFFF), .init(0xC2FA6B, 0xEEFFD0, 0xFFFFFF)]
        case .neon: [.init(0xFF3FA4, 0x3FF2FF, 0xFFFFFF), .init(0x7CFF4F, 0xB15CFF, 0xFFFFFF),
                     .init(0xFF8A2A, 0x4F7BFF, 0xFFFFFF), .init(0xFF3B3B, 0xFFFFFF, 0xFFE3E3)]
        case .cat: [.init(0xF2A65A, 0xFFE2BF, 0xFF8FA3), .init(0x6E6E78, 0xC9C9D1, 0xFF8FA3),
                    .init(0xF4F1EA, 0xFFFFFF, 0xFF8FA3), .init(0x8E9BB0, 0xE3E8F0, 0xFF8FA3)]
        case .whiskers: [.init(0xFFFFFF, 0xFF9EB5, 0xFFC1CF), .init(0xFFE9B0, 0xFF8A65, 0xFFB199),
                         .init(0xC9F2FF, 0xB596FF, 0xE0D3FF), .init(0xFFD27A, 0xFF7A59, 0xFFB38F)]
        case .planet: [.init(0xF3C77B, 0xC98B4B, 0xFFF1D0), .init(0x8FD8FF, 0x4A7BFF, 0xE8F7FF),
                       .init(0xFF9FBF, 0xB45CFF, 0xFFE6F0), .init(0xB8FF8A, 0x2FCF9F, 0xF0FFE2)]
        case .lights: [.init(0xFFD27A, 0xFFB347, 0xFFF3D6), .init(0xFF5A5A, 0x4FD1FF, 0xFFE15A),
                       .init(0xFF4D6D, 0x5BE37D, 0xFFFFFF), .init(0x7FB2FF, 0xB98CFF, 0xE6F0FF)]
        case .vines: [.init(0x5FBF6A, 0xFF8FB8, 0xFFE27A), .init(0x4FA66B, 0xFFFFFF, 0xFFD23F),
                      .init(0x6FBF8A, 0xB98CFF, 0xFFF0A8), .init(0x7FBF4F, 0xFF9B4F, 0xFFE9B8)]
        case .spider: [.init(0xF4F4F8, 0xD9D9E3, 0xFF5C7A), .init(0xB98CFF, 0xE2D3FF, 0x7CFF6B),
                       .init(0xFF9B3D, 0xFFD2A6, 0x7CFF6B), .init(0x9CFF6B, 0xDDFFC9, 0xFF5C7A)]
        case .ufo: [.init(0xC9D3E0, 0x7CFFB2, 0xFFE66B), .init(0xD8C9FF, 0xFF7CE0, 0x7CF2FF),
                    .init(0xFFD7A6, 0x7CD4FF, 0xFF7C7C), .init(0xE0E6EE, 0xFFE27A, 0xFF8AD8)]
        case .bow: [.init(0xE8323F, 0xA3131F, 0xFFD6D9), .init(0xFF8FB8, 0xD45A8A, 0xFFE6EF),
                    .init(0xF2C14E, 0xB8862B, 0xFFF1C7), .init(0xF4F4F8, 0xB8B8C6, 0xFFFFFF)]
        }
    }
}

/// Which accessories are free. Everything else needs Pro to save; every design can be previewed.
enum IslandAccess {
    static let freeAccessories: Set<IslandAccessory> = [.halo, .neon]

    static func isFree(_ accessory: IslandAccessory) -> Bool { freeAccessories.contains(accessory) }

    static func canSave(_ accessory: IslandAccessory, isPro: Bool) -> Bool { isPro || isFree(accessory) }

    /// Shows the lock badge only to people who would hit the paywall.
    static func showsLock(_ accessory: IslandAccessory, isPro: Bool) -> Bool { !canSave(accessory, isPro: isPro) }
}
