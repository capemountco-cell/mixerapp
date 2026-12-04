import Foundation

// MARK: - Days and weeks

enum DayKey {
    static func key(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Monday that starts the week containing `date`.
    static func weekStart(_ date: Date, calendar: Calendar = .current) -> Date {
        var cal = calendar
        cal.firstWeekday = 2
        cal.minimumDaysInFirstWeek = 4
        return cal.dateInterval(of: .weekOfYear, for: date)?.start ?? cal.startOfDay(for: date)
    }

    static func weekKey(_ date: Date, calendar: Calendar = .current) -> String { key(weekStart(date, calendar: calendar), calendar: calendar) }

    static func addDays(_ n: Int, to date: Date, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: n, to: date) ?? date.addingTimeInterval(Double(n) * 86_400)
    }
}

// MARK: - Persistent game state

/// Counters for today's quests. Reset when the day changes.
struct DayStats: Codable, Hashable {
    var day = ""
    var lessons = 0
    var perfects = 0
    var bestCombo = 0
    var rushPlayed = 0
    var bestShake = 0
    var drills = 0
    var builds = 0
    var claimed: Set<String> = []
}

struct LeagueSnapshot: Codable, Hashable {
    var week: String
    var rank: Int
    var entrants: Int
    var xp: Int
}

struct GameState: Codable, Hashable {
    var hearts = Hearts.capacity
    var heartsUpdatedAt: Date?
    var tips = 30
    var dailyGoal = 20
    var goalChosen = false
    var xpByDay: [String: Int] = [:]
    var frozenDays: Set<String> = []
    var streakFreezes = 0
    var nodeStars: [String: Int] = [:]
    var chestsOpened: Set<String> = []
    var lessonsCompleted = 0
    var perfectLessons = 0
    var specEdits = 0
    var leagueTier = 0
    var leaguePodiums = 0
    var league: LeagueSnapshot?
    var achievements: [String: Date] = [:]
    var goalRewardDay: String?
    var lastLevelSeen = 1
    var buildsToday: [String] = []
    var day = DayStats()

    func xp(on date: Date, calendar: Calendar = .current) -> Int { xpByDay[DayKey.key(date, calendar: calendar)] ?? 0 }

    func weeklyXP(now: Date, calendar: Calendar = .current) -> Int {
        let start = DayKey.weekStart(now, calendar: calendar)
        return (0..<7).reduce(0) { sum, i in sum + xp(on: DayKey.addDays(i, to: start, calendar: calendar), calendar: calendar) }
    }

    /// XP for each of the last `days` days, oldest first.
    func history(days: Int, now: Date, calendar: Calendar = .current) -> [(date: Date, xp: Int)] {
        let today = calendar.startOfDay(for: now)
        return (0..<days).reversed().map { i in
            let d = DayKey.addDays(-i, to: today, calendar: calendar)
            return (d, xp(on: d, calendar: calendar))
        }
    }

    mutating func rollDay(_ now: Date, calendar: Calendar = .current) {
        let k = DayKey.key(now, calendar: calendar)
        if day.day != k {
            day = DayStats(day: k)
            buildsToday = []
        }
    }

    func stars(_ nodeID: String) -> Int { nodeStars[nodeID] ?? 0 }
}

/// Tolerant decoding so new fields never reset a learner's progress.
extension GameState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        if let v = try? c.decodeIfPresent(Int.self, forKey: .hearts) { hearts = v }
        if let v = try? c.decodeIfPresent(Date.self, forKey: .heartsUpdatedAt) { heartsUpdatedAt = v }
        if let v = try? c.decodeIfPresent(Int.self, forKey: .tips) { tips = v }
        if let v = try? c.decodeIfPresent(Int.self, forKey: .dailyGoal) { dailyGoal = v }
        if let v = try? c.decodeIfPresent(Bool.self, forKey: .goalChosen) { goalChosen = v }
        if let v = try? c.decodeIfPresent([String: Int].self, forKey: .xpByDay) { xpByDay = v }
        if let v = try? c.decodeIfPresent(Set<String>.self, forKey: .frozenDays) { frozenDays = v }
        if let v = try? c.decodeIfPresent(Int.self, forKey: .streakFreezes) { streakFreezes = v }
        if let v = try? c.decodeIfPresent([String: Int].self, forKey: .nodeStars) { nodeStars = v }
        if let v = try? c.decodeIfPresent(Set<String>.self, forKey: .chestsOpened) { chestsOpened = v }
        if let v = try? c.decodeIfPresent(Int.self, forKey: .lessonsCompleted) { lessonsCompleted = v }
        if let v = try? c.decodeIfPresent(Int.self, forKey: .perfectLessons) { perfectLessons = v }
        if let v = try? c.decodeIfPresent(Int.self, forKey: .specEdits) { specEdits = v }
        if let v = try? c.decodeIfPresent(Int.self, forKey: .leagueTier) { leagueTier = v }
        if let v = try? c.decodeIfPresent(Int.self, forKey: .leaguePodiums) { leaguePodiums = v }
        if let v = try? c.decodeIfPresent(LeagueSnapshot.self, forKey: .league) { league = v }
        if let v = try? c.decodeIfPresent([String: Date].self, forKey: .achievements) { achievements = v }
        if let v = try? c.decodeIfPresent(String.self, forKey: .goalRewardDay) { goalRewardDay = v }
        if let v = try? c.decodeIfPresent(Int.self, forKey: .lastLevelSeen) { lastLevelSeen = v }
        if let v = try? c.decodeIfPresent([String].self, forKey: .buildsToday) { buildsToday = v }
        if let v = try? c.decodeIfPresent(DayStats.self, forKey: .day) { day = v }
    }
}

