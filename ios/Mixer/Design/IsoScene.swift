import SwiftUI

/// Draws one Build Guide step as an animated isometric scene.
struct IsoSceneView: View {
    let recipe: Recipe
    let step: BuildStep
    let previous: BuildStep?
    let startedAt: Date

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { gc, size in
                let elapsed = timeline.date.timeIntervalSince(startedAt)
                IsoScene.draw(gc, size: size, recipe: recipe, step: step, previous: previous, elapsed: elapsed)
            }
        }
        .background(IsoRenderer.paper)
        .accessibilityLabel(step.title)
    }
}

enum IsoScene {
    static func ease(_ t: Double) -> Double { t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2 }

    static func draw(_ gc: GraphicsContext, size: CGSize, recipe: Recipe, step: BuildStep, previous: BuildStep?, elapsed: Double) {
        let W = size.width, H = size.height
        let t = ease(min(1, max(0, elapsed / 1.8)))
        let s = min(W * 0.3, H * 0.36)
        let liquid = Color(hex: recipe.colorHex)
        let hasMixer = [.shake, .stir, .blend].contains(recipe.method)
        let matCenter = CGPoint(x: W * 0.5, y: H * 0.78)
        IsoRenderer.mat(gc, center: matCenter, width: W * 0.92)

        let glassBase = hasMixer ? CGPoint(x: W * 0.68, y: H * 0.82) : CGPoint(x: W * 0.5, y: H * 0.82)
        let vesselBase = CGPoint(x: W * 0.32, y: H * 0.8)
        let gProf = IsoRenderer.profile(for: recipe.glass)
        let vProf: LatheProfile = recipe.method == .stir ? IsoRenderer.mixingGlass : recipe.method == .blend ? IsoRenderer.blenderJar : IsoRenderer.tin
        let vMaterial: VesselMaterial = recipe.method == .shake ? .metal : .glass
        let gMaterial: VesselMaterial = recipe.glass == .mule ? .copper : .glass

        let prevGlassFill = previous?.glassFill ?? 0
        let prevVesselFill = previous?.vesselFill ?? 0
        let glassFill = prevGlassFill + (step.glassFill - prevGlassFill) * t
        let vesselFill = prevVesselFill + (step.vesselFill - prevVesselFill) * t
        let glassIce = step.glassIce && ((previous?.glassIce ?? false) || !isIce(step.action) || t > 0.85)
        let vesselIce = step.vesselIce && ((previous?.vesselIce ?? false) || !isIce(step.action) || t > 0.85)
        let gs = s * (recipe.glass == .collins || recipe.glass == .highball || recipe.glass == .flute || recipe.glass == .hurricane ? 0.85 : 1)

        var drawGlass = true
        var drawVesselStatic = hasMixer

        switch step.action {
        case .shake, .strain:
            drawVesselStatic = false
        case .grabGlass:
            drawGlass = false
        default: break
        }

        // Working vessel.
        if drawVesselStatic {
            IsoRenderer.shadow(gc, base: vesselBase, r: vProf.pts[0].x * s)
            if recipe.method == .blend { blenderBase(gc, base: vesselBase, s: s) }
            let jitter = step.action == .blend ? CGFloat(sin(elapsed * 45)) * 1.5 : 0
            IsoRenderer.drawVessel(gc, vProf, base: CGPoint(x: vesselBase.x + jitter, y: vesselBase.y - (recipe.method == .blend ? s * 0.18 : 0)), s: s,
                                   material: vMaterial, fill: vesselFill, liquid: liquid, ice: vesselIce)
        }

        // Serving glass.
        if drawGlass {
            IsoRenderer.shadow(gc, base: glassBase, r: gProf.pts[0].x * gs)
            if recipe.glass == .mule { muleHandle(gc, base: glassBase, s: gs) }
            IsoRenderer.drawVessel(gc, gProf, base: glassBase, s: gs, material: gMaterial, fill: glassFill, liquid: liquid,
                                   ice: glassIce, bubbles: isTop(step.action) || recipe.ingredients.contains { $0.unit == .top }, time: elapsed)
        }

        let glassTop = CGPoint(x: glassBase.x, y: glassBase.y - gProf.height * gs)
        let vesselTop = CGPoint(x: vesselBase.x, y: vesselBase.y - vProf.height * s)
        let activeTop = step.vessel == .glass || !hasMixer ? glassTop : vesselTop

        switch step.action {
        case .grabGlass:
            let slide = CGFloat(1 - t) * W * 0.4
            let base = CGPoint(x: glassBase.x + slide, y: glassBase.y)
            IsoRenderer.shadow(gc, base: base, r: gProf.pts[0].x * gs)
            if recipe.glass == .mule { muleHandle(gc, base: base, s: gs) }
            IsoRenderer.drawVessel(gc, gProf, base: base, s: gs, material: gMaterial)
            if t < 0.95 { IsoRenderer.arrow(gc, from: CGPoint(x: W * 0.95, y: H * 0.45), to: CGPoint(x: base.x + 20, y: base.y - gProf.height * gs - 14), bend: -20) }

        case .chillGlass:
            for i in 0..<14 {
                let a = Double(i) * 0.9 + elapsed * 0.4
                let r = gProf.topRadius * gs * CGFloat(0.4 + 0.6 * abs(sin(Double(i))))
                let p = CGPoint(x: glassTop.x + r * CGFloat(cos(a)), y: glassTop.y + gProf.height * gs * 0.4 * CGFloat(abs(sin(a * 1.3))))
                gc.fill(Path(ellipseIn: CGRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4)), with: .color(.white))
                gc.stroke(Path(ellipseIn: CGRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4)), with: .color(IsoRenderer.ink.opacity(0.4)), lineWidth: 0.6)
            }
            gc.draw(Text(Image(systemName: "snowflake")).font(.system(size: s * 0.28, weight: .bold)).foregroundColor(Color(red: 0.3, green: 0.6, blue: 0.9)),
                    at: CGPoint(x: glassTop.x + gProf.topRadius * gs + 24, y: glassTop.y - 18))

