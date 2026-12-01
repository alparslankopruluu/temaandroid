import SwiftUI

/// Draws each accessory relative to the island frame, so the art scales with the device and the nudge.
/// `u` is the island height; every size below is a multiple of it.
enum IslandArt {
    static func draw(_ accessory: IslandAccessory, palette: IslandPalette, island: CGRect, in context: inout GraphicsContext) {
        switch accessory {
        case .halo: halo(palette, island, &context)
        case .neon: neon(palette, island, &context)
        case .cat: cat(palette, island, &context)
        case .whiskers: whiskers(palette, island, &context)
        case .planet: planet(palette, island, &context)
        case .lights: lights(palette, island, &context)
        case .vines: vines(palette, island, &context)
        case .spider: spider(palette, island, &context)
        case .ufo: ufo(palette, island, &context)
        case .bow: bow(palette, island, &context)
        }
    }

    // MARK: Accessories
    // Every design stays level with or above the island so the Lock Screen date and clock below it stay clear
    // (`IslandDevice.lockScreenKeepOut`, enforced by `IslandKeepOutTests`). Only about 0.45 u fits under the island.

    private static func halo(_ p: IslandPalette, _ i: CGRect, _ c: inout GraphicsContext) {
        let u = i.height
        let ring = pill(i.insetBy(dx: -0.2 * u, dy: -0.2 * u))
        glow(&c, ring, p.main.opacity(0.7), width: 0.22 * u, blur: 0.12 * u)
        c.stroke(ring, with: .linearGradient(Gradient(colors: [p.main, p.second, p.main]),
                                             startPoint: CGPoint(x: i.minX, y: i.midY), endPoint: CGPoint(x: i.maxX, y: i.midY)),
                 lineWidth: 0.1 * u)
        c.stroke(pill(i.insetBy(dx: -0.08 * u, dy: -0.08 * u)), with: .color(p.highlight.opacity(0.45)), lineWidth: 0.025 * u)
        let stars = [(CGPoint(x: i.minX - 0.75 * u, y: i.minY + 0.05 * u), 0.3), (CGPoint(x: i.maxX + 0.85 * u, y: i.midY), 0.38),
                     (CGPoint(x: i.minX - 1.45 * u, y: i.maxY - 0.1 * u), 0.16), (CGPoint(x: i.maxX + 1.6 * u, y: i.minY + 0.05 * u), 0.15),
                     (CGPoint(x: i.minX - 0.3 * u, y: i.maxY + 0.1 * u), 0.12)]
        for (point, r) in stars { sparkle(&c, point, radius: r * u, color: p.second) }
    }

    private static func neon(_ p: IslandPalette, _ i: CGRect, _ c: inout GraphicsContext) {
        let u = i.height
        let outer = pill(i.insetBy(dx: -0.16 * u, dy: -0.16 * u))
        glow(&c, outer, p.main, width: 0.2 * u, blur: 0.1 * u)
        c.stroke(outer, with: .color(p.main), lineWidth: 0.07 * u)
        c.stroke(outer, with: .color(p.highlight.opacity(0.85)), lineWidth: 0.025 * u)
        let second = pill(i.insetBy(dx: -0.3 * u, dy: -0.3 * u))
        let dashes = StrokeStyle(lineWidth: 0.045 * u, lineCap: .round, dash: [0.7 * u, 0.32 * u])
        c.drawLayer { layer in
            layer.addFilter(.blur(radius: 0.06 * u))
            layer.stroke(second, with: .color(p.second), style: StrokeStyle(lineWidth: 0.09 * u, lineCap: .round, dash: dashes.dash))
        }
        c.stroke(second, with: .color(p.second), style: dashes)
        for side in [-1.0, 1.0] {
            let x = side < 0 ? i.minX - 0.95 * u : i.maxX + 0.95 * u
            var bolt = Path()
            bolt.move(to: CGPoint(x: x + 0.12 * u * side, y: i.minY - 0.1 * u))
            bolt.addLine(to: CGPoint(x: x - 0.1 * u * side, y: i.midY))
            bolt.addLine(to: CGPoint(x: x + 0.08 * u * side, y: i.midY))
            bolt.addLine(to: CGPoint(x: x - 0.14 * u * side, y: i.maxY + 0.02 * u))
            glow(&c, bolt, p.second, width: 0.1 * u, blur: 0.1 * u)
            c.stroke(bolt, with: .color(p.second), style: StrokeStyle(lineWidth: 0.055 * u, lineCap: .round, lineJoin: .round))
            c.stroke(bolt, with: .color(p.highlight.opacity(0.8)), style: StrokeStyle(lineWidth: 0.02 * u, lineCap: .round, lineJoin: .round))
        }
    }

