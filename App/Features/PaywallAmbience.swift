import SwiftUI

/// A quiet night sky behind the Pro offer: slow nebula drift, twinkling stars, rising dust and a rare
/// shooting star (the moon belongs to `PaywallShowcase`, so it scrolls away with the phones). Every element
/// is seeded, so the sky is identical across frames and launches; only time moves it. Reduce Motion and a
/// backgrounded app freeze it on one still frame.
struct PaywallAmbience: View {
    var active = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private static let stars = AmbientSky.stars(count: 110, seed: 0x5C2E_E7)
    private static let dust = AmbientSky.stars(count: 22, seed: 0xD057)

    var body: some View {
        let running = active && !reduceMotion && scenePhase == .active
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !running)) { context in
            // A fixed moment keeps the Reduce Motion frame pleasant: halo mid-breath, no shooting star.
            let t = running ? context.date.timeIntervalSinceReferenceDate : 4.2
            Canvas(rendersAsynchronously: true) { canvas, size in
                AmbientSky.draw(in: &canvas, size: size, time: t, stars: Self.stars, dust: Self.dust)
            }
        }
        .background(AmbientSky.void)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

enum AmbientSky {
    static let void = LinearGradient(colors: [Color(red: 0.016, green: 0.02, blue: 0.045),
                                              Color(red: 0.04, green: 0.05, blue: 0.11),
                                              Color(red: 0.07, green: 0.055, blue: 0.14)],
                                     startPoint: .top, endPoint: .bottom)
    static let deepest = Color(red: 0.03, green: 0.03, blue: 0.08)
    static let moonlight = Color(red: 0.96, green: 0.95, blue: 0.91)
    static let violet = Color(red: 0.45, green: 0.32, blue: 0.86)
    static let teal = Color(red: 0.25, green: 0.66, blue: 0.80)

    struct Star {
        let x: Double, y: Double, size: Double, phase: Double, period: Double, bright: Bool
    }

    /// Deterministic star field; positions are unit coordinates.
    static func stars(count: Int, seed: UInt64) -> [Star] {
        var random = SeededRandom(seed: seed)
        return (0..<count).map { _ in
            Star(x: random.next(), y: random.next(), size: 0.5 + random.next() * 1.4,
                 phase: random.next() * .pi * 2, period: 2.8 + random.next() * 4.5, bright: random.next() > 0.93)
        }
    }

    static func draw(in canvas: inout GraphicsContext, size: CGSize, time t: Double, stars: [Star], dust: [Star]) {
        let w = size.width, h = size.height
        // Nebula: two broad soft lights drifting on slow, unrelated orbits.
        nebula(&canvas, center: CGPoint(x: w * (0.22 + 0.06 * sin(t / 23)), y: h * (0.30 + 0.04 * cos(t / 29))),
               radius: w * 0.95, color: violet.opacity(0.20))
        nebula(&canvas, center: CGPoint(x: w * (0.85 + 0.05 * cos(t / 31)), y: h * (0.62 + 0.05 * sin(t / 19))),
               radius: w * 0.85, color: teal.opacity(0.12))

        for star in stars {
            let twinkle = 0.55 + 0.45 * sin(t * 2 * .pi / star.period + star.phase)
            let point = CGPoint(x: star.x * w, y: star.y * h)
            let r = star.size * (star.bright ? 1.3 : 1)
            canvas.fill(Path(ellipseIn: CGRect(x: point.x - r / 2, y: point.y - r / 2, width: r, height: r)),
                        with: .color(.white.opacity(0.25 + 0.6 * twinkle)))
            if star.bright { glint(&canvas, at: point, length: 5 + 4 * twinkle, opacity: 0.35 * twinkle) }
        }

        // Dust rises a full screen height every 40 seconds and wraps.
        for mote in dust {
            let y = (mote.y - t / 40).truncatingRemainder(dividingBy: 1)
            let point = CGPoint(x: (mote.x + 0.015 * sin(t / 5 + mote.phase)) * w, y: (y < 0 ? y + 1 : y) * h)
            let r = 1.2 + mote.size * 1.6
            canvas.fill(Path(ellipseIn: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2)),
                        with: .radialGradient(Gradient(colors: [moonlight.opacity(0.18), .clear]),
                                              center: point, startRadius: 0, endRadius: r))
        }