        case .rim(let what):
            var rim = IsoRenderer.ellipse(center: glassTop, r: gProf.topRadius * gs)
            rim = rim.trimmedPath(from: 0, to: t)
            gc.stroke(rim, with: .color(IsoRenderer.ink), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            gc.stroke(rim, with: .color(what == "sugar" ? Color(red: 1, green: 0.9, blue: 0.95) : .white), style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: [2, 2]))

        case .muddle:
            let lift = CGFloat(abs(sin(elapsed * .pi * 1.6))) * s * 0.3
            let top = activeTop
            var g = gc
            g.translateBy(x: top.x, y: top.y - s * 0.3 - lift)
            let rod = Path(roundedRect: CGRect(x: -s * 0.05, y: 0, width: s * 0.1, height: s * 0.85), cornerRadius: s * 0.04)
            g.fill(rod, with: .color(Color(red: 0.75, green: 0.55, blue: 0.32)))
            g.stroke(rod, with: .color(IsoRenderer.ink), lineWidth: 2)
            IsoRenderer.arrow(gc, from: CGPoint(x: top.x + s * 0.4, y: top.y - s * 0.45), to: CGPoint(x: top.x + s * 0.4, y: top.y - s * 0.05), bend: 0)

        case .pour(let ing):
            pour(gc, into: activeTop, ingredient: ing.name, t: t, s: s, liquid: ing.name.normalizedKey.contains("lime") ? Color(red: 0.8, green: 0.9, blue: 0.5) : liquid)

        case .top(let ing):
            pour(gc, into: glassTop, ingredient: ing.name, t: t, s: s, liquid: Color(red: 0.85, green: 0.93, blue: 1))

        case .addIce:
            let target = activeTop
            if t < 0.85 {
                for i in 0..<3 {
                    let drop = CGFloat(1 - t) * s * 1.2 + CGFloat(i) * s * 0.16
                    IsoRenderer.cube(gc, center: CGPoint(x: target.x + CGFloat(i - 1) * s * 0.12, y: target.y - drop), a: s * 0.09)
                }
            }
            let scoop = Path(roundedRect: CGRect(x: target.x + s * 0.15, y: target.y - s * 1.35, width: s * 0.5, height: s * 0.28), cornerRadius: 6)
            gc.fill(scoop, with: .color(Color(white: 0.85))); gc.stroke(scoop, with: .color(IsoRenderer.ink), lineWidth: 2)