// MARK: - Hearts

enum Hearts {
    static let capacity = 5
    static let refill: TimeInterval = 30 * 60
    static let refillCost = 50

    /// Adds hearts earned back over time.
    static func regen(_ g: inout GameState, now: Date) {
        guard g.hearts < capacity else { g.heartsUpdatedAt = nil; return }
        guard let since = g.heartsUpdatedAt else { g.heartsUpdatedAt = now; return }
        let gained = Int(max(0, now.timeIntervalSince(since)) / refill)
        guard gained > 0 else { return }
        g.hearts = min(capacity, g.hearts + gained)
        g.heartsUpdatedAt = g.hearts >= capacity ? nil : since.addingTimeInterval(Double(gained) * refill)
    }

    static func current(_ g: GameState, now: Date) -> Int {
        var copy = g
        regen(&copy, now: now)
        return copy.hearts
    }

    /// Seconds until the next heart comes back, or nil when full.
    static func nextHeartIn(_ g: GameState, now: Date) -> TimeInterval? {
        var copy = g
        regen(&copy, now: now)
        guard copy.hearts < capacity, let since = copy.heartsUpdatedAt else { return nil }
        return max(0, refill - now.timeIntervalSince(since))
    }

    static func lose(_ g: inout GameState, now: Date) {
        regen(&g, now: now)
        if g.hearts >= capacity { g.heartsUpdatedAt = now }
        g.hearts = max(0, g.hearts - 1)
    }

    static func gain(_ g: inout GameState, _ n: Int, now: Date) {
        regen(&g, now: now)
        g.hearts = min(capacity, g.hearts + n)
        if g.hearts >= capacity { g.heartsUpdatedAt = nil }
    }
}

// MARK: - Streak

enum Streak {
    static let freezeCost = 100
    static let maxFreezes = 2

    static func isActive(_ g: GameState, _ date: Date, calendar: Calendar = .current) -> Bool {
        let k = DayKey.key(date, calendar: calendar)
        return (g.xpByDay[k] ?? 0) > 0 || g.frozenDays.contains(k)
    }

    static func doneToday(_ g: GameState, now: Date, calendar: Calendar = .current) -> Bool {
        (g.xpByDay[DayKey.key(now, calendar: calendar)] ?? 0) > 0
    }

    /// Consecutive active days ending today, or ending yesterday if today isn't done yet.
    static func current(_ g: GameState, now: Date, calendar: Calendar = .current) -> Int {
        var day = calendar.startOfDay(for: now)
        if !isActive(g, day, calendar: calendar) { day = DayKey.addDays(-1, to: day, calendar: calendar) }
        var n = 0
        while isActive(g, day, calendar: calendar) && n < 10_000 {
            n += 1
            day = DayKey.addDays(-1, to: day, calendar: calendar)
        }
        return n
    }