    /// A cat curled up beside the island, its head resting against the right end.
    private static func cat(_ p: IslandPalette, _ i: CGRect, _ c: inout GraphicsContext) {
        let u = i.height
        let line = luminance(p.primary) > 0.35 ? Color(red: 0.2, green: 0.13, blue: 0.12) : p.second
        let rim = line.opacity(0.6)
        let body = CGRect(x: i.maxX + 0.15 * u, y: i.midY - 0.3 * u, width: 1.75 * u, height: 0.84 * u)
        // The tail wraps along the front of the body and curls up at the far end.
        var tail = Path()
        tail.move(to: CGPoint(x: body.minX + 0.7 * u, y: body.maxY - 0.08 * u))
        tail.addQuadCurve(to: CGPoint(x: body.maxX + 0.05 * u, y: body.midY), control: CGPoint(x: body.maxX - 0.1 * u, y: body.maxY + 0.08 * u))
        tail.addQuadCurve(to: CGPoint(x: body.maxX - 0.05 * u, y: body.minY - 0.12 * u), control: CGPoint(x: body.maxX + 0.25 * u, y: body.minY))
        c.fill(Path(roundedRect: body.insetBy(dx: -0.04 * u, dy: -0.04 * u), cornerRadius: 0.46 * u), with: .color(rim))
        c.fill(Path(roundedRect: body, cornerRadius: 0.42 * u), with: .color(p.main))
        if luminance(p.primary) > 0.35 {
            for k in 0..<3 {
                var stripe = Path()
                let x = body.minX + (0.75 + 0.3 * CGFloat(k)) * u
                stripe.move(to: CGPoint(x: x, y: body.minY + 0.02 * u))
                stripe.addQuadCurve(to: CGPoint(x: x + 0.05 * u, y: body.minY + 0.28 * u), control: CGPoint(x: x + 0.1 * u, y: body.minY + 0.12 * u))
                c.stroke(stripe, with: .color(darker(p.primary, 0.78)), style: StrokeStyle(lineWidth: 0.07 * u, lineCap: .round))
            }
        }
        c.stroke(tail, with: .color(rim), style: StrokeStyle(lineWidth: 0.3 * u, lineCap: .round, lineJoin: .round))
        c.stroke(tail, with: .color(p.main), style: StrokeStyle(lineWidth: 0.22 * u, lineCap: .round, lineJoin: .round))
        var head = c
        head.translateBy(x: i.maxX + 0.42 * u, y: i.midY - 0.02 * u)
        head.rotate(by: .degrees(-6))
        head.scaleBy(x: 0.86, y: 0.86)
        for side in [-1.0, 1.0] {
            var ear = Path()
            ear.move(to: CGPoint(x: side * 0.6 * u, y: -0.15 * u))
            ear.addLine(to: CGPoint(x: side * 0.52 * u, y: -0.74 * u))
            ear.addLine(to: CGPoint(x: side * 0.1 * u, y: -0.44 * u))
            ear.closeSubpath()
            head.fill(ear, with: .color(p.main))
            head.stroke(ear, with: .color(rim), style: StrokeStyle(lineWidth: 0.04 * u, lineJoin: .round))
            var inner = Path()
            inner.move(to: CGPoint(x: side * 0.49 * u, y: -0.24 * u))
            inner.addLine(to: CGPoint(x: side * 0.46 * u, y: -0.6 * u))
            inner.addLine(to: CGPoint(x: side * 0.22 * u, y: -0.41 * u))
            inner.closeSubpath()
            head.fill(inner, with: .color(p.highlight.opacity(0.85)))
        }
        let face = CGRect(x: -0.68 * u, y: -0.52 * u, width: 1.36 * u, height: 1.06 * u)
        head.fill(Path(ellipseIn: face.insetBy(dx: -0.04 * u, dy: -0.04 * u)), with: .color(rim))
        head.fill(Path(ellipseIn: face), with: .color(p.main))
        head.fill(Path(ellipseIn: CGRect(x: -0.34 * u, y: 0.02 * u, width: 0.68 * u, height: 0.4 * u)), with: .color(p.second))
        for side in [-1.0, 1.0] {
            var eye = Path()
            eye.addArc(center: CGPoint(x: side * 0.28 * u, y: -0.1 * u), radius: 0.13 * u,
                       startAngle: .degrees(20), endAngle: .degrees(160), clockwise: false)
            head.stroke(eye, with: .color(line), style: StrokeStyle(lineWidth: 0.055 * u, lineCap: .round))
            head.fill(Path(ellipseIn: CGRect(x: side * 0.46 * u - 0.12 * u, y: 0.08 * u, width: 0.24 * u, height: 0.13 * u)),
                      with: .color(p.highlight.opacity(0.55)))
            for k in [-1.0, 1.0] {
                var whisker = Path()
                whisker.move(to: CGPoint(x: side * 0.3 * u, y: 0.18 * u + k * 0.05 * u))
                whisker.addLine(to: CGPoint(x: side * 0.85 * u, y: 0.14 * u + k * 0.11 * u))
                head.stroke(whisker, with: .color(line.opacity(0.7)), style: StrokeStyle(lineWidth: 0.02 * u, lineCap: .round))
            }
        }
        var nose = Path()
        nose.move(to: CGPoint(x: -0.07 * u, y: 0.06 * u))
        nose.addLine(to: CGPoint(x: 0.07 * u, y: 0.06 * u))
        nose.addLine(to: CGPoint(x: 0, y: 0.15 * u))
        nose.closeSubpath()
        head.fill(nose, with: .color(p.highlight))
        // Front paws tucked under the chin.
        for dx in [0.08, 0.5] as [CGFloat] {
            let paw = CGRect(x: i.maxX + dx * u, y: i.midY + 0.24 * u, width: 0.34 * u, height: 0.22 * u)
            c.fill(Path(ellipseIn: paw.insetBy(dx: -0.03 * u, dy: -0.03 * u)), with: .color(rim))
            c.fill(Path(ellipseIn: paw), with: .color(p.main))
        }
        // Sleep marks drift up beside the island.
        let zs: [(CGFloat, CGFloat, CGFloat)] = [(1.35, 0.05, 0.14), (1.65, -0.12, 0.18), (2.0, -0.3, 0.22)]
        for (dx, dy, s) in zs {
            let o = CGPoint(x: i.maxX + dx * u, y: i.minY + dy * u)
            var z = Path()
            z.move(to: o)
            z.addLine(to: CGPoint(x: o.x + s * u, y: o.y))
            z.addLine(to: CGPoint(x: o.x, y: o.y + s * u))
            z.addLine(to: CGPoint(x: o.x + s * u, y: o.y + s * u))
            c.stroke(z, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 0.045 * u, lineCap: .round, lineJoin: .round))
        }
    }

    private static func whiskers(_ p: IslandPalette, _ i: CGRect, _ c: inout GraphicsContext) {
        let u = i.height
        for side in [-1.0, 1.0] {
            let end = side < 0 ? i.minX : i.maxX
            let base = side < 0 ? i.minX + 0.85 * u : i.maxX - 0.85 * u
            var ear = Path()
            ear.move(to: CGPoint(x: base - 0.42 * u, y: i.minY + 0.25 * u))
            ear.addQuadCurve(to: CGPoint(x: base - side * 0.15 * u, y: i.minY - 0.42 * u),
                             control: CGPoint(x: base - 0.3 * u, y: i.minY - 0.1 * u))
            ear.addQuadCurve(to: CGPoint(x: base + 0.42 * u, y: i.minY + 0.25 * u),
                             control: CGPoint(x: base + 0.3 * u, y: i.minY - 0.1 * u))
            ear.closeSubpath()
            c.fill(ear, with: .color(p.main))
            c.fill(ear.applying(scaleAbout(CGPoint(x: base, y: i.minY + 0.2 * u), 0.55)), with: .color(p.highlight))
            for k in [-1.0, 0.0, 1.0] {
                var w = Path()
                let start = CGPoint(x: end + side * 0.12 * u, y: i.midY + k * 0.15 * u + 0.05 * u)
                let tip = CGPoint(x: end + side * 1.45 * u, y: i.midY + k * 0.36 * u)
                w.move(to: start)
                w.addQuadCurve(to: tip, control: CGPoint(x: (start.x + tip.x) / 2, y: min(start.y, tip.y) - 0.12 * u))
                c.stroke(w, with: .color(p.main.opacity(0.92)), style: StrokeStyle(lineWidth: 0.05 * u, lineCap: .round))
            }
            let blush = CGRect(x: (side < 0 ? i.minX + 0.15 * u : i.maxX - 0.75 * u), y: i.maxY + 0.04 * u, width: 0.6 * u, height: 0.22 * u)
            c.drawLayer { layer in
                layer.addFilter(.blur(radius: 0.05 * u))
                layer.fill(Path(ellipseIn: blush), with: .color(p.second.opacity(0.75)))
            }
        }
        var nose = Path()
        let n = CGPoint(x: i.midX, y: i.maxY + 0.06 * u)
        nose.move(to: CGPoint(x: n.x - 0.15 * u, y: n.y))
        nose.addQuadCurve(to: CGPoint(x: n.x + 0.15 * u, y: n.y), control: CGPoint(x: n.x, y: n.y - 0.05 * u))
        nose.addQuadCurve(to: CGPoint(x: n.x, y: n.y + 0.16 * u), control: CGPoint(x: n.x + 0.1 * u, y: n.y + 0.1 * u))
        nose.addQuadCurve(to: CGPoint(x: n.x - 0.15 * u, y: n.y), control: CGPoint(x: n.x - 0.1 * u, y: n.y + 0.1 * u))
        c.fill(nose, with: .color(p.second))
        var mouth = Path()
        let m = CGPoint(x: n.x, y: n.y + 0.2 * u)
        mouth.move(to: CGPoint(x: n.x, y: n.y + 0.16 * u))
        mouth.addLine(to: m)
        mouth.addArc(center: CGPoint(x: m.x - 0.1 * u, y: m.y), radius: 0.1 * u, startAngle: .degrees(0), endAngle: .degrees(150), clockwise: false)
        mouth.move(to: m)
        mouth.addArc(center: CGPoint(x: m.x + 0.1 * u, y: m.y), radius: 0.1 * u, startAngle: .degrees(180), endAngle: .degrees(30), clockwise: true)
        c.stroke(mouth, with: .color(p.main), style: StrokeStyle(lineWidth: 0.045 * u, lineCap: .round, lineJoin: .round))
    }

    private static func planet(_ p: IslandPalette, _ i: CGRect, _ c: inout GraphicsContext) {
        let u = i.height
        glow(&c, pill(i.insetBy(dx: -0.04 * u, dy: -0.04 * u)), p.main.opacity(0.55), width: 0.16 * u, blur: 0.12 * u)
        var ringContext = c
        ringContext.translateBy(x: i.midX, y: i.midY)
        ringContext.rotate(by: .degrees(-6))
        let w = i.width * 1.85
        let bands: [(CGFloat, CGFloat, Color)] = [(1.0, 0.07, p.second.opacity(0.8)), (0.93, 0.16, p.main),
                                                  (0.84, 0.05, p.highlight.opacity(0.85)), (0.78, 0.1, p.second.opacity(0.7))]
        for (scale, width, color) in bands {
            let height = 0.96 * u * scale
            ringContext.stroke(Path(ellipseIn: CGRect(x: -w * scale / 2, y: -height / 2 - 0.04 * u, width: w * scale, height: height)),
                               with: .color(color), lineWidth: width * u)
        }
        let moon = CGRect(x: i.maxX + 1.35 * u, y: i.minY - 0.1 * u, width: 0.38 * u, height: 0.38 * u)
        c.fill(Path(ellipseIn: moon), with: .radialGradient(Gradient(colors: [p.highlight, p.second]),
                                                           center: CGPoint(x: moon.minX + 0.12 * u, y: moon.minY + 0.1 * u),
                                                           startRadius: 0, endRadius: 0.4 * u))
        let dots: [(CGFloat, CGFloat, CGFloat)] = [(-1.6, 0.9, 0.05), (-2.3, 0.1, 0.035), (-0.7, 1.1, 0.04), (1.9, 0.75, 0.04),
                                                   (0.4, 1.15, 0.03), (-1.2, -0.2, 0.03), (2.3, 0.2, 0.035)]
        for (dx, dy, r) in dots {
            let x = dx < 0 ? i.minX + dx * u : i.maxX + dx * u - (dx < 1 ? 1.2 * u : 0)
            c.fill(Path(ellipseIn: CGRect(x: x - r * u, y: i.minY + dy * u - r * u, width: 2 * r * u, height: 2 * r * u)), with: .color(.white.opacity(0.9)))
        }
        sparkle(&c, CGPoint(x: i.minX - 1.7 * u, y: i.minY + 0.35 * u), radius: 0.22 * u, color: p.highlight)
    }

    private static func lights(_ p: IslandPalette, _ i: CGRect, _ c: inout GraphicsContext) {
        let u = i.height
        let wires: [(CGPoint, CGPoint, CGPoint)] = [
            (CGPoint(x: i.minX - 2.7 * u, y: i.minY - 0.2 * u), CGPoint(x: i.minX - 1.3 * u, y: i.maxY + 0.3 * u), CGPoint(x: i.minX + 0.15 * u, y: i.minY + 0.1 * u)),
            (CGPoint(x: i.maxX - 0.15 * u, y: i.minY + 0.1 * u), CGPoint(x: i.maxX + 1.3 * u, y: i.maxY + 0.3 * u), CGPoint(x: i.maxX + 2.7 * u, y: i.minY - 0.2 * u)),
        ]
        let colors = [p.main, p.second, p.highlight]
        var bulbIndex = 0
        for (a, control, b) in wires {
            var wire = Path()
            wire.move(to: a)
            wire.addQuadCurve(to: b, control: control)
            c.stroke(wire, with: .color(.white.opacity(0.32)), lineWidth: 0.035 * u)
            for step in 1...5 {
                let point = quad(a, control, b, CGFloat(step) / 6)
                bulb(&c, at: point, color: colors[bulbIndex % colors.count], u: u)
                bulbIndex += 1
            }
        }
    }

    private static func vines(_ p: IslandPalette, _ i: CGRect, _ c: inout GraphicsContext) {
        let u = i.height
        let stems: [(CGPoint, CGPoint, CGPoint, CGPoint)] = [
            (CGPoint(x: i.minX + 0.3 * u, y: i.midY), CGPoint(x: i.minX - 0.6 * u, y: i.maxY + 0.2 * u),
             CGPoint(x: i.minX - 1.6 * u, y: i.maxY + 0.15 * u), CGPoint(x: i.minX - 2.3 * u, y: i.minY - 0.15 * u)),
            (CGPoint(x: i.maxX - 0.3 * u, y: i.midY), CGPoint(x: i.maxX + 0.6 * u, y: i.maxY + 0.2 * u),
             CGPoint(x: i.maxX + 1.6 * u, y: i.maxY + 0.15 * u), CGPoint(x: i.maxX + 2.3 * u, y: i.minY - 0.15 * u)),
        ]
        let stemColor = darker(p.primary, 0.75)
        for stem in stems {
            var path = Path()
            path.move(to: stem.0)
            path.addCurve(to: stem.3, control1: stem.1, control2: stem.2)
            c.stroke(path, with: .color(stemColor), style: StrokeStyle(lineWidth: 0.08 * u, lineCap: .round))
            for (n, t) in ([0.14, 0.26, 0.38, 0.5, 0.62, 0.74, 0.86] as [CGFloat]).enumerated() {
                let point = cubic(stem.0, stem.1, stem.2, stem.3, t)
                let ahead = cubic(stem.0, stem.1, stem.2, stem.3, t + 0.01)
                let tangent = atan2(ahead.y - point.y, ahead.x - point.x)
                // Leaves on the lower side lie flatter so nothing droops toward the date.
                let up = tangent + (n.isMultiple(of: 2) ? -0.9 : 0.9)
                let angle = sin(up) > 0 ? tangent + (n.isMultiple(of: 2) ? -0.35 : 0.35) : up
                leaf(&c, at: point, angle: angle, length: 0.44 * u, color: n.isMultiple(of: 3) ? p.main.opacity(0.8) : p.main)
            }
            for (t, size) in [(1.0, 1.15), (0.78, 0.85), (0.32, 0.7)] as [(CGFloat, CGFloat)] {
                var point = cubic(stem.0, stem.1, stem.2, stem.3, t)
                if t < 0.5 { point.y -= 0.18 * u }
                flower(&c, at: point, radius: 0.27 * u * size, petal: p.second, center: p.highlight)
            }
        }
    }

    private static func spider(_ p: IslandPalette, _ i: CGRect, _ c: inout GraphicsContext) {
        let u = i.height
        // A small web fans up and out from the left end of the island.
        let anchor = CGPoint(x: i.minX + 0.35 * u, y: i.midY)
        let silk = p.second.opacity(0.6)
        let angles: [Double] = [188, 208, 228, 248, 268]
        for angle in angles {
            var spoke = Path()
            spoke.move(to: anchor)
            spoke.addLine(to: polar(anchor, 1.9 * u, angle))
            c.stroke(spoke, with: .color(silk), lineWidth: 0.025 * u)
        }
        for ring in [0.8, 1.25, 1.7] as [CGFloat] {
            var path = Path()
            for (n, angle) in angles.enumerated() {
                let point = polar(anchor, ring * u, angle)
                if n == 0 { path.move(to: point) } else { path.addQuadCurve(to: point, control: polar(anchor, ring * u * 0.9, angle - 10)) }
            }
            c.stroke(path, with: .color(silk), lineWidth: 0.022 * u)
        }
        // A cute spider drops on its thread from the top edge to sit level with the island.
        let body = CGPoint(x: i.maxX + 1.45 * u, y: i.midY - 0.08 * u)
        var thread = Path()
        thread.move(to: CGPoint(x: body.x, y: 0))
        thread.addLine(to: body)
        c.stroke(thread, with: .color(silk), lineWidth: 0.03 * u)
        let ink = p.main
        let dark = Color(red: 0.08, green: 0.08, blue: 0.1)
        for side in [-1.0, 1.0] {
            for (n, lift) in [-0.22, -0.06, 0.1, 0.24].enumerated() {
                var leg = Path()
                let start = CGPoint(x: body.x + side * 0.18 * u, y: body.y + lift * u)
                let knee = CGPoint(x: body.x + side * (0.52 + 0.05 * Double(n % 2)) * u, y: body.y + (lift - 0.26) * u)
                let foot = CGPoint(x: body.x + side * (0.72 + 0.04 * Double(n)) * u, y: body.y + (lift + 0.2) * u)
                leg.move(to: start)
                leg.addLine(to: knee)
                leg.addLine(to: foot)
                c.stroke(leg, with: .color(ink), style: StrokeStyle(lineWidth: 0.06 * u, lineCap: .round, lineJoin: .round))
            }
        }
        let shell = CGRect(x: body.x - 0.34 * u, y: body.y - 0.32 * u, width: 0.68 * u, height: 0.66 * u)
        c.fill(Path(ellipseIn: shell), with: .color(ink))
        c.fill(Path(ellipseIn: shell.insetBy(dx: 0.12 * u, dy: 0.12 * u).offsetBy(dx: -0.06 * u, dy: -0.08 * u)), with: .color(.white.opacity(0.25)))
        for side in [-1.0, 1.0] {
            let eye = CGRect(x: body.x + side * 0.14 * u - 0.11 * u, y: body.y - 0.13 * u, width: 0.22 * u, height: 0.24 * u)
            c.fill(Path(ellipseIn: eye.insetBy(dx: -0.035 * u, dy: -0.035 * u)), with: .color(dark))
            c.fill(Path(ellipseIn: eye), with: .color(.white))
            c.fill(Path(ellipseIn: CGRect(x: eye.midX - 0.05 * u, y: eye.midY - 0.03 * u, width: 0.1 * u, height: 0.11 * u)), with: .color(dark))
            c.fill(Path(ellipseIn: CGRect(x: body.x + side * 0.24 * u - 0.07 * u, y: body.y + 0.12 * u, width: 0.14 * u, height: 0.08 * u)),
                   with: .color(p.highlight.opacity(0.7)))
        }
        var smile = Path()
        smile.addArc(center: CGPoint(x: body.x, y: body.y + 0.1 * u), radius: 0.08 * u, startAngle: .degrees(20), endAngle: .degrees(160), clockwise: false)
        c.stroke(smile, with: .color(dark), style: StrokeStyle(lineWidth: 0.03 * u, lineCap: .round))
    }

    /// The island becomes the dome of a flying saucer.
    private static func ufo(_ p: IslandPalette, _ i: CGRect, _ c: inout GraphicsContext) {
        let u = i.height
        let rimY = i.maxY - 0.12 * u
        let saucer = CGRect(x: i.midX - i.width * 0.82, y: rimY - 0.28 * u, width: i.width * 1.64, height: 0.56 * u)
        glow(&c, Path(ellipseIn: saucer), p.second.opacity(0.5), width: 0.08 * u, blur: 0.1 * u)
        c.fill(Path(ellipseIn: saucer.offsetBy(dx: 0, dy: 0.07 * u)), with: .color(darker(p.primary, 0.45)))
        c.fill(Path(ellipseIn: saucer), with: .linearGradient(Gradient(colors: [p.main, darker(p.primary, 0.6)]),
                                                              startPoint: CGPoint(x: i.midX, y: saucer.minY), endPoint: CGPoint(x: i.midX, y: saucer.maxY)))
        c.stroke(Path(ellipseIn: saucer.insetBy(dx: 0.1 * u, dy: 0.08 * u)), with: .color(.white.opacity(0.35)), lineWidth: 0.025 * u)
        for n in 0..<9 {
            let angle = Double.pi * (0.12 + 0.76 * Double(n) / 8)
            let point = CGPoint(x: saucer.midX - cos(angle) * saucer.width * 0.42, y: saucer.midY + sin(angle) * saucer.height * 0.3)
            let dot = CGRect(x: point.x - 0.06 * u, y: point.y - 0.06 * u, width: 0.12 * u, height: 0.12 * u)
            c.drawLayer { layer in
                layer.addFilter(.blur(radius: 0.06 * u))
                layer.fill(Path(ellipseIn: dot.insetBy(dx: -0.05 * u, dy: -0.05 * u)), with: .color(p.highlight))
            }
            c.fill(Path(ellipseIn: dot), with: .color(p.highlight))
        }
        for (side, length) in [(-1.0, 0.55), (1.0, 0.7)] as [(CGFloat, CGFloat)] {
            var trail = Path()
            let start = CGPoint(x: side < 0 ? saucer.minX - 0.15 * u : saucer.maxX + 0.15 * u, y: saucer.midY)
            trail.move(to: start)
            trail.addLine(to: CGPoint(x: start.x + side * length * u, y: start.y - 0.18 * u))
            c.stroke(trail, with: .color(p.second.opacity(0.6)), style: StrokeStyle(lineWidth: 0.05 * u, lineCap: .round, dash: [0.12 * u, 0.1 * u]))
        }
        sparkle(&c, CGPoint(x: i.minX - 1.2 * u, y: i.minY + 0.05 * u), radius: 0.2 * u, color: p.highlight)
        sparkle(&c, CGPoint(x: i.maxX + 1.4 * u, y: i.minY - 0.05 * u), radius: 0.15 * u, color: p.second)
    }

    private static func bow(_ p: IslandPalette, _ i: CGRect, _ c: inout GraphicsContext) {
        let u = i.height
        let shade = darker(p.primary, 0.62)
        for side in [-1.0, 1.0] {
            let knot = CGPoint(x: side < 0 ? i.minX + 0.3 * u : i.maxX - 0.3 * u, y: i.midY)
            let reach = side * 1.55 * u
            // Short ribbon tails flare sideways under the loops.
            var tailPath = Path()
            let tailTop = CGPoint(x: knot.x + side * 0.1 * u, y: i.maxY - 0.15 * u)
            let tailEnd = CGPoint(x: knot.x + side * 1.25 * u, y: i.maxY + 0.18 * u)
            tailPath.move(to: CGPoint(x: tailTop.x, y: tailTop.y - 0.12 * u))
            tailPath.addQuadCurve(to: CGPoint(x: tailEnd.x, y: tailEnd.y - 0.2 * u), control: CGPoint(x: (tailTop.x + tailEnd.x) / 2, y: tailTop.y))
            tailPath.addLine(to: CGPoint(x: tailEnd.x - side * 0.14 * u, y: tailEnd.y - 0.06 * u))
            tailPath.addLine(to: CGPoint(x: tailEnd.x + side * 0.02 * u, y: tailEnd.y + 0.08 * u))
            tailPath.addQuadCurve(to: CGPoint(x: tailTop.x, y: tailTop.y + 0.12 * u), control: CGPoint(x: (tailTop.x + tailEnd.x) / 2, y: tailEnd.y + 0.12 * u))
            tailPath.closeSubpath()
            c.fill(tailPath, with: .linearGradient(Gradient(colors: [shade, p.main]), startPoint: tailTop, endPoint: tailEnd))
            var loop = Path()
            loop.move(to: CGPoint(x: knot.x, y: knot.y - 0.3 * u))
            loop.addCurve(to: CGPoint(x: knot.x + reach, y: knot.y - 0.3 * u),
                          control1: CGPoint(x: knot.x + reach * 0.3, y: knot.y - 1.05 * u),
                          control2: CGPoint(x: knot.x + reach * 1.05, y: knot.y - 1.0 * u))
            loop.addCurve(to: CGPoint(x: knot.x, y: knot.y + 0.25 * u),
                          control1: CGPoint(x: knot.x + reach * 1.05, y: knot.y + 0.5 * u),
                          control2: CGPoint(x: knot.x + reach * 0.35, y: knot.y + 0.6 * u))
            loop.closeSubpath()
            c.fill(loop, with: .linearGradient(Gradient(colors: [shade, p.main, p.main]),
                                               startPoint: knot, endPoint: CGPoint(x: knot.x + reach, y: knot.y)))
            var fold = Path()
            fold.move(to: CGPoint(x: knot.x, y: knot.y + 0.08 * u))
            fold.addQuadCurve(to: CGPoint(x: knot.x + reach * 0.78, y: knot.y + 0.1 * u),
                              control: CGPoint(x: knot.x + reach * 0.4, y: knot.y + 0.4 * u))
            c.stroke(fold, with: .color(shade.opacity(0.8)), style: StrokeStyle(lineWidth: 0.07 * u, lineCap: .round))
            var shine = Path()
            shine.move(to: CGPoint(x: knot.x + reach * 0.3, y: knot.y - 0.52 * u))
            shine.addQuadCurve(to: CGPoint(x: knot.x + reach * 0.85, y: knot.y - 0.45 * u),
                               control: CGPoint(x: knot.x + reach * 0.6, y: knot.y - 0.78 * u))
            c.stroke(shine, with: .color(p.highlight.opacity(0.7)), style: StrokeStyle(lineWidth: 0.06 * u, lineCap: .round))
        }
        c.stroke(pill(i.insetBy(dx: -0.04 * u, dy: -0.04 * u)), with: .color(p.main), lineWidth: 0.08 * u)
    }

    // MARK: Pieces

    private static func bulb(_ c: inout GraphicsContext, at point: CGPoint, color: Color, u: CGFloat) {
        let glass = CGRect(x: point.x - 0.09 * u, y: point.y + 0.06 * u, width: 0.18 * u, height: 0.26 * u)
        c.drawLayer { layer in
            layer.addFilter(.blur(radius: 0.12 * u))
            layer.fill(Path(ellipseIn: glass.insetBy(dx: -0.14 * u, dy: -0.1 * u)), with: .color(color.opacity(0.75)))
        }
        c.fill(Path(roundedRect: CGRect(x: point.x - 0.05 * u, y: point.y - 0.02 * u, width: 0.1 * u, height: 0.1 * u), cornerRadius: 0.02 * u),
               with: .color(Color(white: 0.3)))
        c.fill(Path(ellipseIn: glass), with: .color(color))
        c.fill(Path(ellipseIn: CGRect(x: glass.minX + 0.035 * u, y: glass.minY + 0.045 * u, width: 0.05 * u, height: 0.09 * u)),
               with: .color(.white.opacity(0.75)))
    }

    private static func leaf(_ c: inout GraphicsContext, at point: CGPoint, angle: CGFloat, length: CGFloat, color: Color) {
        var path = Path()
        path.move(to: .zero)
        path.addQuadCurve(to: CGPoint(x: length, y: 0), control: CGPoint(x: length * 0.5, y: -length * 0.42))
        path.addQuadCurve(to: .zero, control: CGPoint(x: length * 0.5, y: length * 0.42))
        let transform = CGAffineTransform(translationX: point.x, y: point.y).rotated(by: angle)
        c.fill(path.applying(transform), with: .color(color))
        var vein = Path()
        vein.move(to: .zero)
        vein.addLine(to: CGPoint(x: length * 0.8, y: 0))
        c.stroke(vein.applying(transform), with: .color(.black.opacity(0.18)), lineWidth: length * 0.05)
    }

    private static func flower(_ c: inout GraphicsContext, at point: CGPoint, radius: CGFloat, petal: Color, center: Color) {
        for n in 0..<5 {
            let angle = Double(n) * 72 - 90
            let petalCenter = polar(point, radius * 0.62, angle)
            c.fill(Path(ellipseIn: CGRect(x: petalCenter.x - radius * 0.5, y: petalCenter.y - radius * 0.5, width: radius, height: radius)),
                   with: .color(petal))
        }
        c.fill(Path(ellipseIn: CGRect(x: point.x - radius * 0.32, y: point.y - radius * 0.32, width: radius * 0.64, height: radius * 0.64)),
               with: .color(center))
    }

    private static func sparkle(_ c: inout GraphicsContext, _ center: CGPoint, radius r: CGFloat, color: Color) {
        var path = Path()
        let k = r * 0.2
        path.move(to: CGPoint(x: center.x, y: center.y - r))
        path.addQuadCurve(to: CGPoint(x: center.x + r, y: center.y), control: CGPoint(x: center.x + k, y: center.y - k))
        path.addQuadCurve(to: CGPoint(x: center.x, y: center.y + r), control: CGPoint(x: center.x + k, y: center.y + k))
        path.addQuadCurve(to: CGPoint(x: center.x - r, y: center.y), control: CGPoint(x: center.x - k, y: center.y + k))
        path.addQuadCurve(to: CGPoint(x: center.x, y: center.y - r), control: CGPoint(x: center.x - k, y: center.y - k))
        c.drawLayer { layer in
            layer.addFilter(.blur(radius: r * 0.5))
            layer.fill(path, with: .color(color.opacity(0.8)))
        }
        c.fill(path, with: .color(color))
    }

    private static func glow(_ c: inout GraphicsContext, _ path: Path, _ color: Color, width: CGFloat, blur: CGFloat) {
        c.drawLayer { layer in
            layer.addFilter(.blur(radius: blur))
            layer.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
    }

    private static func pill(_ rect: CGRect) -> Path { Path(roundedRect: rect, cornerRadius: rect.height / 2) }

    private static func polar(_ origin: CGPoint, _ radius: CGFloat, _ degrees: Double) -> CGPoint {
        let radians = degrees * .pi / 180
        return CGPoint(x: origin.x + radius * cos(radians), y: origin.y + radius * sin(radians))
    }

    private static func quad(_ a: CGPoint, _ c: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        let m = 1 - t
        return CGPoint(x: m * m * a.x + 2 * m * t * c.x + t * t * b.x, y: m * m * a.y + 2 * m * t * c.y + t * t * b.y)
    }

    private static func cubic(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint, _ t: CGFloat) -> CGPoint {
        let m = 1 - t
        let x = m * m * m * a.x + 3 * m * m * t * b.x + 3 * m * t * t * c.x + t * t * t * d.x
        let y = m * m * m * a.y + 3 * m * m * t * b.y + 3 * m * t * t * c.y + t * t * t * d.y
        return CGPoint(x: x, y: y)
    }

    private static func scaleAbout(_ point: CGPoint, _ factor: CGFloat) -> CGAffineTransform {
        CGAffineTransform(translationX: point.x, y: point.y).scaledBy(x: factor, y: factor).translatedBy(x: -point.x, y: -point.y)
    }

    private static func luminance(_ rgb: IslandPalette.RGB) -> Double { 0.2126 * rgb.red + 0.7152 * rgb.green + 0.0722 * rgb.blue }

    private static func darker(_ rgb: IslandPalette.RGB, _ factor: Double) -> Color {
        Color(red: rgb.red * factor, green: rgb.green * factor, blue: rgb.blue * factor)
    }
}
