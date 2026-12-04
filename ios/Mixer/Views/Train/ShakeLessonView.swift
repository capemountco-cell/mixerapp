import SwiftUI

/// Animated demonstration of a proper hard shake, plus a shake-along metronome.
struct ShakeLessonView: View {
    @EnvironmentObject private var store: AppStore
    @State private var phase = 0
    @State private var shakeAlong = false
    @State private var shakeStart = Date()
    @State private var beats = 3.0

    private let phases: [(title: String, detail: String, symbol: String)] = [
        ("Build in the small tin", "Add the cheapest ingredients first: citrus, syrup, then spirit. If you make a mistake, you've wasted less.", "1.circle.fill"),
        ("Fill the big tin with ice", "Fill it about three-quarters with fresh, hard, dry ice. Wet or tiny ice over-dilutes.", "2.circle.fill"),
        ("Seal at an angle", "Set the small tin in at a slight angle and give it one firm tap. One side of the tins should line up straight.", "3.circle.fill"),
        ("Grip both ends", "Top hand on the small tin, bottom hand cradles the big tin. Fingers stay off the middle so the seal holds.", "4.circle.fill"),
        ("Over the shoulder", "Lift the tins to shoulder height with the small tin toward you and the big tin pointing away from guests.", "5.circle.fill"),
        ("Shake hard, 10–15 s", "Drive a long diagonal stroke from your elbows and snap at each end. Keep a steady rhythm of about 3 strokes a second, until the tin frosts.", "6.circle.fill"),
        ("Break the seal", "Hold the big tin and strike its rim with the heel of your hand where the tins meet. Then strain right away.", "7.circle.fill"),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ShakerFigure(strokesPerSecond: beats, active: true)
                    .frame(height: 300)
                    .background(RoundedRectangle(cornerRadius: Theme.cardRadius).fill(IsoRenderer.paper))
                    .overlay(alignment: .topLeading) {
                        Text("\(String(format: "%.1f", beats)) strokes/s")
                            .font(.caption.weight(.semibold)).padding(8)
                            .background(Capsule().fill(.white.opacity(0.9))).padding(12)
                    }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Tempo").font(.headline)
                    Slider(value: $beats, in: 1.5...5, step: 0.5) { Text("Tempo") }
                    Text("Watch the motion: a long diagonal stroke over the shoulder, with arms (not wrists) doing the work.")
                        .font(.footnote).foregroundStyle(.secondary)
                }

                Text("The steps").font(.title3.bold())
                ForEach(Array(phases.enumerated()), id: \.offset) { i, p in
                    Button { phase = i } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: p.symbol).font(.title2).foregroundStyle(phase == i ? Theme.accent : .secondary)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(p.title).font(.headline)
                                if phase == i { Text(p.detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                            }
                            Spacer()
                        }
                        .padding(14)
                        .frame(minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 16).fill(phase == i ? Theme.accent.opacity(0.08) : Color(.secondarySystemBackground)))
                    }
                    .buttonStyle(.plain)
                    .animation(.easeInOut, value: phase)
                }

                shakeAlongCard
                NavigationLink { ShakeRecordView() } label: { Label("Record my shake for feedback", systemImage: "video.fill") }
                    .buttonStyle(PrimaryButtonStyle())
            }
            .padding(20)
        }
        .navigationTitle("The Hard Shake")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var shakeAlongCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Shake along").font(.title3.bold())
            Text("Grab a tin. Mixer taps out the beat with haptics and counts down 12 seconds.").font(.subheadline).foregroundStyle(.secondary)
            if shakeAlong {
                TimelineView(.periodic(from: shakeStart, by: 1.0 / beats)) { ctx in
                    let left = max(0, 12 - ctx.date.timeIntervalSince(shakeStart))
                    HStack {
                        Text(left > 0 ? "\(Int(left.rounded(.up)))" : "Strain!")
                            .font(.system(size: 54, weight: .heavy, design: .rounded)).monospacedDigit()
                            .foregroundStyle(Theme.gradient)
                        Spacer()
                        Button("Stop") { shakeAlong = false }.buttonStyle(SecondaryButtonStyle()).frame(width: 110)
                    }
                    .onChange(of: ctx.date) { _, _ in
                        if left > 0 {
                            UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.8)
                        } else {
                            shakeAlong = false
                            store.recordShakeAlong()
                        }
                    }
                }
            } else {
                Button { shakeStart = Date(); shakeAlong = true } label: { Label("Start 12-second shake", systemImage: "metronome.fill") }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(16)
        .card()
    }
}