    /// Spends freezes to cover days missed since the last active day, if there are enough freezes.
    /// Returns the number of freezes used.
    @discardableResult
    static func applyFreezes(_ g: inout GameState, now: Date, calendar: Calendar = .current) -> Int {
        guard g.streakFreezes > 0 else { return 0 }
        var d = DayKey.addDays(-1, to: calendar.startOfDay(for: now), calendar: calendar)
        var missed: [Date] = []
        var foundActive = false
        while missed.count <= g.streakFreezes {
            if isActive(g, d, calendar: calendar) { foundActive = true; break }
            missed.append(d)
            d = DayKey.addDays(-1, to: d, calendar: calendar)
        }
        guard foundActive, !missed.isEmpty, missed.count <= g.streakFreezes else { return 0 }
        for m in missed { g.frozenDays.insert(DayKey.key(m, calendar: calendar)) }
        g.streakFreezes -= missed.count
        return missed.count
    }
}

// MARK: - Daily goal

enum DailyGoal {
    static let options: [(xp: Int, name: String, detail: String)] = [
        (10, "Casual", "One quick lesson"),
        (20, "Regular", "A lesson or two on your break"),
        (30, "Serious", "Pre-shift training"),
        (50, "Intense", "Going for head bartender"),
    ]
    static let reward = 10
}

// MARK: - The path

enum Skill: String, Codable, CaseIterable {
    case shakeLesson, shakeRecord, buildGuide

    var title: String {
        switch self {
        case .shakeLesson: return "The hard shake"
        case .shakeRecord: return "Film your shake"
        case .buildGuide: return "Watch it built"
        }
    }
}

enum NodeKind: Hashable {
    case lesson(UUID)
    case review([UUID])
    case glassware([UUID])
    case garnishQuiz
    case skill(Skill, UUID?)
    case boss(level: Int, recipes: [UUID])
    case chest
}

struct PathNode: Identifiable, Hashable {
    var id: String
    var kind: NodeKind
    var title: String
    var subtitle: String
    var symbol: String
    /// Optional nodes (filming your shake) don't hold back the rest of the path.
    var blocking = true

    var isLessonLike: Bool {
        switch kind {
        case .lesson, .review, .glassware, .garnishQuiz: return true
        default: return false
        }
    }

    var xpReward: Int {
        switch kind {
        case .lesson, .review, .glassware, .garnishQuiz: return 15
        case .skill(.shakeRecord, _): return 20
        case .skill: return 10
        case .boss: return 40
        case .chest: return 0
        }
    }
}

struct PathUnit: Identifiable, Hashable {
    var id: String
    var number: Int
    var title: String
    var subtitle: String
    var colorHex: String
    var symbol: String
    var nodes: [PathNode]
}

enum NodeStatus: Hashable { case locked, open, done }

enum Curriculum {
    enum Family: Int, CaseIterable {
        case builds, sours, stirred, blended

        var title: String {
            switch self {
            case .builds: return "Highballs & Builds"
            case .sours: return "Shaken Sours"
            case .stirred: return "Stirred & Spirit-Forward"
            case .blended: return "Blended & Tropical"
            }
        }
        var subtitle: String {
            switch self {
            case .builds: return "Built right in the glass"
            case .sours: return "Spirit, citrus, sugar, a hard shake"
            case .stirred: return "Silky, cold, and strong"
            case .blended: return "The blender station"
            }
        }
        var colorHex: String {
            switch self {
            case .builds: return "#1E9E8A"
            case .sours: return "#E8A317"
            case .stirred: return "#B5532E"
            case .blended: return "#3A7BD5"
            }
        }
        var symbol: String {
            switch self {
            case .builds: return "square.stack.3d.up.fill"
            case .sours: return "drop.fill"
            case .stirred: return "arrow.triangle.2.circlepath"
            case .blended: return "tornado"
            }
        }
    }

    static func family(_ r: Recipe) -> Family {
        switch r.method {
        case .build, .muddle: return .builds
        case .shake: return .sours
        case .stir: return .stirred
        case .blend: return .blended
        }
    }

    private static func difficultyRank(_ d: Difficulty) -> Int {
        switch d { case .easy: return 0; case .medium: return 1; case .hard: return 2 }
    }

    /// Splits `items` into chunks of at most `size`, keeping chunk sizes even (9 → 5 + 4, not 4 + 4 + 1).
    static func balancedChunks<T>(_ items: [T], size: Int) -> [[T]] {
        guard !items.isEmpty else { return [] }
        let count = Int((Double(items.count) / Double(size)).rounded(.up))
        var out: [[T]] = []
        var start = 0
        for i in 0..<count {
            let len = items.count / count + (i < items.count % count ? 1 : 0)
            out.append(Array(items[start..<start + len]))
            start += len
        }
        return out
    }

