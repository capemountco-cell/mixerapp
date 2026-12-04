import Foundation
import CoreGraphics

/// One sampled video frame of body joints in Vision's normalized space (origin bottom-left, y up).
struct PoseFrame: Hashable {
    var time: Double
    var leftWrist: CGPoint?
    var rightWrist: CGPoint?
    var leftElbow: CGPoint?
    var rightElbow: CGPoint?
    var leftShoulder: CGPoint?
    var rightShoulder: CGPoint?
}

struct ShakeMetrics: Codable, Hashable {
    var source: String = "video"          // "video" or "motion"
    var poseCoverage: Double = 0          // share of frames with hands found
    var activeSeconds: Double = 0         // time spent actually shaking
    var strokesPerSecond: Double = 0
    var strokeCount: Int = 0
    var rangeOfMotion: Double = 0         // stroke length in shoulder widths
    var handHeight: Double = 0            // hand height vs shoulders, shoulder widths (+ above)
    var twoHandedShare: Double = 0
    var elbowDrive: Double = 0            // elbow travel / hand travel
    var rhythmVariation: Double = 0       // coefficient of variation of stroke length
    var peakG: Double = 0                 // motion mode only
}

struct ShakeIssue: Codable, Hashable, Identifiable {
    enum Severity: String, Codable { case high, medium, low }
    var id: String { title }
    var title: String
    var detail: String
    var fix: String
    var severity: Severity
}

struct ShakeReport: Codable, Hashable {
    var score: Int
    var headline: String
    var issues: [ShakeIssue]
    var strengths: [String]
    var metrics: ShakeMetrics
}

enum ShakeAnalyzer {
    // MARK: Video (pose) analysis

    static func analyze(frames: [PoseFrame]) -> ShakeMetrics {
        var m = ShakeMetrics()
        guard frames.count >= 4 else { return m }
        let dt = max(1.0 / 60, (frames.last!.time - frames.first!.time) / Double(frames.count - 1))

        let shoulderWidths = frames.compactMap { f -> Double? in
            guard let l = f.leftShoulder, let r = f.rightShoulder else { return nil }
            return Double(hypot(l.x - r.x, l.y - r.y))
        }.filter { $0 > 0.02 }
        let sw = median(shoulderWidths) ?? 0.25

        // Hand point per frame: average of the wrists that were found.
        var hands: [(t: Double, p: CGPoint, frame: PoseFrame)] = []
        var twoHanded = 0
        for f in frames {
            let ws = [f.leftWrist, f.rightWrist].compactMap { $0 }
            guard !ws.isEmpty else { continue }
            let p = CGPoint(x: ws.map(\.x).reduce(0, +) / CGFloat(ws.count), y: ws.map(\.y).reduce(0, +) / CGFloat(ws.count))
            hands.append((f.time, p, f))
            if let l = f.leftWrist, let r = f.rightWrist, Double(hypot(l.x - r.x, l.y - r.y)) < sw * 0.9 { twoHanded += 1 }
        }
        m.poseCoverage = Double(hands.count) / Double(frames.count)
        guard hands.count >= 4 else { return m }
        m.twoHandedShare = Double(twoHanded) / Double(hands.count)

        // Project onto the main axis of hand movement.
        let axis = principalAxis(hands.map(\.p))
        let raw = hands.map { Double($0.p.x) * axis.dx + Double($0.p.y) * axis.dy }
        let window = max(3, Int((1.0 / dt).rounded()))
        let signal = detrend(raw, window: window).map { $0 / sw }

        // Active = rolling std above threshold.
        let half = max(2, window / 4)
        var active = [Bool](repeating: false, count: signal.count)
        for i in signal.indices {
            let lo = max(0, i - half), hi = min(signal.count - 1, i + half)
            active[i] = std(Array(signal[lo...hi])) > 0.08
        }
        let activeCount = active.filter { $0 }.count
        m.activeSeconds = Double(activeCount) * dt

        // Strokes = full cycles from zero crossings with hysteresis.
        let activeSignal = zip(signal, active).filter { $0.1 }.map { $0.0 }
        let sd = std(activeSignal)
        let threshold = sd * 0.3
        var state = 0, crossings = 0
        var cycleAmps: [Double] = []
        var cycleMax = -Double.infinity, cycleMin = Double.infinity
        for v in activeSignal {
            cycleMax = max(cycleMax, v); cycleMin = min(cycleMin, v)
            if v > threshold, state <= 0 {
                if state == -1 { crossings += 1 }
                state = 1
            } else if v < -threshold, state >= 0 {
                if state == 1 {
                    crossings += 1
                    if cycleMax.isFinite, cycleMin.isFinite { cycleAmps.append(cycleMax - cycleMin) }
                    cycleMax = -Double.infinity; cycleMin = Double.infinity
                }
                state = -1
            }
        }
        m.strokeCount = crossings / 2
        m.strokesPerSecond = m.activeSeconds > 0 ? Double(m.strokeCount) / m.activeSeconds : 0
        m.rangeOfMotion = (median(cycleAmps) ?? (sd * 2 * 2.0.squareRoot()))
        if let mean = mean(cycleAmps), mean > 0, cycleAmps.count >= 3 { m.rhythmVariation = std(cycleAmps) / mean }

        // Hand height vs shoulder line (active frames only).
        var heights: [Double] = []
        var elbowRaw: [Double] = []
        var handRawForElbow: [Double] = []
        for (i, h) in hands.enumerated() where active[i] {
            let f = h.frame
            let shoulders = [f.leftShoulder, f.rightShoulder].compactMap { $0 }
            if !shoulders.isEmpty {
                let sy = shoulders.map(\.y).reduce(0, +) / CGFloat(shoulders.count)
                heights.append(Double(h.p.y - sy) / sw)
            }
            let elbows = [f.leftElbow, f.rightElbow].compactMap { $0 }
            if !elbows.isEmpty {
                let ex = elbows.map(\.x).reduce(0, +) / CGFloat(elbows.count)
                let ey = elbows.map(\.y).reduce(0, +) / CGFloat(elbows.count)
                elbowRaw.append(Double(ex) * axis.dx + Double(ey) * axis.dy)
                handRawForElbow.append(raw[i])
            }
        }
        m.handHeight = median(heights) ?? 0
        if elbowRaw.count >= 6 {
            let w = max(3, window)
            let e = std(detrend(elbowRaw, window: w)), hstd = std(detrend(handRawForElbow, window: w))
            m.elbowDrive = hstd > 0 ? e / hstd : 0
        }
        return m
    }

