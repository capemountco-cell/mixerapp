import SwiftUI
import UIKit

/// A glass or tool described as a lathe profile: (radius, height) pairs from the bottom up, in scene units.
struct LatheProfile {
    var pts: [CGPoint]          // x = radius, y = height
    var liquidFrom: CGFloat
    var liquidTo: CGFloat

    var height: CGFloat { pts.last?.y ?? 1 }
    var topRadius: CGFloat { pts.last?.x ?? 0.3 }

    func radius(at h: CGFloat) -> CGFloat {
        guard let first = pts.first else { return 0 }
        if h <= first.y { return first.x }
        for i in 1..<pts.count where h <= pts[i].y {
            let a = pts[i - 1], b = pts[i]
            let t = b.y == a.y ? 0 : (h - a.y) / (b.y - a.y)
            return a.x + (b.x - a.x) * t
        }
        return pts.last!.x
    }
}

enum VesselMaterial { case glass, metal, copper }

/// Manual-style isometric drawing: clean ink outlines, flat fills, drink-colored liquid.
enum IsoRenderer {
    static let ink = Color(red: 0.12, green: 0.12, blue: 0.16)
    static let paper = Color(red: 0.98, green: 0.97, blue: 0.95)
    static let k: CGFloat = 0.32   // ellipse squash for the isometric look

    private static func P(_ r: CGFloat, _ h: CGFloat) -> CGPoint { CGPoint(x: r, y: h) }

    static func profile(for glass: Glass) -> LatheProfile {
        switch glass {
        case .rocks: return .init(pts: [P(0.40, 0), P(0.44, 0.62)], liquidFrom: 0.07, liquidTo: 0.56)
        case .highball: return .init(pts: [P(0.30, 0), P(0.32, 1.15)], liquidFrom: 0.06, liquidTo: 1.06)
        case .collins: return .init(pts: [P(0.26, 0), P(0.27, 1.30)], liquidFrom: 0.06, liquidTo: 1.20)
        case .coupe: return .init(pts: [P(0.28, 0), P(0.28, 0.03), P(0.04, 0.06), P(0.04, 0.42), P(0.12, 0.46), P(0.36, 0.56), P(0.46, 0.66)], liquidFrom: 0.45, liquidTo: 0.63)
        case .martini: return .init(pts: [P(0.28, 0), P(0.28, 0.03), P(0.035, 0.06), P(0.035, 0.45), P(0.55, 0.88)], liquidFrom: 0.47, liquidTo: 0.84)
        case .nickNora: return .init(pts: [P(0.26, 0), P(0.26, 0.03), P(0.035, 0.06), P(0.035, 0.42), P(0.16, 0.48), P(0.30, 0.62), P(0.33, 0.80)], liquidFrom: 0.45, liquidTo: 0.75)
        case .margarita: return .init(pts: [P(0.28, 0), P(0.28, 0.03), P(0.04, 0.06), P(0.04, 0.40), P(0.18, 0.48), P(0.20, 0.55), P(0.45, 0.62), P(0.55, 0.70)], liquidFrom: 0.44, liquidTo: 0.67)
        case .mule: return .init(pts: [P(0.38, 0), P(0.42, 0.72)], liquidFrom: 0.06, liquidTo: 0.66)
        case .flute: return .init(pts: [P(0.24, 0), P(0.24, 0.03), P(0.03, 0.06), P(0.03, 0.40), P(0.13, 0.46), P(0.18, 1.15)], liquidFrom: 0.45, liquidTo: 1.08)
        case .wine: return .init(pts: [P(0.28, 0), P(0.28, 0.03), P(0.035, 0.06), P(0.035, 0.42), P(0.28, 0.50), P(0.40, 0.68), P(0.34, 0.92)], liquidFrom: 0.46, liquidTo: 0.80)
        case .hurricane: return .init(pts: [P(0.26, 0), P(0.26, 0.04), P(0.06, 0.08), P(0.06, 0.22), P(0.22, 0.30), P(0.32, 0.60), P(0.24, 0.82), P(0.36, 1.15)], liquidFrom: 0.26, liquidTo: 1.08)
        case .shot: return .init(pts: [P(0.20, 0), P(0.24, 0.45)], liquidFrom: 0.08, liquidTo: 0.40)
        case .irishCoffee: return .init(pts: [P(0.26, 0), P(0.26, 0.03), P(0.05, 0.06), P(0.05, 0.25), P(0.26, 0.30), P(0.30, 0.80)], liquidFrom: 0.31, liquidTo: 0.76)
        }
    }