        shootingStar(&canvas, size: size, time: t)
    }

    private static func nebula(_ canvas: inout GraphicsContext, center: CGPoint, radius: Double, color: Color) {
        canvas.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                    with: .radialGradient(Gradient(colors: [color, .clear]), center: center, startRadius: 0, endRadius: radius))
    }

    private static func glint(_ canvas: inout GraphicsContext, at p: CGPoint, length: Double, opacity: Double) {
        var cross = Path()
        cross.move(to: CGPoint(x: p.x - length, y: p.y)); cross.addLine(to: CGPoint(x: p.x + length, y: p.y))
        cross.move(to: CGPoint(x: p.x, y: p.y - length)); cross.addLine(to: CGPoint(x: p.x, y: p.y + length))
        canvas.stroke(cross, with: .color(.white.opacity(opacity)), lineWidth: 0.6)
    }

    /// The halo breathes on a seven-second cycle; the disc itself stays still so the eye can rest on it.
    static func moon(_ canvas: inout GraphicsContext, center c: CGPoint, radius r: Double, time t: Double) {
        let breath = 0.5 + 0.5 * sin(t * 2 * .pi / 7)
        let halo = r * (3.2 + 0.5 * breath)
        canvas.fill(Path(ellipseIn: CGRect(x: c.x - halo, y: c.y - halo, width: halo * 2, height: halo * 2)),
                    with: .radialGradient(Gradient(colors: [moonlight.opacity(0.16 + 0.08 * breath), violet.opacity(0.05), .clear]),
                                          center: c, startRadius: r * 0.8, endRadius: halo))
        let disc = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        canvas.fill(disc, with: .radialGradient(Gradient(colors: [moonlight, Color(red: 0.80, green: 0.79, blue: 0.86)]),
                                                center: CGPoint(x: c.x - r * 0.3, y: c.y - r * 0.3), startRadius: 0, endRadius: r * 1.5))
        // Soft maria, then a crescent shadow that gives the disc volume.
        canvas.drawLayer { layer in
            layer.clip(to: disc)
            for (dx, dy, s) in [(-0.25, -0.1, 0.32), (0.2, 0.25, 0.24), (0.3, -0.3, 0.16), (-0.1, 0.4, 0.14)] {
                let m = CGRect(x: c.x + dx * r - s * r, y: c.y + dy * r - s * r, width: s * r * 2, height: s * r * 2)
                let center = CGPoint(x: m.midX, y: m.midY)
                layer.fill(Path(ellipseIn: m), with: .radialGradient(
                    Gradient(colors: [Color(red: 0.55, green: 0.55, blue: 0.64).opacity(0.18), .clear]),
                    center: center, startRadius: 0, endRadius: s * r))
            }
            // A soft terminator instead of a hard bite: the night side fades in from the lower right.
            layer.fill(disc, with: .linearGradient(
                Gradient(stops: [.init(color: .clear, location: 0.45),
                                 .init(color: Color(red: 0.04, green: 0.05, blue: 0.12).opacity(0.6), location: 1)]),
                startPoint: CGPoint(x: c.x - r * 0.7, y: c.y - r * 0.7), endPoint: CGPoint(x: c.x + r, y: c.y + r)))
        }
    }

    /// One streak in the upper sky every eleven seconds, visible for under a second.
    private static func shootingStar(_ canvas: inout GraphicsContext, size: CGSize, time t: Double) {
        let period = 11.0, visible = 0.9
        let cycle = floor(t / period)
        let local = t - cycle * period
        guard local < visible else { return }
        var random = SeededRandom(seed: UInt64(abs(cycle.truncatingRemainder(dividingBy: 10_000))) &+ 77)
        let start = CGPoint(x: size.width * (0.15 + 0.5 * random.next()), y: size.height * (0.05 + 0.18 * random.next()))
        let progress = local / visible
        let travel = size.width * 0.35
        let head = CGPoint(x: start.x + travel * progress, y: start.y + travel * 0.45 * progress)
        let tail = CGPoint(x: head.x - 46, y: head.y - 21)
        var streak = Path(); streak.move(to: tail); streak.addLine(to: head)
        let fade = sin(progress * .pi)
        canvas.stroke(streak, with: .linearGradient(Gradient(colors: [.clear, .white.opacity(0.75 * fade)]),
                                                    startPoint: tail, endPoint: head), lineWidth: 1.2)
    }
}

/// Three phones fanned like a lock-screen gallery: the live hero scene in front with its clock,
/// two still Pro scenes tilted behind it. Only the hero renders motion, so the fan costs one scene.
struct PaywallShowcase: View {
    let hero: Theme?
    let sides: [Theme]
    let appeared: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var floating = false

    private static let height: CGFloat = 300
    private static let width = height * 9 / 19.5

    var body: some View {
        ZStack {
            PaywallMoon().frame(width: 200, height: 200).offset(x: -Self.width * 0.95, y: -Self.height * 0.42)
            ForEach(Array(sides.prefix(2).enumerated()), id: \.element.id) { index, theme in
                let side: CGFloat = index == 0 ? -1 : 1
                phone { ArtworkView(theme: theme).accessibilityHidden(true) }
                    .overlay { Color.black.opacity(0.28).clipShape(RoundedRectangle(cornerRadius: 30)) }
                    .scaleEffect(0.84)
                    .rotationEffect(.degrees(appeared ? side * 9 : 0), anchor: .bottom)
                    .offset(x: appeared ? side * Self.width * 0.62 : 0, y: 18)
            }
            phone {
                if let hero { ScenePreview(theme: hero, configuration: SceneConfiguration()) } else { Design.surface }
            }
            .overlay(alignment: .top) { LockScreenClock(compact: false).padding(.top, 26).scaleEffect(0.72, anchor: .top) }
            .shadow(color: AmbientSky.violet.opacity(0.45), radius: 28, y: 10)
            .offset(y: floating ? -5 : 5)
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.height + 40)
        .animation(reduceMotion ? nil : .spring(response: 0.8, dampingFraction: 0.75).delay(0.1), value: appeared)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) { floating = true }
        }
        .accessibilityHidden(true)
    }

    private func phone<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        Color.clear
            .frame(width: Self.width, height: Self.height)
            .overlay { content() }
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 30, style: .continuous).stroke(.white.opacity(0.18), lineWidth: 1.5) }
    }
}

/// The moon sits in the hero, so it scrolls away with the phones instead of hovering over the plans.
private struct PaywallMoon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    var body: some View {
        let running = !reduceMotion && scenePhase == .active
        TimelineView(.animation(minimumInterval: 1 / 20, paused: !running)) { context in
            Canvas { canvas, size in
                AmbientSky.moon(&canvas, center: CGPoint(x: size.width / 2, y: size.height / 2),
                                radius: size.width * 0.12, time: running ? context.date.timeIntervalSinceReferenceDate : 1.75)
            }
        }
        .accessibilityHidden(true)
    }
}

/// SplitMix64: tiny, fast and stable across OS releases, unlike the system generator.
struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return Double(z >> 11) / Double(1 << 53)
    }
}