    /// The whole learning path, built from the team's current house specs.
    static func units(for recipes: [Recipe]) -> [PathUnit] {
        let usable = recipes.filter { !$0.ingredients.isEmpty }
        let easiest = usable.sorted { (difficultyRank($0.difficulty), $0.name) < (difficultyRank($1.difficulty), $1.name) }
        var units: [PathUnit] = []

        // Unit 1: the fundamentals.
        units.append(PathUnit(
            id: "basics", number: 1, title: "Bar Basics", subtitle: "Glassware, garnish, and the shake",
            colorHex: "#D9468F", symbol: "star.fill",
            nodes: [
                PathNode(id: "basics-glass", kind: .glassware(easiest.prefix(8).map(\.id)), title: "Glass & method",
                         subtitle: "Which glass, and shaken or stirred?", symbol: "wineglass.fill"),
                PathNode(id: "skill-shake-lesson", kind: .skill(.shakeLesson, nil), title: Skill.shakeLesson.title,
                         subtitle: "Learn the motion, then shake along for 12 seconds", symbol: "figure.cooldown"),
                PathNode(id: "basics-garnish", kind: .garnishQuiz, title: "Garnish school",
                         subtitle: "Cuts, yields, and what goes on what", symbol: "leaf.fill"),
                PathNode(id: "chest-basics", kind: .chest, title: "Tip jar", subtitle: "Open it for tips", symbol: "gift.fill"),
            ]))

        var placedShakeRecord = false
        for fam in Family.allCases {
            let members = usable.filter { family($0) == fam }
                .sorted { (difficultyRank($0.difficulty), $0.name) < (difficultyRank($1.difficulty), $1.name) }
            for (ci, chunk) in balancedChunks(members, size: 4).enumerated() {
                let unitID = "\(fam)-\(ci)"
                let number = units.count + 1
                var nodes: [PathNode] = []
                let half = (chunk.count + 1) / 2
                for (i, r) in chunk.enumerated() {
                    nodes.append(PathNode(id: "lesson-\(r.id.uuidString)", kind: .lesson(r.id), title: r.name,
                                          subtitle: "Learn the house spec", symbol: r.method.symbol))
                    if i == 0 {
                        nodes.append(PathNode(id: "build-\(r.id.uuidString)", kind: .skill(.buildGuide, r.id), title: "Watch: \(r.name)",
                                              subtitle: "Follow the step-by-step build to the end", symbol: "cube.transparent.fill"))
                    }
                    if i == half - 1 && chunk.count > 2 {
                        nodes.append(PathNode(id: "review-\(unitID)-a", kind: .review(Array(chunk.prefix(half)).map(\.id)), title: "Quick review",
                                              subtitle: chunk.prefix(half).map(\.name).joined(separator: ", "), symbol: "arrow.counterclockwise"))
                        if fam == .sours && !placedShakeRecord {
                            placedShakeRecord = true
                            nodes.append(PathNode(id: "skill-shake-record", kind: .skill(.shakeRecord, nil), title: Skill.shakeRecord.title,
                                                  subtitle: "Score 60 or more on a filmed or phone-in-hand shake", symbol: "video.fill", blocking: false))
                        }
                    }
                }
                nodes.append(PathNode(id: "review-\(unitID)-b", kind: .review(chunk.map(\.id)), title: "Unit review",
                                      subtitle: "Every drink in this unit", symbol: "checkmark.seal.fill"))
                nodes.append(PathNode(id: "chest-\(unitID)", kind: .chest, title: "Tip jar", subtitle: "Open it for tips", symbol: "gift.fill"))
                let level = min(5, max(1, number - 1))
                nodes.append(PathNode(id: "boss-\(unitID)", kind: .boss(level: level, recipes: chunk.map(\.id)), title: "Rush Hour: Level \(level)",
                                      subtitle: "Serve \(Boss.target(level: level)) drinks before the shift ends", symbol: "flame.fill"))
                let suffix = ci == 0 ? "" : " \(ci + 1)"
                units.append(PathUnit(id: unitID, number: number, title: fam.title + suffix, subtitle: fam.subtitle,
                                      colorHex: fam.colorHex, symbol: fam.symbol, nodes: nodes))
            }
        }
        return units
    }

    static func statuses(_ units: [PathUnit], game: GameState) -> [String: NodeStatus] {
        var out: [String: NodeStatus] = [:]
        var open = true
        for node in units.flatMap(\.nodes) {
            if isDone(node, game: game) {
                out[node.id] = .done
            } else if open {
                out[node.id] = .open
                if node.blocking { open = false }
            } else {
                out[node.id] = .locked
            }
        }
        return out
    }