    static let tin = LatheProfile(pts: [P(0.28, 0), P(0.38, 1.0)], liquidFrom: 0.05, liquidTo: 0.9)
    static let smallTin = LatheProfile(pts: [P(0.34, 0), P(0.27, 0.55)], liquidFrom: 0, liquidTo: 0)
    static let mixingGlass = LatheProfile(pts: [P(0.34, 0), P(0.37, 0.92)], liquidFrom: 0.08, liquidTo: 0.85)
    static let blenderJar = LatheProfile(pts: [P(0.28, 0), P(0.42, 1.1)], liquidFrom: 0.05, liquidTo: 1.0)

    // MARK: Primitives

    static func halfEllipse(_ p: inout Path, center: CGPoint, r: CGFloat, front: Bool) {
        let t = CGAffineTransform(translationX: center.x, y: center.y).scaledBy(x: 1, y: k)
        p.addRelativeArc(center: .zero, radius: r, startAngle: .degrees(front ? 0 : 180), delta: .degrees(180), transform: t)
    }

    static func ellipse(center: CGPoint, r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r * k, width: r * 2, height: r * 2 * k))
    }

    static func lathePath(_ prof: LatheProfile, base: CGPoint, s: CGFloat, from h0: CGFloat, to h1: CGFloat) -> Path {
        let hs = [h0] + prof.pts.map(\.y).filter { $0 > h0 && $0 < h1 } + [h1]
        func left(_ h: CGFloat) -> CGPoint { CGPoint(x: base.x - prof.radius(at: h) * s, y: base.y - h * s) }
        func right(_ h: CGFloat) -> CGPoint { CGPoint(x: base.x + prof.radius(at: h) * s, y: base.y - h * s) }
        var p = Path()
        p.move(to: left(hs[0]))
        for h in hs.dropFirst() { p.addLine(to: left(h)) }
        halfEllipse(&p, center: CGPoint(x: base.x, y: base.y - h1 * s), r: prof.radius(at: h1) * s, front: false)
        for h in hs.reversed().dropFirst() { p.addLine(to: right(h)) }
        halfEllipse(&p, center: CGPoint(x: base.x, y: base.y - h0 * s), r: prof.radius(at: h0) * s, front: true)
        p.closeSubpath()
        return p
    }

    // MARK: Vessels

    static func drawVessel(_ gc: GraphicsContext, _ prof: LatheProfile, base: CGPoint, s: CGFloat, material: VesselMaterial = .glass,
                           fill: Double = 0, liquid: Color = .orange, ice: Bool = false, bubbles: Bool = false, time: Double = 0,
                           lineWidth: CGFloat = 2) {
        let body = lathePath(prof, base: base, s: s, from: 0, to: prof.height)
        switch material {
        case .glass:
            gc.fill(body, with: .color(Color(red: 0.86, green: 0.93, blue: 0.97).opacity(0.55)))
        case .metal:
            gc.fill(body, with: .linearGradient(Gradient(colors: [Color(white: 0.62), Color(white: 0.93), Color(white: 0.7)]),
                                                startPoint: CGPoint(x: base.x - prof.topRadius * s, y: base.y),
                                                endPoint: CGPoint(x: base.x + prof.topRadius * s, y: base.y)))
        case .copper:
            gc.fill(body, with: .linearGradient(Gradient(colors: [Color(red: 0.62, green: 0.31, blue: 0.16), Color(red: 0.93, green: 0.6, blue: 0.4), Color(red: 0.7, green: 0.36, blue: 0.2)]),
                                                startPoint: CGPoint(x: base.x - prof.topRadius * s, y: base.y),
                                                endPoint: CGPoint(x: base.x + prof.topRadius * s, y: base.y)))
        }

        let level = prof.liquidFrom + (prof.liquidTo - prof.liquidFrom) * CGFloat(max(0, min(1, fill)))
        if material == .glass, fill > 0.01 {
            let liq = lathePath(prof, base: base, s: s, from: prof.liquidFrom, to: level)
            gc.fill(liq, with: .color(liquid.opacity(0.88)))
            gc.fill(ellipse(center: CGPoint(x: base.x, y: base.y - level * s), r: prof.radius(at: level) * s),
                    with: .color(liquid.blend(with: .white, amount: 0.35)))
            if bubbles {
                for i in 0..<7 {
                    let phase = (time * 0.6 + Double(i) * 0.37).truncatingRemainder(dividingBy: 1)
                    let h = prof.liquidFrom + (level - prof.liquidFrom) * CGFloat(phase)
                    let r = prof.radius(at: h) * s * 0.7
                    let x = base.x + r * CGFloat(sin(Double(i) * 2.1))
                    let pt = CGPoint(x: x, y: base.y - h * s)
                    gc.stroke(Path(ellipseIn: CGRect(x: pt.x - 2, y: pt.y - 2, width: 4, height: 4)), with: .color(.white.opacity(0.9)), lineWidth: 1)
                }
            }
        }
        if ice, material == .glass {
            let iceH = fill > 0.05 ? level : prof.liquidFrom + (prof.liquidTo - prof.liquidFrom) * 0.4
            let r = prof.radius(at: iceH) * s
            let a = min(r * 0.42, s * 0.11)
            for (dx, dy) in [(-0.45, 0.2), (0.35, 0.05), (-0.05, -0.25)] {
                cube(gc, center: CGPoint(x: base.x + r * CGFloat(dx), y: base.y - iceH * s + a * CGFloat(dy) * 2), a: a)
            }
        }
        gc.stroke(body, with: .color(ink), style: StrokeStyle(lineWidth: lineWidth, lineJoin: .round))
        gc.stroke(ellipse(center: CGPoint(x: base.x, y: base.y - prof.height * s), r: prof.topRadius * s), with: .color(ink), lineWidth: lineWidth)
        // Shine.
        do {
            var shine = Path()
            let h0 = prof.height * 0.25, h1 = prof.height * 0.8
            shine.move(to: CGPoint(x: base.x - prof.radius(at: h0) * s * 0.72, y: base.y - h0 * s))
            shine.addLine(to: CGPoint(x: base.x - prof.radius(at: h1) * s * 0.72, y: base.y - h1 * s))
            gc.stroke(shine, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
    }

    static func cube(_ gc: GraphicsContext, center c: CGPoint, a: CGFloat) {
        let T = CGPoint(x: c.x, y: c.y - a * 0.5)
        func pt(_ dx: CGFloat, _ dy: CGFloat) -> CGPoint { CGPoint(x: T.x + dx, y: T.y + dy) }
        var top = Path(); top.addLines([pt(0, -a / 2), pt(a, 0), pt(0, a / 2), pt(-a, 0)]); top.closeSubpath()
        var left = Path(); left.addLines([pt(-a, 0), pt(0, a / 2), pt(0, a * 1.5), pt(-a, a)]); left.closeSubpath()
        var right = Path(); right.addLines([pt(0, a / 2), pt(a, 0), pt(a, a), pt(0, a * 1.5)]); right.closeSubpath()
        gc.fill(top, with: .color(.white.opacity(0.95)))
        gc.fill(left, with: .color(Color(red: 0.78, green: 0.9, blue: 0.98)))
        gc.fill(right, with: .color(Color(red: 0.88, green: 0.95, blue: 1)))
        for p in [top, left, right] { gc.stroke(p, with: .color(ink), lineWidth: 1.1) }
    }

    static func mat(_ gc: GraphicsContext, center c: CGPoint, width w: CGFloat) {
        let h = w * 0.42
        var p = Path()
        p.addLines([CGPoint(x: c.x, y: c.y - h / 2), CGPoint(x: c.x + w / 2, y: c.y), CGPoint(x: c.x, y: c.y + h / 2), CGPoint(x: c.x - w / 2, y: c.y)])
        p.closeSubpath()
        gc.fill(p, with: .color(Color(red: 0.2, green: 0.21, blue: 0.24)))
        // Grip grid.
        var grid = Path()
        for i in 1..<8 {
            let t = CGFloat(i) / 8
            grid.move(to: CGPoint(x: c.x - w / 2 * (1 - t), y: c.y - h / 2 * t))
            grid.addLine(to: CGPoint(x: c.x + w / 2 * t, y: c.y + h / 2 * (1 - t)))
            grid.move(to: CGPoint(x: c.x + w / 2 * (1 - t), y: c.y - h / 2 * t))
            grid.addLine(to: CGPoint(x: c.x - w / 2 * t, y: c.y + h / 2 * (1 - t)))
        }
        gc.stroke(grid, with: .color(.white.opacity(0.08)), lineWidth: 1)
        gc.stroke(p, with: .color(ink), lineWidth: 2)
    }

    static func shadow(_ gc: GraphicsContext, base: CGPoint, r: CGFloat) {
        gc.fill(ellipse(center: CGPoint(x: base.x + r * 0.15, y: base.y + 2), r: r * 1.1), with: .color(.black.opacity(0.25)))
    }

    /// Bottle drawn from its base (0,0) up to its mouth (0,-length) in the context's local space.
    static func bottle(_ gc: GraphicsContext, length L: CGFloat, color: Color, label: String) {
        let w = L * 0.34
        var body = Path(roundedRect: CGRect(x: -w / 2, y: -L * 0.68, width: w, height: L * 0.68), cornerRadius: w * 0.18)
        body.addPath(Path(roundedRect: CGRect(x: -w * 0.16, y: -L, width: w * 0.32, height: L * 0.4), cornerRadius: w * 0.08))
        gc.fill(body, with: .color(color))
        let labelRect = CGRect(x: -w * 0.42, y: -L * 0.5, width: w * 0.84, height: L * 0.26)
        gc.fill(Path(roundedRect: labelRect, cornerRadius: 3), with: .color(.white))
        gc.stroke(Path(roundedRect: labelRect, cornerRadius: 3), with: .color(ink), lineWidth: 1)
        var g = gc
        g.translateBy(x: labelRect.midX, y: labelRect.midY)
        g.rotate(by: .degrees(-90))
        g.draw(Text(label).font(.system(size: max(7, L * 0.085), weight: .heavy)).foregroundColor(ink), at: .zero)
        gc.stroke(body, with: .color(ink), lineWidth: 2)
    }

    static func arrow(_ gc: GraphicsContext, from a: CGPoint, to b: CGPoint, bend: CGFloat = 30) {
        var p = Path()
        p.move(to: a)
        let mid = CGPoint(x: (a.x + b.x) / 2 + bend, y: (a.y + b.y) / 2 - bend)
        p.addQuadCurve(to: b, control: mid)
        gc.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [6, 5]))
        let angle = atan2(b.y - mid.y, b.x - mid.x)
        var head = Path()
        head.move(to: b)
        head.addLine(to: CGPoint(x: b.x - 11 * cos(angle - 0.45), y: b.y - 11 * sin(angle - 0.45)))
        head.move(to: b)
        head.addLine(to: CGPoint(x: b.x - 11 * cos(angle + 0.45), y: b.y - 11 * sin(angle + 0.45)))
        gc.stroke(head, with: .color(ink), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
    }

    static func garnish(_ gc: GraphicsContext, _ text: String, at c: CGPoint, size: CGFloat) {
        let t = text.normalizedKey
        func circle(_ r: CGFloat, _ at: CGPoint) -> Path { Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2)) }
        if t.contains("bean") {
            for i in 0..<3 {
                let p = CGPoint(x: c.x + CGFloat(i - 1) * size * 0.35, y: c.y + (i == 1 ? -size * 0.12 : 0))
                let bean = Path(ellipseIn: CGRect(x: p.x - size * 0.14, y: p.y - size * 0.09, width: size * 0.28, height: size * 0.18))
                gc.fill(bean, with: .color(Color(red: 0.3, green: 0.18, blue: 0.1)))
                gc.stroke(bean, with: .color(ink), lineWidth: 1)
            }
        } else if t.contains("cherry") && !t.contains("wheel") && !t.contains("wedge") && !t.contains("peel") {
            var stem = Path(); stem.move(to: CGPoint(x: c.x, y: c.y - size * 0.2)); stem.addQuadCurve(to: CGPoint(x: c.x + size * 0.3, y: c.y - size * 0.7), control: CGPoint(x: c.x + size * 0.05, y: c.y - size * 0.6))
            gc.stroke(stem, with: .color(Color(red: 0.3, green: 0.4, blue: 0.1)), lineWidth: 2.5)
            gc.fill(circle(size * 0.26, c), with: .color(Color(red: 0.7, green: 0.05, blue: 0.1)))
            gc.stroke(circle(size * 0.26, c), with: .color(ink), lineWidth: 1.5)
        } else if t.contains("mint") {
            for (i, ang) in [-0.7, 0.0, 0.7].enumerated() {
                var g = gc
                g.translateBy(x: c.x, y: c.y)
                g.rotate(by: .radians(ang))
                let leaf = Path(ellipseIn: CGRect(x: -size * 0.15, y: -size * (0.75 - Double(i) * 0.05), width: size * 0.3, height: size * 0.6))
                g.fill(leaf, with: .color(Color(red: 0.2, green: 0.6, blue: 0.25)))
                g.stroke(leaf, with: .color(ink), lineWidth: 1.2)
            }
        } else if t.contains("peel") || t.contains("twist") {
            var p = Path()
            p.move(to: CGPoint(x: c.x - size * 0.4, y: c.y))
            p.addCurve(to: CGPoint(x: c.x + size * 0.4, y: c.y - size * 0.3), control1: CGPoint(x: c.x - size * 0.1, y: c.y - size * 0.6), control2: CGPoint(x: c.x + size * 0.1, y: c.y + size * 0.3))
            let color = t.contains("lemon") ? Color(red: 0.98, green: 0.82, blue: 0.2) : Color(red: 0.98, green: 0.55, blue: 0.1)
            gc.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: size * 0.22, lineCap: .round))
            gc.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: size * 0.16, lineCap: .round))
        } else if t.contains("pineapple") {
            var p = Path(); p.addLines([CGPoint(x: c.x - size * 0.35, y: c.y), CGPoint(x: c.x + size * 0.35, y: c.y), CGPoint(x: c.x, y: c.y - size * 0.5)]); p.closeSubpath()
            gc.fill(p, with: .color(Color(red: 0.99, green: 0.85, blue: 0.2))); gc.stroke(p, with: .color(ink), lineWidth: 1.5)
            for dx in [-0.12, 0.0, 0.12] {
                var leaf = Path(); leaf.move(to: CGPoint(x: c.x + size * CGFloat(dx), y: c.y - size * 0.45)); leaf.addLine(to: CGPoint(x: c.x + size * CGFloat(dx * 2.5), y: c.y - size * 1.0))
                gc.stroke(leaf, with: .color(Color(red: 0.2, green: 0.55, blue: 0.2)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
        } else if t.contains("olive") {
            var pick = Path(); pick.move(to: CGPoint(x: c.x - size * 0.5, y: c.y + size * 0.3)); pick.addLine(to: CGPoint(x: c.x + size * 0.5, y: c.y - size * 0.5))
            gc.stroke(pick, with: .color(Color(red: 0.6, green: 0.45, blue: 0.25)), lineWidth: 2)
            for i in 0..<2 { let p = CGPoint(x: c.x - size * 0.1 + CGFloat(i) * size * 0.25, y: c.y - CGFloat(i) * size * 0.2)
                gc.fill(circle(size * 0.14, p), with: .color(Color(red: 0.45, green: 0.55, blue: 0.15))); gc.stroke(circle(size * 0.14, p), with: .color(ink), lineWidth: 1) }
        } else if t.contains("cucumber") {
            var p = Path(); p.move(to: CGPoint(x: c.x - size * 0.5, y: c.y))
            for i in 1...4 { p.addQuadCurve(to: CGPoint(x: c.x - size * 0.5 + CGFloat(i) * size * 0.25, y: c.y), control: CGPoint(x: c.x - size * 0.5 + (CGFloat(i) - 0.5) * size * 0.25, y: c.y + (i % 2 == 0 ? 1 : -1) * size * 0.3)) }
            gc.stroke(p, with: .color(Color(red: 0.3, green: 0.6, blue: 0.3)), style: StrokeStyle(lineWidth: size * 0.12, lineCap: .round))
        } else {
            // Citrus wheel / wedge.
            let color: Color = t.contains("lemon") ? Color(red: 0.98, green: 0.85, blue: 0.25) : t.contains("orange") ? Color(red: 0.98, green: 0.6, blue: 0.15) : Color(red: 0.55, green: 0.78, blue: 0.25)
            let r = size * 0.42
            gc.fill(circle(r, c), with: .color(color))
            gc.fill(circle(r * 0.8, c), with: .color(color.blend(with: .white, amount: 0.45)))
            var seg = Path()
            for i in 0..<8 {
                let a = Double(i) * .pi / 4
                seg.move(to: c); seg.addLine(to: CGPoint(x: c.x + r * 0.8 * CGFloat(cos(a)), y: c.y + r * 0.8 * CGFloat(sin(a))))
            }
            gc.stroke(seg, with: .color(color), lineWidth: 1.5)
            gc.stroke(circle(r, c), with: .color(ink), lineWidth: 1.5)
        }
    }

    static func bottleColor(for name: String) -> Color {
        let k = name.normalizedKey
        if k.contains("juice") || k.contains("lime") || k.contains("lemon") { return Color(red: 0.55, green: 0.75, blue: 0.3) }
        if k.contains("syrup") || k.contains("agave") { return Color(red: 0.85, green: 0.65, blue: 0.3) }
        if k.contains("whisk") || k.contains("bourbon") || k.contains("rye") || k.contains("rum") && k.contains("dark") { return Color(red: 0.55, green: 0.3, blue: 0.12) }
        if k.contains("campari") || k.contains("aperol") || k.contains("vermouth") || k.contains("cranberry") { return Color(red: 0.75, green: 0.15, blue: 0.15) }
        if k.contains("soda") || k.contains("tonic") || k.contains("ginger") || k.contains("prosecco") || k.contains("champagne") { return Color(red: 0.35, green: 0.6, blue: 0.75) }
        if k.contains("bitters") { return Color(red: 0.6, green: 0.25, blue: 0.1) }
        if k.contains("coffee") || k.contains("espresso") { return Color(red: 0.25, green: 0.15, blue: 0.1) }
        return Color(red: 0.3, green: 0.45, blue: 0.4)
    }
}

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        if s.count == 6 {
            self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
        } else {
            self.init(red: 0.85, green: 0.27, blue: 0.56)
        }
    }

    /// Simple RGB blend (works on iOS 17, unlike Color.mix which is iOS 18).
    func blend(with other: Color, amount: Double) -> Color {
        let a = UIColor(self), b = UIColor(other)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t = CGFloat(amount)
        return Color(red: Double(r1 + (r2 - r1) * t), green: Double(g1 + (g2 - g1) * t), blue: Double(b1 + (b2 - b1) * t), opacity: Double(a1 + (a2 - a1) * t))
    }
}
