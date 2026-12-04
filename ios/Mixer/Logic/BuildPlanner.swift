import Foundation

/// Turns a recipe into manual-style assembly steps for the isometric Build Guide.
enum Vessel: String, Hashable { case glass, tin, mixingGlass, blender }

enum BuildAction: Hashable {
    case chillGlass
    case grabGlass
    case rim(String)
    case muddle(String)
    case pour(Ingredient)
    case addIce(IceType)
    case shake(seconds: Int)
    case stir(seconds: Int)
    case blend
    case strain(double: Bool)
    case top(Ingredient)
    case garnish(String)
}

struct BuildStep: Identifiable, Hashable {
    var id: Int { number }
    var number: Int
    var action: BuildAction
    var vessel: Vessel
    var title: String
    var detail: String
    var narration: String
    /// Liquid level of the working vessel and of the serving glass after this step (0...1).
    var vesselFill: Double
    var glassFill: Double
    var glassIce: Bool
    var vesselIce: Bool
}

enum BuildPlanner {
    static func steps(for r: Recipe) -> [BuildStep] {
        var out: [BuildStep] = []
        let mixVessel: Vessel = {
            switch r.method {
            case .shake: return .tin
            case .stir: return .mixingGlass
            case .blend: return .blender
            case .build, .muddle: return .glass
            }
        }()
        let total = max(r.totalOunces, 0.5)
        let toppers = r.ingredients.filter { $0.unit == .top }
        let pours = r.ingredients.filter { $0.unit.isLiquid && $0.unit != .top }
        let muddled = r.ingredients.filter { [.leaf, .wedge, .piece, .slice].contains($0.unit) }
        var vesselOz = 0.0
        var glassFill = 0.0
        var vesselIce = false
        var glassIce = false
        let rimText = rimFrom(garnish: r.garnish)

        func add(_ action: BuildAction, _ vessel: Vessel, _ title: String, _ detail: String, _ narration: String) {
            let vf = mixVessel == .glass ? 0 : min(1, vesselOz / total)
            out.append(BuildStep(number: out.count + 1, action: action, vessel: vessel, title: title, detail: detail,
                                 narration: narration, vesselFill: vf, glassFill: glassFill, glassIce: glassIce, vesselIce: vesselIce))
        }

        // 1. Glass.
        if r.glass.isServedUp {
            add(.chillGlass, .glass, "Chill the \(r.glass.title.lowercased())", "Fill it with ice and water, or pull one from the freezer.",
                "Start by chilling your \(r.glass.title.lowercased()) glass.")
        } else {
            add(.grabGlass, .glass, "Grab a \(r.glass.title.lowercased()) glass", "Check it's clean, dry and free of chips.",
                "Grab a clean \(r.glass.title.lowercased()) glass.")
        }
        if let rim = rimText {
            add(.rim(rim), .glass, "Rim with \(rim)", "Wipe a lime wedge around half the rim, then roll the outside edge in \(rim).",
                "Rim half the glass with \(rim). Keep it on the outside edge only.")
        }

        // 2. Muddle.
        for m in muddled {
            let where_ = mixVessel == .glass ? "the glass" : mixVessel == .tin ? "the small tin" : "the mixing glass"
            add(.muddle(m.name), mixVessel, "Muddle \(m.amountText) \(m.name.lowercased())",
                "Press gently in \(where_). Bruise it, don't shred it.", "Gently muddle \(m.name.lowercased()) in \(where_).")
        }

        // Built drinks get ice in the glass before pouring.
        if mixVessel == .glass && r.ice != .none {
            glassIce = true
            add(.addIce(r.ice), .glass, "Fill with \(r.ice.title.lowercased())", "Fill to the top. More ice means less dilution.",
                "Fill the glass with \(r.ice.title.lowercased()).")
        }

        // 3. Pours.
        for p in pours {
            if mixVessel == .glass { glassFill = min(1, glassFill + p.unit.ounces(p.amount) / total) } else { vesselOz += p.unit.ounces(p.amount) }
            let target = mixVessel == .glass ? "the glass" : mixVessel == .tin ? "the tin" : mixVessel == .blender ? "the blender" : "the mixing glass"
            let tool = [.dash, .drop].contains(p.unit) ? "Dash" : p.unit == .barspoon ? "Spoon" : "Measure"
            add(.pour(p), mixVessel, "\(tool) \(p.amountText) \(p.name)", "Pour into \(target). Use the jigger, filled right to the brim.",
                "Add \(p.amountText) of \(p.name).")
        }

        // 4. Ice + technique.
        switch r.method {
        case .shake:
            vesselIce = true
            add(.addIce(.cubes), .tin, "Fill the tin with ice", "Fill it about three-quarters with fresh, hard ice.", "Fill the tin with fresh ice.")
            add(.shake(seconds: 12), .tin, "Shake hard, 12 seconds", "Seal the tins, hold one hand on each end and shake over your shoulder until it frosts.",
                "Seal it up and shake hard for about twelve seconds, until the tin frosts.")
        case .stir:
            vesselIce = true
            add(.addIce(.cubes), .mixingGlass, "Fill the mixing glass with ice", "Fill it to the top with cold, dry ice.", "Fill the mixing glass with ice.")
            add(.stir(seconds: 25), .mixingGlass, "Stir 20 to 30 seconds", "Keep the back of the spoon against the glass and stir smoothly, without splashing.",
                "Stir smoothly for twenty to thirty seconds.")
        case .blend:
            vesselIce = true
            add(.addIce(.crushed), .blender, "Add a scoop of ice", "Use about one cup of ice per drink.", "Add a scoop of ice to the blender.")
            add(.blend, .blender, "Blend until smooth", "Pulse first, then run it for about 15 seconds.", "Blend until it's silky smooth.")
        case .build, .muddle:
            break
        }

        // 5. Into the glass.
        if mixVessel != .glass {
            if r.ice != .none {
                glassIce = true
                add(.addIce(r.ice), .glass, "Fresh \(r.ice.title.lowercased()) in the glass", "Never pour over the ice you shook with.",
                    "Put fresh \(r.ice.title.lowercased()) in your glass.")
            }
            glassFill = toppers.isEmpty ? 0.85 : 0.6
            vesselOz = 0
            let double = r.method == .shake && r.glass.isServedUp
            add(.strain(double: double), .glass, double ? "Double strain" : "Strain into the glass",
                double ? "Pour through the Hawthorne and a fine strainer to catch ice chips." : "Pour through the strainer and hold back the ice.",
                double ? "Double strain into the chilled glass." : "Strain it into the glass.")
        }

        // 6. Toppers.
        for t in toppers {
            glassFill = 0.9
            add(.top(t), .glass, "Top with \(t.name)", "Pour gently down the side or along a bar spoon to keep the bubbles.",
                "Top it off with \(t.name.lowercased()).")
        }
        if mixVessel == .glass, toppers.isEmpty, glassFill < 0.8 { glassFill = 0.85 }

        // 7. Garnish.
        let g = garnishOnly(r.garnish, removingRim: rimText)
        if !g.isEmpty {
            add(.garnish(g), .glass, "Garnish: \(g)", "Place it neatly on the rim or float it on top. It's the first thing the guest sees.",
                "Finish with the garnish: \(g.lowercased()). Your \(r.name) is ready to serve.")
        } else if let last = out.indices.last {
            out[last].narration += " Your \(r.name) is ready to serve."
        }
        // Final glass level reflects completion.
        if let last = out.indices.last { out[last].glassFill = max(out[last].glassFill, 0.85) }
        return out
    }

    static func rimFrom(garnish: String) -> String? {
        let g = garnish.normalizedKey
        if g.contains("salt rim") || g.contains("salted rim") || g.hasPrefix("salt") { return "salt" }
        if g.contains("sugar rim") || g.contains("sugared rim") { return "sugar" }
        if g.contains("tajin") { return "Tajín" }
        return nil
    }

    static func garnishOnly(_ garnish: String, removingRim rim: String?) -> String {
        guard rim != nil else { return garnish }
        let parts = garnish.components(separatedBy: CharacterSet(charactersIn: ",&+")).map { $0.trimmingCharacters(in: .whitespaces) }
        let rest = parts.filter { p in
            let k = p.normalizedKey
            return !(k.contains("rim") || k == "salt" || k == "sugar" || k.contains("tajin"))
        }
        return rest.joined(separator: ", ").replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,").union(.whitespaces))
            .capitalizedFirst
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