    static func isDone(_ node: PathNode, game: GameState) -> Bool {
        if case .chest = node.kind { return game.chestsOpened.contains(node.id) }
        return game.stars(node.id) > 0
    }

    /// The next node the learner should do (the one the path points at).
    static func next(_ units: [PathUnit], game: GameState) -> PathNode? {
        let s = statuses(units, game: game)
        return units.flatMap(\.nodes).first { s[$0.id] == .open && $0.blocking }
    }

    static func chestTips(_ id: String) -> Int {
        let h = id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return 15 + (h % 4) * 5
    }
}

enum Boss {
    static func target(level: Int) -> Int { 3 + level }
    static func stars(served: Int, walkouts: Int, level: Int) -> Int {
        let t = target(level: level)
        guard served >= t else { return 0 }
        if walkouts == 0 && served >= t + 2 { return 3 }
        if walkouts <= 1 { return 2 }
        return 1
    }
}

// MARK: - Lessons

struct BuildQuestion: Hashable {
    var recipeID: UUID
    var prompt: String
    var options: [String]
    var answers: Set<String>
}

struct OrderQuestion: Hashable {
    var recipeID: UUID
    var prompt: String
    var steps: [String]
    var shuffled: [String]
}

enum LessonItem: Identifiable, Hashable {
    case choice(QuizQuestion)
    case build(BuildQuestion, UUID)
    case order(OrderQuestion, UUID)

    var id: UUID {
        switch self {
        case .choice(let q): return q.id
        case .build(_, let id), .order(_, let id): return id
        }
    }

    var recipeID: UUID? {
        switch self {
        case .choice(let q): return q.recipeID
        case .build(let q, _): return q.recipeID
        case .order(let q, _): return q.recipeID
        }
    }

    var prompt: String {
        switch self {
        case .choice(let q): return q.prompt
        case .build(let q, _): return q.prompt
        case .order(let q, _): return q.prompt
        }
    }

    /// The correct answer, written out for the feedback banner.
    var answerText: String {
        switch self {
        case .choice(let q): return q.answer
        case .build(let q, _): return q.options.filter { q.answers.contains($0) }.joined(separator: ", ")
        case .order(let q, _): return q.steps.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        }
    }

    var explanation: String {
        if case .choice(let q) = self { return q.explanation }
        return ""
    }

    func isCorrect(choice: String) -> Bool {
        if case .choice(let q) = self { return q.answer == choice }
        return false
    }

    func isCorrect(selection: Set<String>) -> Bool {
        if case .build(let q, _) = self { return selection == q.answers }
        return false
    }

    func isCorrect(order: [String]) -> Bool {
        if case .order(let q, _) = self { return order == q.steps }
        return false
    }
}

enum LessonBuilder {
    static func build<G: RandomNumberGenerator>(_ r: Recipe, pool: [Recipe], using rng: inout G) -> BuildQuestion? {
        let own = r.ingredients.filter { $0.unit.isLiquid || $0.unit == .leaf || $0.unit == .wedge }
        guard own.count >= 2 else { return nil }
        let picks = Array(own.shuffled(using: &rng).prefix(4))
        let ownNames = Set(r.ingredients.map(\.normalizedName))
        var seen = Set<String>()
        let distractors = pool.filter { $0.id != r.id }.flatMap(\.ingredients)
            .filter { !ownNames.contains($0.normalizedName) && seen.insert($0.normalizedName).inserted }
            .map(\.name).shuffled(using: &rng).prefix(6 - min(picks.count, 3))
        guard distractors.count >= 2 else { return nil }
        let options = (picks.map(\.name) + distractors).shuffled(using: &rng)
        return BuildQuestion(recipeID: r.id, prompt: "Build a \(r.name): tap everything that goes in it.",
                             options: options, answers: Set(picks.map(\.name)))
    }

    static func order<G: RandomNumberGenerator>(_ r: Recipe, using rng: inout G) -> OrderQuestion? {
        var seen = Set<String>()
        let titles = BuildPlanner.steps(for: r).map(\.title).filter { seen.insert($0).inserted }
        guard titles.count >= 3 else { return nil }
        let steps = Array(titles.prefix(5))
        var shuffled = steps.shuffled(using: &rng)
        var tries = 0
        while shuffled == steps && tries < 5 { shuffled.shuffle(using: &rng); tries += 1 }
        if shuffled == steps { shuffled.reverse() }
        return OrderQuestion(recipeID: r.id, prompt: "Put the \(r.name) build in order.", steps: steps, shuffled: shuffled)
    }

