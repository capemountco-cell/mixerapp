import Foundation

/// Turns two versions of a recipe into human-readable change lines,
/// e.g. "Simple Syrup: ¾ oz → ¼ oz (½ oz less)".
enum RecipeDiff {
    static func details(old: Recipe, new: Recipe) -> [ChangeDetail] {
        var out: [ChangeDetail] = []

        if old.name != new.name {
            out.append(.init(field: "name", from: old.name, to: new.name, text: "Renamed from \(old.name) to \(new.name)"))
        }

        // Ingredients matched by normalized name.
        let oldByName = Dictionary(old.ingredients.map { ($0.normalizedName, $0) }, uniquingKeysWith: { a, _ in a })
        let newByName = Dictionary(new.ingredients.map { ($0.normalizedName, $0) }, uniquingKeysWith: { a, _ in a })
        for ing in new.ingredients {
            if let before = oldByName[ing.normalizedName] {
                if before.amount != ing.amount || before.unit != ing.unit {
                    out.append(.init(field: ing.name, from: before.amountText, to: ing.amountText,
                                     text: amountChangeText(name: ing.name, before: before, after: ing)))
                }
            } else {
                out.append(.init(field: ing.name, from: "", to: ing.amountText, text: "Added \(ing.amountText) \(ing.name)"))
            }
        }
        for ing in old.ingredients where newByName[ing.normalizedName] == nil {
            out.append(.init(field: ing.name, from: ing.amountText, to: "", text: "Removed \(ing.name)"))
        }

        func field(_ key: String, _ label: String, _ a: String, _ b: String) {
            if a != b { out.append(.init(field: key, from: a, to: b, text: "\(label): \(a.isEmpty ? "none" : a) → \(b.isEmpty ? "none" : b)")) }
        }
        field("glass", "Glass", old.glass.title, new.glass.title)
        field("method", "Method", old.method.title, new.method.title)
        field("ice", "Ice", old.ice.title, new.ice.title)
        field("garnish", "Garnish", old.garnish, new.garnish)
        field("category", "Category", old.category.title, new.category.title)
        field("difficulty", "Difficulty", old.difficulty.title, new.difficulty.title)
        if old.steps != new.steps {
            out.append(.init(field: "steps", from: "\(old.steps.count) steps", to: "\(new.steps.count) steps", text: "Updated the method steps"))
        }
        if old.notes != new.notes {
            out.append(.init(field: "notes", from: "", to: new.notes, text: new.notes.isEmpty ? "Cleared the notes" : "Notes: \(new.notes)"))
        }
        if old.photoURL != new.photoURL, new.photoURL != nil {
            out.append(.init(field: "photo", from: "", to: new.photoURL ?? "", text: "New photo"))
        }
        if old.tagline != new.tagline {
            out.append(.init(field: "tagline", from: old.tagline, to: new.tagline, text: "Updated the description"))
        }
        return out
    }

    static func amountChangeText(name: String, before: Ingredient, after: Ingredient) -> String {
        var text = "\(name): \(before.amountText) → \(after.amountText)"
        if before.unit == after.unit, after.unit != .top {
            let delta = after.amount - before.amount
            if abs(delta) > 0.001 {
                let unit = after.unit == .oz || after.unit == .ml ? " \(after.unit.title)" : ""
                text += " (\(Fraction.format(abs(delta)))\(unit) \(delta < 0 ? "less" : "more"))"
            }
        }
        return text
    }

    /// One line for notifications and the team feed.
    static func summary(_ details: [ChangeDetail], maxItems: Int = 2) -> String {
        guard !details.isEmpty else { return "No changes" }
        let head = details.prefix(maxItems).map(\.text).joined(separator: "; ")
        let extra = details.count - maxItems
        return extra > 0 ? "\(head) +\(extra) more" : head
    }
}
