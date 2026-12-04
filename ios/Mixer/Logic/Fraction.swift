import Foundation

/// Bar-friendly amount formatting: 0.75 -> "¾", 1.5 -> "1½", 0.33 -> "⅓".
enum Fraction {
    private static let glyphs: [(Double, String)] = [
        (0.125, "⅛"), (0.25, "¼"), (1.0 / 3.0, "⅓"), (0.375, "⅜"), (0.5, "½"),
        (0.625, "⅝"), (2.0 / 3.0, "⅔"), (0.75, "¾"), (0.875, "⅞"),
    ]

    static func format(_ value: Double) -> String {
        guard value.isFinite, value > 0 else { return "0" }
        let whole = Int(value.rounded(.down))
        let frac = value - Double(whole)
        if frac < 0.04 { return "\(whole)" }
        if frac > 0.96 { return "\(whole + 1)" }
        if let match = glyphs.first(where: { abs($0.0 - frac) < 0.04 }) {
            return whole == 0 ? match.1 : "\(whole)\(match.1)"
        }
        let s = String(format: "%.2f", value)
        return s.replacingOccurrences(of: #"0+$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\.$"#, with: "", options: .regularExpression)
    }

    /// Parses "1 1/2", "1½", "¾", ".5", "0.75".
    static func parse(_ text: String) -> Double? {
        let t = text.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return nil }
        if let d = Double(t) { return d }
        var total = 0.0
        var rest = t
        // Trailing unicode glyph.
        if let last = rest.last, let g = glyphs.first(where: { $0.1 == String(last) }) {
            total += g.0
            rest.removeLast()
            rest = rest.trimmingCharacters(in: .whitespaces)
            if rest.isEmpty { return total }
            guard let w = Double(rest) else { return nil }
            return total + w
        }
        let parts = rest.split(separator: " ")
        for p in parts {
            if p.contains("/") {
                let nd = p.split(separator: "/")
                guard nd.count == 2, let n = Double(nd[0]), let d = Double(nd[1]), d != 0 else { return nil }
                total += n / d
            } else if let w = Double(p) {
                total += w
            } else {
                return nil
            }
        }
        return total
    }
}