    static func garnishQuestions<G: RandomNumberGenerator>(using rng: inout G) -> [QuizQuestion] {
        let guides = GarnishLibrary.all.filter { $0.yieldPerUnit > 0 }.shuffled(using: &rng)
        var out: [QuizQuestion] = []
        for g in guides.prefix(3) {
            let right = Int(g.yieldPerUnit.rounded())
            var wrong = Set<Int>()
            for d in [-4, -2, 2, 4, 6, -1, 1].shuffled(using: &rng) where right + d > 0 && wrong.count < 3 { wrong.insert(right + d) }
            let options = ([right] + wrong).map(String.init).shuffled(using: &rng)
            let unit = g.unitName.hasSuffix("s") ? String(g.unitName.dropLast()) : g.unitName
            out.append(QuizQuestion(recipeID: UUID(), kind: .garnish, prompt: "How many \(g.name.lowercased())s should you get from one \(unit)?",
                                    options: options, answer: String(right), explanation: "Plan on \(right) per \(unit) when you prep."))
        }
        for g in guides.dropFirst(3).prefix(2) {
            var seen = Set([g.storage])
            let others = GarnishLibrary.all.map(\.storage).filter { seen.insert($0).inserted }.shuffled(using: &rng).prefix(3)
            guard others.count >= 2 else { continue }
            out.append(QuizQuestion(recipeID: UUID(), kind: .garnish, prompt: "How do you store \(g.name.lowercased())s?",
                                    options: ([g.storage] + others).shuffled(using: &rng), answer: g.storage,
                                    explanation: "\(g.name): \(g.storage.lowercased()). Good for \(g.shelfLife.lowercased())."))
        }
        return out
    }

    static func items<G: RandomNumberGenerator>(for kind: NodeKind, pool: [Recipe], using rng: inout G) -> [LessonItem] {
        func recipe(_ id: UUID) -> Recipe? { pool.first { $0.id == id } }
        var out: [LessonItem] = []
        switch kind {
        case .lesson(let id):
            guard let r = recipe(id) else { return [] }
            out += QuizBuilder.questions(for: r, pool: pool, using: &rng).map(LessonItem.choice)
            out.shuffle(using: &rng)
            if let b = build(r, pool: pool, using: &rng) { out.append(.build(b, UUID())) }
            if let o = order(r, using: &rng) { out.append(.order(o, UUID())) }
        case .review(let ids):
            let drinks = ids.compactMap(recipe)
            let per = max(2, Int((6.0 / Double(max(1, drinks.count))).rounded(.up)))
            for r in drinks {
                out += QuizBuilder.questions(for: r, pool: pool, using: &rng).shuffled(using: &rng).prefix(per).map(LessonItem.choice)
            }
            out.shuffle(using: &rng)
            out = Array(out.prefix(7))
            if let r = ids.compactMap(recipe).randomElement(using: &rng), let b = build(r, pool: pool, using: &rng) { out.append(.build(b, UUID())) }
        case .glassware(let ids):
            for r in ids.compactMap(recipe) {
                out += QuizBuilder.questions(for: r, pool: pool, using: &rng).filter { $0.kind == .glass || $0.kind == .method }
                    .shuffled(using: &rng).prefix(1).map(LessonItem.choice)
            }
            out.shuffle(using: &rng)
            out = Array(out.prefix(8))
        case .garnishQuiz:
            let drinks = pool.filter { !$0.garnish.isEmpty }.shuffled(using: &rng).prefix(4)
            for r in drinks {
                out += QuizBuilder.questions(for: r, pool: pool, using: &rng).filter { $0.kind == .garnish }.map(LessonItem.choice)
            }
            out += garnishQuestions(using: &rng).map(LessonItem.choice)
            out.shuffle(using: &rng)
            out = Array(out.prefix(8))
        case .skill, .boss, .chest:
            break
        }
        return out
    }
}

struct LessonResult: Hashable {
    var total: Int
    var mistakes: Int
    var maxCombo: Int
    var seconds: Double

    var accuracy: Double { total == 0 ? 0 : Double(total) / Double(total + mistakes) }
    var perfect: Bool { mistakes == 0 && total > 0 }
}

enum LessonScoring {
    static func stars(_ r: LessonResult) -> Int {
        if r.perfect { return 3 }
        if r.mistakes <= max(1, r.total / 5) { return 2 }
        return 1
    }

