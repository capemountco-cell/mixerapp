import Foundation

/// Leitner-box spaced repetition for drink specs.
struct StudyCardState: Codable, Hashable {
    var box: Int = 1
    var due: Date = .distantPast
    var correct: Int = 0
    var wrong: Int = 0
}

struct StudyProgress: Codable, Hashable {
    var cards: [UUID: StudyCardState] = [:]
    var xp: Int = 0
    var streakDays: Int = 0
    var lastStudyDay: Date?
    var bestRushScore: Int = 0
    var bestShakeScore: Int = 0
    var questionsAnswered: Int = 0
    var questionsCorrect: Int = 0

    var level: Int { XP.level(for: xp) }
    var levelTitle: String { XP.title(forLevel: level) }
    var accuracy: Double { questionsAnswered == 0 ? 0 : Double(questionsCorrect) / Double(questionsAnswered) }
    func mastered(in recipes: [Recipe]) -> Int { recipes.filter { (cards[$0.id]?.box ?? 0) >= 4 }.count }
}

enum Leitner {
    static let maxBox = 5
    static func interval(forBox box: Int) -> TimeInterval {
        let day: TimeInterval = 86_400
        switch box {
        case ...1: return 0
        case 2: return day
        case 3: return 3 * day
        case 4: return 7 * day
        default: return 14 * day
        }
    }

    static func review(_ state: StudyCardState?, correct: Bool, now: Date) -> StudyCardState {
        var s = state ?? StudyCardState()
        if correct {
            s.box = min(maxBox, s.box + 1)
            s.correct += 1
        } else {
            s.box = 1
            s.wrong += 1
        }
        s.due = now.addingTimeInterval(interval(forBox: s.box))
        return s
    }

    /// Due cards first (lowest box, oldest due), then unseen cards, up to `limit`.
    static func queue(_ recipes: [Recipe], progress: StudyProgress, now: Date, limit: Int) -> [Recipe] {
        let due = recipes.compactMap { r -> (Recipe, StudyCardState)? in
            guard let s = progress.cards[r.id], s.due <= now else { return nil }
            return (r, s)
        }
        .sorted { ($0.1.box, $0.1.due) < ($1.1.box, $1.1.due) }
        .map(\.0)
        let unseen = recipes.filter { progress.cards[$0.id] == nil }
        return Array((due + unseen).prefix(limit))
    }
}

enum XP {
    static let perLevel = 250
    static let titles = ["Barback", "Bar Apprentice", "Bartender", "Lead Bartender", "Head Bartender", "Bar Manager", "Mixologist", "Legend"]

    static func level(for xp: Int) -> Int { max(1, xp / perLevel + 1) }
    static func title(forLevel level: Int) -> String { titles[min(titles.count - 1, max(0, level - 1))] }
    static func progressInLevel(_ xp: Int) -> Double { Double(xp % perLevel) / Double(perLevel) }

    /// Updates the daily streak for a study session on `now`.
    static func registerStudy(_ p: inout StudyProgress, now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        if let last = p.lastStudyDay.map({ calendar.startOfDay(for: $0) }) {
            let days = calendar.dateComponents([.day], from: last, to: today).day ?? 0
            if days == 1 { p.streakDays += 1 } else if days > 1 { p.streakDays = 1 } else if p.streakDays == 0 { p.streakDays = 1 }
        } else {
            p.streakDays = 1
        }
        p.lastStudyDay = now
    }

    /// Points for a correct answer, with a streak bonus capped at +10.
    static func points(correct: Bool, combo: Int) -> Int { correct ? 10 + min(10, combo * 2) : 0 }
}

// MARK: - Quiz

struct QuizQuestion: Identifiable, Hashable {
    enum Kind: String { case ingredient, amount, glass, method, garnish }
    var id = UUID()
    var recipeID: UUID
    var kind: Kind
    var prompt: String
    var options: [String]
    var answer: String
    var explanation: String
}

/// Deterministic RNG so quizzes and games are testable.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

enum QuizBuilder {
    static func questions<G: RandomNumberGenerator>(for recipe: Recipe, pool: [Recipe], using rng: inout G) -> [QuizQuestion] {
        var out: [QuizQuestion] = []
        let others = pool.filter { $0.id != recipe.id }

        // Ingredient: which is in it?
        let own = Set(recipe.ingredients.map(\.normalizedName))
        if let correct = recipe.ingredients.filter({ $0.unit.isLiquid }).randomElement(using: &rng) {
            var seen = Set<String>()
            let distractors = others.flatMap(\.ingredients)
                .filter { !own.contains($0.normalizedName) && seen.insert($0.normalizedName).inserted }
                .map(\.name)
                .shuffled(using: &rng)
                .prefix(3)
            if distractors.count >= 2 {
                out.append(make(recipe, .ingredient, "Which of these goes in a \(recipe.name)?",
                                correct.name, Array(distractors), "\(recipe.name): \(recipe.ingredients.map { "\($0.amountText) \($0.name)" }.joined(separator: ", "))", &rng))
            }
        }

        // Amount: how much X?
        if let ing = recipe.ingredients.filter({ $0.unit == .oz && $0.amount > 0 }).randomElement(using: &rng) {
            let candidates = [ing.amount + 0.25, ing.amount - 0.25, ing.amount + 0.5, ing.amount - 0.5, ing.amount * 2, ing.amount / 2]
                .filter { $0 > 0.1 && abs($0 - ing.amount) > 0.01 }
            var texts: [String] = []
            for c in candidates.shuffled(using: &rng) {
                let t = "\(Fraction.format(c)) oz"
                if t != ing.amountText && !texts.contains(t) { texts.append(t) }
                if texts.count == 3 { break }
            }
            out.append(make(recipe, .amount, "How much \(ing.name) goes in the house \(recipe.name)?",
                            ing.amountText, texts, "House spec: \(ing.amountText) \(ing.name).", &rng))
        }

        // Glass.
        let glassOptions = Array(Glass.allCases.filter { $0 != recipe.glass }.shuffled(using: &rng).prefix(3)).map(\.title)
        out.append(make(recipe, .glass, "What glass is a \(recipe.name) served in?", recipe.glass.title, glassOptions,
                        "\(recipe.name) goes in a \(recipe.glass.title.lowercased()) glass.", &rng))

        // Method.
        let methodOptions = Array(MixMethod.allCases.filter { $0 != recipe.method }.shuffled(using: &rng).prefix(3)).map(\.title)
        out.append(make(recipe, .method, "How is a \(recipe.name) made?", recipe.method.title, methodOptions,
                        "\(recipe.name) is \(recipe.method.pastTense).", &rng))

        // Garnish.
        if !recipe.garnish.isEmpty {
            var seen = Set([recipe.garnish.normalizedKey])
            let g = others.map(\.garnish).filter { !$0.isEmpty && seen.insert($0.normalizedKey).inserted }.shuffled(using: &rng).prefix(3)
            if g.count >= 2 {
                out.append(make(recipe, .garnish, "What's the garnish on a \(recipe.name)?", recipe.garnish, Array(g),
                                "Garnish: \(recipe.garnish).", &rng))
            }
        }
        return out
    }

    private static func make<G: RandomNumberGenerator>(_ r: Recipe, _ kind: QuizQuestion.Kind, _ prompt: String, _ answer: String,
                                                       _ distractors: [String], _ explanation: String, _ rng: inout G) -> QuizQuestion {
        let options = ([answer] + distractors.filter { $0 != answer }).shuffled(using: &rng)
        return QuizQuestion(recipeID: r.id, kind: kind, prompt: prompt, options: options, answer: answer, explanation: explanation)
    }
}