/// Stick-figure bartender shaking a tin over the shoulder.
struct ShakerFigure: View {
    var strokesPerSecond: Double = 3
    var active = true

    var body: some View {
        TimelineView(.animation(paused: !active)) { ctx in
            Canvas { gc, size in
                let t = ctx.date.timeIntervalSinceReferenceDate
                let s = min(size.width, size.height)
                let cx = size.width / 2, top = size.height * 0.12
                let ink = IsoRenderer.ink
                let phase = sin(t * 2 * .pi * strokesPerSecond)
                let head = CGPoint(x: cx, y: top + s * 0.1)
                let neck = CGPoint(x: cx, y: top + s * 0.2)
                let lS = CGPoint(x: cx - s * 0.16, y: top + s * 0.26), rS = CGPoint(x: cx + s * 0.16, y: top + s * 0.26)
                let hip = CGPoint(x: cx, y: top + s * 0.62)
                // Tin path: diagonal over right shoulder.
                let center = CGPoint(x: cx + s * 0.2, y: top + s * 0.2)
                let dir = CGVector(dx: 0.8, dy: -0.6)
                let amp = s * 0.11
                let tinC = CGPoint(x: center.x + dir.dx * amp * phase, y: center.y + dir.dy * amp * phase)
                let lH = CGPoint(x: tinC.x - s * 0.04, y: tinC.y + s * 0.06), rH = CGPoint(x: tinC.x + s * 0.05, y: tinC.y - s * 0.05)
                func elbow(_ sh: CGPoint, _ hand: CGPoint, out: CGFloat) -> CGPoint {
                    CGPoint(x: (sh.x + hand.x) / 2 + out, y: (sh.y + hand.y) / 2 + s * 0.09)
                }
                var body = Path()
                body.move(to: neck); body.addLine(to: hip)
                body.move(to: lS); body.addLine(to: rS)
                body.move(to: hip); body.addLine(to: CGPoint(x: cx - s * 0.1, y: top + s * 0.9))
                body.move(to: hip); body.addLine(to: CGPoint(x: cx + s * 0.1, y: top + s * 0.9))
                let lE = elbow(lS, lH, out: -s * 0.06), rE = elbow(rS, rH, out: s * 0.07)
                body.move(to: lS); body.addLine(to: lE); body.addLine(to: lH)
                body.move(to: rS); body.addLine(to: rE); body.addLine(to: rH)
                gc.stroke(body, with: .color(ink), style: StrokeStyle(lineWidth: s * 0.025, lineCap: .round, lineJoin: .round))
                gc.fill(Path(ellipseIn: CGRect(x: head.x - s * 0.07, y: head.y - s * 0.08, width: s * 0.14, height: s * 0.16)), with: .color(ink))
                // Tin.
                var g = gc
                g.translateBy(x: tinC.x, y: tinC.y)
                g.rotate(by: .degrees(-37 + 90))
                IsoRenderer.drawVessel(g, IsoRenderer.tin, base: CGPoint(x: 0, y: s * 0.13), s: s * 0.16, material: .metal, lineWidth: 1.5)
                IsoRenderer.drawVessel(g, IsoRenderer.smallTin, base: CGPoint(x: 0, y: s * 0.13 - s * 0.16 * 0.85), s: s * 0.16, material: .metal, lineWidth: 1.5)
                // Motion trail.
                var trail = Path()
                trail.move(to: CGPoint(x: center.x - dir.dx * amp * 1.4, y: center.y - dir.dy * amp * 1.4))
                trail.addLine(to: CGPoint(x: center.x + dir.dx * amp * 1.4, y: center.y + dir.dy * amp * 1.4))
                gc.stroke(trail, with: .color(Theme.accent.opacity(0.5)), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [5, 6]))
            }
        }
        .accessibilityLabel("Animation of a bartender shaking a tin over the shoulder")
    }
}