    static func xp(_ r: LessonResult, base: Int = 15) -> Int {
        base + (r.perfect ? 5 : 0) + min(5, r.maxCombo / 3)
    }

    static func tips(_ r: LessonResult) -> Int { r.perfect ? 10 : 5 }
}

// MARK: - Daily quests

struct Quest: Identifiable, Hashable {
    enum Metric: String { case xp, lessons, perfects, combo, rush, shake, drills, builds }
    var id: String
    var title: String
    var symbol: String
    var metric: Metric
    var target: Int
    var reward: Int
}

enum Quests {
    static let pool: [Quest] = [
        Quest(id: "lessons2", title: "Finish 2 lessons", symbol: "book.fill", metric: .lessons, target: 2, reward: 15),
        Quest(id: "perfect1", title: "Get a perfect lesson", symbol: "sparkles", metric: .perfects, target: 1, reward: 20),
        Quest(id: "combo5", title: "Get 5 right in a row", symbol: "bolt.fill", metric: .combo, target: 5, reward: 15),
        Quest(id: "rush1", title: "Work a Rush Hour shift", symbol: "flame.fill", metric: .rush, target: 1, reward: 15),
        Quest(id: "shake60", title: "Score 60+ on a shake", symbol: "figure.cooldown", metric: .shake, target: 60, reward: 20),
        Quest(id: "drill1", title: "Do a Spec Drill", symbol: "rectangle.stack.fill", metric: .drills, target: 1, reward: 10),
        Quest(id: "build1", title: "Watch a build guide to the end", symbol: "cube.transparent.fill", metric: .builds, target: 1, reward: 10),
    ]

    static func today(_ dayKey: String, goal: Int) -> [Quest] {
        let seed = dayKey.unicodeScalars.reduce(UInt64(1469598103934665603)) { ($0 ^ UInt64($1.value)) &* 1099511628211 }
        var rng = SeededGenerator(seed: seed)
        let xpQuest = Quest(id: "xp", title: "Earn \(goal + 10) XP", symbol: "bolt.circle.fill", metric: .xp, target: goal + 10, reward: 15)
        return [xpQuest] + Array(pool.shuffled(using: &rng).prefix(2))
    }

    static func progress(_ q: Quest, day: DayStats, xpToday: Int) -> Int {
        let v: Int
        switch q.metric {
        case .xp: v = xpToday
        case .lessons: v = day.lessons
        case .perfects: v = day.perfects
        case .combo: v = day.bestCombo
        case .rush: v = day.rushPlayed
        case .shake: v = day.bestShake
        case .drills: v = day.drills
        case .builds: v = day.builds
        }
        return min(q.target, v)
    }

    static func isComplete(_ q: Quest, day: DayStats, xpToday: Int) -> Bool { progress(q, day: day, xpToday: xpToday) >= q.target }
}

// MARK: - Achievements

struct Achievement: Identifiable, Hashable {
    var id: String
    var title: String
    var detail: String
    var symbol: String
    var colorHex: String
}

struct AchievementContext {
    var lessons = 0
    var perfects = 0
    var streak = 0
    var mastered = 0
    var totalRecipes = 0
    var bestShake = 0
    var bestRush = 0
    var specEdits = 0
    var onTeam = false
    var level = 1
    var podiums = 0
    var unitsDone = 0
}

enum Achievements {
    static let reward = 25
    static let all: [Achievement] = [
        Achievement(id: "first-pour", title: "First Pour", detail: "Finish your first lesson", symbol: "drop.fill", colorHex: "#D9468F"),
        Achievement(id: "streak-7", title: "On Fire", detail: "Keep a 7-day streak", symbol: "flame.fill", colorHex: "#F57C00"),
        Achievement(id: "streak-30", title: "Unstoppable", detail: "Keep a 30-day streak", symbol: "flame.circle.fill", colorHex: "#C62828"),
        Achievement(id: "perfect-10", title: "Perfectionist", detail: "Finish 10 perfect lessons", symbol: "sparkles", colorHex: "#8E3FE0"),
        Achievement(id: "unit-1", title: "Graduate", detail: "Finish a whole unit", symbol: "graduationcap.fill", colorHex: "#1E9E8A"),
        Achievement(id: "spec-master", title: "Spec Master", detail: "Master every drink on the menu", symbol: "crown.fill", colorHex: "#E8A317"),
        Achievement(id: "shake-85", title: "Iron Shaker", detail: "Score 85+ on a shake", symbol: "figure.cooldown", colorHex: "#1565C0"),
        Achievement(id: "rush-250", title: "Slammed & Smiling", detail: "Make $250 in one Rush Hour", symbol: "dollarsign.circle.fill", colorHex: "#2E7D32"),
        Achievement(id: "author", title: "House Author", detail: "Add or edit a house spec", symbol: "pencil.and.list.clipboard", colorHex: "#6D4C41"),
        Achievement(id: "team", title: "Team Player", detail: "Join or start a bar team", symbol: "person.3.fill", colorHex: "#00897B"),
        Achievement(id: "level-5", title: "Head Bartender", detail: "Reach level 5", symbol: "star.circle.fill", colorHex: "#F04880"),
        Achievement(id: "podium", title: "Podium", detail: "Finish top 3 in a weekly league", symbol: "trophy.fill", colorHex: "#E8A317"),
    ]