    // MARK: Phone-in-hand (accelerometer) analysis

    /// `samples` are user acceleration magnitudes in g, at a fixed `rate` (Hz).
    static func analyzeMotion(magnitudes samples: [Double], rate: Double) -> ShakeMetrics {
        var m = ShakeMetrics(source: "motion")
        guard samples.count > 4, rate > 0 else { return m }
        let threshold = 1.0
        let minGap = Int(0.1 * rate)
        var peaks: [(i: Int, g: Double)] = []
        var i = 1
        while i < samples.count - 1 {
            let v = samples[i]
            if v > threshold, v >= samples[i - 1], v >= samples[i + 1] {
                if let last = peaks.last, i - last.i < minGap {
                    if v > last.g { peaks[peaks.count - 1] = (i, v) }
                } else {
                    peaks.append((i, v))
                }
            }
            i += 1
        }
        m.poseCoverage = 1
        m.twoHandedShare = 1
        guard peaks.count >= 2 else { return m }
        m.activeSeconds = Double(peaks.last!.i - peaks.first!.i) / rate
        // Each back-and-forth stroke creates two acceleration peaks (one at each end).
        m.strokeCount = peaks.count / 2
        m.strokesPerSecond = m.activeSeconds > 0 ? Double(m.strokeCount) / m.activeSeconds : 0
        m.peakG = mean(peaks.map(\.g)) ?? 0
        if let avg = mean(peaks.map(\.g)), avg > 0 { m.rhythmVariation = std(peaks.map(\.g)) / avg }
        return m
    }

    // MARK: Feedback