        case .shake:
            let phase = sin(elapsed * 2 * .pi * 3)
            var g = gc
            let pivot = CGPoint(x: vesselBase.x + s * 0.1, y: vesselBase.y - s * 0.9)
            g.translateBy(x: pivot.x + CGFloat(phase) * s * 0.12, y: pivot.y - CGFloat(phase) * s * 0.08)
            g.rotate(by: .degrees(-28))
            IsoRenderer.drawVessel(g, IsoRenderer.tin, base: CGPoint(x: 0, y: s * 0.55), s: s, material: .metal)
            IsoRenderer.drawVessel(g, IsoRenderer.smallTin, base: CGPoint(x: 0, y: s * 0.55 - s * 0.85), s: s, material: .metal)
            // Motion lines.
            for side in [-1.0, 1.0] {
                for j in 0..<3 {
                    var l = Path()
                    let y = pivot.y - s * 0.3 + CGFloat(j) * s * 0.22
                    let x = pivot.x + CGFloat(side) * s * (0.62 + 0.04 * CGFloat(j))
                    l.move(to: CGPoint(x: x, y: y)); l.addLine(to: CGPoint(x: x + CGFloat(side) * s * 0.18, y: y - s * 0.06))
                    gc.stroke(l, with: .color(IsoRenderer.ink.opacity(0.4 + 0.6 * abs(phase))), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                }
            }
            if step.vesselIce, elapsed.truncatingRemainder(dividingBy: 0.33) < 0.16 {
                gc.draw(Text("CLACK").font(.system(size: s * 0.12, weight: .black)).foregroundColor(IsoRenderer.ink.opacity(0.6)),
                        at: CGPoint(x: pivot.x - s * 0.7, y: pivot.y - s * 0.75))
            }

        case .stir:
            let r = vProf.topRadius * s * 0.45
            let x = vesselTop.x + r * CGFloat(cos(elapsed * 2 * .pi * 1.2))
            var spoon = Path()
            spoon.move(to: CGPoint(x: x, y: vesselTop.y - s * 0.55))
            spoon.addLine(to: CGPoint(x: vesselTop.x + (x - vesselTop.x) * 0.3, y: vesselBase.y - s * 0.15))
            gc.stroke(spoon, with: .color(IsoRenderer.ink), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            gc.stroke(spoon, with: .color(Color(white: 0.85)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            var swirl = Path()
            swirl.addRelativeArc(center: .zero, radius: vProf.topRadius * s * 1.25, startAngle: .degrees(200), delta: .degrees(140),
                                 transform: CGAffineTransform(translationX: vesselTop.x, y: vesselTop.y + s * 0.05).scaledBy(x: 1, y: IsoRenderer.k))
            gc.stroke(swirl, with: .color(IsoRenderer.ink), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [6, 5]))

        case .blend:
            for i in 0..<3 {
                var p = Path()
                let y = vesselTop.y - s * 0.12 - CGFloat(i) * s * 0.1
                p.addRelativeArc(center: .zero, radius: s * (0.5 + 0.08 * CGFloat(i)), startAngle: .degrees(-160 + elapsed * 300), delta: .degrees(70),
                                 transform: CGAffineTransform(translationX: vesselTop.x, y: y).scaledBy(x: 1, y: IsoRenderer.k))
                gc.stroke(p, with: .color(IsoRenderer.ink.opacity(0.6)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }

        case .strain(let double):
            // Tin tilts over the glass and pours.
            let tilt = -20 - 95 * min(1, t * 1.6)
            var g = gc
            let hold = CGPoint(x: glassTop.x - s * 0.75, y: glassTop.y - s * 0.55)
            g.translateBy(x: hold.x, y: hold.y)
            g.rotate(by: .degrees(-tilt))
            IsoRenderer.drawVessel(g, vProf, base: CGPoint(x: 0, y: s * 0.5), s: s, material: vMaterial, fill: max(0, vesselFill), liquid: liquid)
            // Hawthorne strainer coil.
            var coil = Path()
            coil.addRelativeArc(center: .zero, radius: vProf.topRadius * s * 0.9, startAngle: .degrees(0), delta: .degrees(360),
                                transform: CGAffineTransform(translationX: 0, y: s * 0.5 - vProf.height * s).scaledBy(x: 1, y: IsoRenderer.k))
            g.stroke(coil, with: .color(IsoRenderer.ink), style: StrokeStyle(lineWidth: 2, dash: [2, 3]))
            if t > 0.35 && t < 0.98 {
                var stream = Path()
                stream.move(to: CGPoint(x: glassTop.x - s * 0.05, y: glassTop.y - s * 0.45))
                stream.addQuadCurve(to: CGPoint(x: glassTop.x, y: glassTop.y + gProf.height * gs * 0.2), control: CGPoint(x: glassTop.x + s * 0.03, y: glassTop.y - s * 0.2))
                gc.stroke(stream, with: .color(liquid), style: StrokeStyle(lineWidth: 5, lineCap: .round))
            }
            if double {
                let fine = Path(ellipseIn: CGRect(x: glassTop.x - s * 0.16, y: glassTop.y - s * 0.32, width: s * 0.32, height: s * 0.16))
                gc.fill(fine, with: .color(Color(white: 0.75).opacity(0.85)))
                gc.stroke(fine, with: .color(IsoRenderer.ink), style: StrokeStyle(lineWidth: 1.5, dash: [1.5, 2]))
            }

        case .garnish(let text):
            let rim = CGPoint(x: glassTop.x + gProf.topRadius * gs * 0.55, y: glassTop.y - 4)
            let drop = CGFloat(1 - t) * s * 0.9
            IsoRenderer.garnish(gc, text, at: CGPoint(x: rim.x, y: rim.y - drop), size: s * 0.42)
            if t > 0.9 {
                for i in 0..<5 {
                    let a = Double(i) * 1.25 + elapsed * 2
                    let p = CGPoint(x: glassTop.x + CGFloat(cos(a)) * s * 0.75, y: glassTop.y - s * 0.3 + CGFloat(sin(a)) * s * 0.35)
                    gc.draw(Text("✦").font(.system(size: 14, weight: .bold)).foregroundColor(Color(hex: "#D9468F")), at: p)
                }
            }
        }
    }

    private static func isIce(_ a: BuildAction) -> Bool { if case .addIce = a { return true } else { return false } }
    private static func isTop(_ a: BuildAction) -> Bool { if case .top = a { return true } else { return false } }

    private static func pour(_ gc: GraphicsContext, into top: CGPoint, ingredient: String, t: Double, s: CGFloat, liquid: Color) {
        let L = s * 1.05
        let d = CGPoint(x: -0.6, y: 0.8)       // mouth direction when pouring
        let mouthTarget = CGPoint(x: top.x + s * 0.1, y: top.y - s * 0.5)
        let base = CGPoint(x: mouthTarget.x - d.x * L, y: mouthTarget.y - d.y * L)
        let full = -143.0
        let angle = t < 0.3 ? -40 + (full + 40) * (t / 0.3) : full
        var g = gc
        g.translateBy(x: base.x, y: base.y)
        g.rotate(by: .degrees(angle))
        IsoRenderer.bottle(g, length: L, color: IsoRenderer.bottleColor(for: ingredient), label: ingredient.uppercased())
        if t > 0.3 && t < 0.95 {
            let rad = angle * .pi / 180
            let mouth = CGPoint(x: base.x + CGFloat(sin(rad)) * L, y: base.y - CGFloat(cos(rad)) * L)
            var stream = Path()
            stream.move(to: mouth)
            stream.addQuadCurve(to: CGPoint(x: top.x, y: top.y + s * 0.1), control: CGPoint(x: mouth.x - s * 0.02, y: (mouth.y + top.y) / 2))
            gc.stroke(stream, with: .color(liquid.opacity(0.9)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        }
        // Jigger beside the action.
        jigger(gc, at: CGPoint(x: top.x - s * 0.62, y: top.y + s * 0.15), s: s)
    }

    private static func jigger(_ gc: GraphicsContext, at c: CGPoint, s: CGFloat) {
        var p = Path()
        let w = s * 0.16, h = s * 0.2
        p.addLines([CGPoint(x: c.x - w, y: c.y - h), CGPoint(x: c.x + w, y: c.y - h), CGPoint(x: c.x + 3, y: c.y), CGPoint(x: c.x + w * 0.8, y: c.y + h * 0.8),
                    CGPoint(x: c.x - w * 0.8, y: c.y + h * 0.8), CGPoint(x: c.x - 3, y: c.y)])
        p.closeSubpath()
        gc.fill(p, with: .linearGradient(Gradient(colors: [Color(white: 0.65), Color(white: 0.95)]), startPoint: CGPoint(x: c.x - w, y: c.y), endPoint: CGPoint(x: c.x + w, y: c.y)))
        gc.stroke(p, with: .color(IsoRenderer.ink), lineWidth: 1.8)
    }

    private static func blenderBase(_ gc: GraphicsContext, base: CGPoint, s: CGFloat) {
        let r = CGRect(x: base.x - s * 0.36, y: base.y - s * 0.2, width: s * 0.72, height: s * 0.22)
        gc.fill(Path(roundedRect: r, cornerRadius: 6), with: .color(Color(white: 0.25)))
        gc.stroke(Path(roundedRect: r, cornerRadius: 6), with: .color(IsoRenderer.ink), lineWidth: 2)
        gc.fill(Path(ellipseIn: CGRect(x: r.midX - 5, y: r.midY - 5, width: 10, height: 10)), with: .color(Color(hex: "#D9468F")))
    }

    private static func muleHandle(_ gc: GraphicsContext, base: CGPoint, s: CGFloat) {
        var h = Path()
        h.move(to: CGPoint(x: base.x + s * 0.4, y: base.y - s * 0.6))
        h.addCurve(to: CGPoint(x: base.x + s * 0.39, y: base.y - s * 0.15), control1: CGPoint(x: base.x + s * 0.7, y: base.y - s * 0.62), control2: CGPoint(x: base.x + s * 0.7, y: base.y - s * 0.12))
        gc.stroke(h, with: .color(IsoRenderer.ink), style: StrokeStyle(lineWidth: 9, lineCap: .round))
        gc.stroke(h, with: .color(Color(red: 0.8, green: 0.45, blue: 0.25)), style: StrokeStyle(lineWidth: 6, lineCap: .round))
    }
}