    static func earned(_ c: AchievementContext) -> Set<String> {
        var s = Set<String>()
        if c.lessons >= 1 { s.insert("first-pour") }
        if c.streak >= 7 { s.insert("streak-7") }
        if c.streak >= 30 { s.insert("streak-30") }
        if c.perfects >= 10 { s.insert("perfect-10") }
        if c.unitsDone >= 1 { s.insert("unit-1") }
        if c.totalRecipes > 0 && c.mastered >= c.totalRecipes { s.insert("spec-master") }
        if c.bestShake >= 85 { s.insert("shake-85") }
        if c.bestRush >= 250 { s.insert("rush-250") }
        if c.specEdits >= 1 { s.insert("author") }
        if c.onTeam { s.insert("team") }
        if c.level >= 5 { s.insert("level-5") }
        if c.podiums >= 1 { s.insert("podium") }
        return s
    }
}

// MARK: - Weekly league

struct LeagueEntry: Identifiable, Hashable {
    var id: UUID
    var name: String
    var emoji: String
    var colorHex: String
    var xp: Int
    var streak: Int
    var isMe: Bool
}

enum League {
    static let tiers = ["Well", "Call", "Premium", "Top Shelf", "Reserve"]
    static let tierColors = ["#9E9E9E", "#B87333", "#8E3FE0", "#E8A317", "#D9468F"]

    static func standings(members: [Member], me: UUID?, myName: String, myEmoji: String, myColor: String,
                          myWeeklyXP: Int, myStreak: Int, week: String) -> [LeagueEntry] {
        var entries = members.filter { $0.id != me }.map { m in
            LeagueEntry(id: m.id, name: m.displayName, emoji: m.avatarEmoji, colorHex: m.avatarColor,
                        xp: m.xpWeek == week ? (m.weeklyXp ?? 0) : 0, streak: m.streak ?? 0, isMe: false)
        }
        entries.append(LeagueEntry(id: me ?? UUID(uuidString: "00000000-0000-0000-0000-000000000000")!, name: myName.isEmpty ? "You" : myName,
                                   emoji: myEmoji, colorHex: myColor, xp: myWeeklyXP, streak: myStreak, isMe: true))
        return entries.sorted { a, b in
            if a.xp != b.xp { return a.xp > b.xp }
            if a.isMe != b.isMe { return a.isMe }
            return a.name < b.name
        }
    }

    static func reward(rank: Int, entrants: Int, xp: Int) -> Int {
        guard entrants >= 2, xp > 0 else { return 0 }
        switch rank {
        case 1: return 50
        case 2: return 30
        case 3: return entrants >= 4 ? 20 : 0
        default: return 0
        }
    }

    /// When a new week starts, pays out last week's finish and moves the learner up or down a tier.
    /// Returns (rank, tips) for last week, or nil if there was nothing to settle.
    @discardableResult
    static func rollover(_ g: inout GameState, currentWeek: String) -> (rank: Int, tips: Int)? {
        guard let snap = g.league, snap.week != currentWeek else { return nil }
        let tips = reward(rank: snap.rank, entrants: snap.entrants, xp: snap.xp)
        g.tips += tips
        if tips > 0 && snap.rank <= 3 {
            g.leaguePodiums += 1
            g.leagueTier = min(tiers.count - 1, g.leagueTier + 1)
        } else if snap.xp == 0 {
            g.leagueTier = max(0, g.leagueTier - 1)
        }
        g.league = LeagueSnapshot(week: currentWeek, rank: 1, entrants: 1, xp: 0)
        return (snap.rank, tips)
    }
}