    static func report(for m: ShakeMetrics) -> ShakeReport {
        var issues: [ShakeIssue] = []
        var strengths: [String] = []
        let video = m.source == "video"

        if video && m.poseCoverage < 0.4 {
            issues.append(.init(title: "I couldn't see you clearly",
                                detail: "Your hands were only visible in \(Int(m.poseCoverage * 100))% of the video.",
                                fix: "Prop the phone 2 to 3 metres away so your head, shoulders and both hands are in frame, with good light in front of you.",
                                severity: .high))
            return finish(issues, strengths, m)
        }

        if m.activeSeconds < 8 {
            issues.append(.init(title: "Shake was too short",
                                detail: String(format: "You shook for about %.0f seconds.", m.activeSeconds),
                                fix: "Shake hard for 10 to 15 seconds, until the tin frosts over. That's how you get proper chill, dilution and aeration.",
                                severity: m.activeSeconds < 5 ? .high : .medium))
        } else if m.activeSeconds > 20 {
            issues.append(.init(title: "Over-shaking",
                                detail: String(format: "About %.0f seconds of shaking.", m.activeSeconds),
                                fix: "Stop at 10 to 15 seconds. Going longer just waters the drink down.",
                                severity: .low))
        } else {
            strengths.append("Good shake time")
        }

        if m.strokesPerSecond > 0 {
            if m.strokesPerSecond < 2.0 {
                issues.append(.init(title: "Rhythm is too slow",
                                    detail: String(format: "%.1f strokes a second.", m.strokesPerSecond),
                                    fix: "Speed up to about 3 strokes a second and snap at each end so the ice hits the end of the tin hard.",
                                    severity: .medium))
            } else if m.strokesPerSecond > 5.0 {
                issues.append(.init(title: "Choppy, frantic shake",
                                    detail: String(format: "%.1f strokes a second.", m.strokesPerSecond),
                                    fix: "Slow down and lengthen the stroke. Make full trips end to end instead of rattling.",
                                    severity: .low))
            } else {
                strengths.append("Solid tempo")
            }
        }

        if video {
            if m.rangeOfMotion < 0.5 {
                issues.append(.init(title: "Stroke is too small",
                                    detail: "The tin travels less than half a shoulder width, which looks like a wrist flick.",
                                    fix: "Make a long diagonal stroke from just over your shoulder out in front of you so the ice travels the full length of the tin.",
                                    severity: .high))
            } else if m.rangeOfMotion > 2.4 {
                issues.append(.init(title: "Too wild",
                                    detail: "Your stroke is very long and loose.",
                                    fix: "Keep it controlled. Elbows stay near your body and the tin stays in a tight lane.",
                                    severity: .low))
            } else {
                strengths.append("Good range of motion")
            }

            if m.handHeight < -1.2 {
                issues.append(.init(title: "Tin is too low",
                                    detail: "You're shaking around chest or waist height.",
                                    fix: "Bring the tin up to shoulder height, angled over your shoulder and pointing away from guests.",
                                    severity: .medium))
            } else if m.handHeight > 1.5 {
                issues.append(.init(title: "Tin is above your head",
                                    detail: "Very high hands tire your shoulders fast.",
                                    fix: "Keep the tin around shoulder level.",
                                    severity: .low))
            } else {
                strengths.append("Good tin height")
            }

            if m.twoHandedShare < 0.5 {
                issues.append(.init(title: "Use both hands",
                                    detail: "Your hands were apart for most of the shake.",
                                    fix: "Put one hand on each end of the tins: the top hand on the small tin, the bottom hand on the big tin. That keeps the seal tight.",
                                    severity: .medium))
            }

            if m.elbowDrive > 0, m.elbowDrive < 0.25 {
                issues.append(.init(title: "It's all wrist",
                                    detail: "Your elbows barely move compared with your hands.",
                                    fix: "Drive the stroke from your elbows and shoulders. Your wrists only snap at the ends.",
                                    severity: .medium))
            }
        } else {
            if m.peakG > 0, m.peakG < 1.6 {
                issues.append(.init(title: "Shake harder",
                                    detail: String(format: "Average peak force was %.1f g.", m.peakG),
                                    fix: "Snap at both ends of the stroke. You want the ice to crack against the tin.",
                                    severity: .medium))
            } else if m.peakG >= 1.6 {
                strengths.append("Strong, snappy shake")
            }
        }

        if m.rhythmVariation > 0.45 {
            issues.append(.init(title: "Uneven rhythm",
                                detail: "Your strokes speed up and slow down.",
                                fix: "Lock into a steady beat. Try the metronome in the lesson at 3 strokes a second.",
                                severity: .low))
        } else if m.strokeCount >= 10 {
            strengths.append("Consistent rhythm")
        }
        return finish(issues, strengths, m)
    }

    private static func finish(_ issues: [ShakeIssue], _ strengths: [String], _ m: ShakeMetrics) -> ShakeReport {
        let penalty = issues.reduce(0) { total, i in
            total + (i.severity == .high ? 25 : i.severity == .medium ? 14 : 7)
        }
        let score = max(0, min(100, 100 - penalty))
        let sorted = issues.sorted { rank($0.severity) < rank($1.severity) }
        let headline: String
        switch score {
        case 90...: headline = "Bar-ready shake. Clean work."
        case 75..<90: headline = "Nice shake, with one or two things to tighten up."
        case 50..<75: headline = "Getting there. Fix the top issue first."
        default: headline = "Let's rebuild this shake from the basics."
        }
        return ShakeReport(score: score, headline: headline, issues: sorted, strengths: strengths, metrics: m)
    }

    private static func rank(_ s: ShakeIssue.Severity) -> Int { s == .high ? 0 : s == .medium ? 1 : 2 }

    // MARK: Math helpers

    static func median(_ xs: [Double]) -> Double? {
        guard !xs.isEmpty else { return nil }
        let s = xs.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }
    static func mean(_ xs: [Double]) -> Double? { xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count) }
    static func std(_ xs: [Double]) -> Double {
        guard xs.count > 1, let m = mean(xs) else { return 0 }
        return (xs.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(xs.count)).squareRoot()
    }
    static func detrend(_ xs: [Double], window: Int) -> [Double] {
        guard !xs.isEmpty else { return [] }
        let half = window / 2
        return xs.indices.map { i in
            let lo = max(0, i - half), hi = min(xs.count - 1, i + half)
            let avg = xs[lo...hi].reduce(0, +) / Double(hi - lo + 1)
            return xs[i] - avg
        }
    }
    static func principalAxis(_ pts: [CGPoint]) -> (dx: Double, dy: Double) {
        let n = Double(pts.count)
        let mx = pts.reduce(0) { $0 + Double($1.x) } / n
        let my = pts.reduce(0) { $0 + Double($1.y) } / n
        var sxx = 0.0, syy = 0.0, sxy = 0.0
        for p in pts {
            let dx = Double(p.x) - mx, dy = Double(p.y) - my
            sxx += dx * dx; syy += dy * dy; sxy += dx * dy
        }
        let angle = 0.5 * atan2(2 * sxy, sxx - syy)
        return (cos(angle), sin(angle))
    }
}
