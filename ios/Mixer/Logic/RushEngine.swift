import Foundation

/// Rush Hour: guests sit at the bar, order drinks from the house menu, and walk out if they wait too long.
/// The player builds each drink (ingredients, method, glass, garnish) and serves it for tips.
struct RushOrder: Identifiable, Hashable {
    let id: UUID
    let seat: Int
    let recipeID: UUID
    let guest: String
    let arrivedAt: TimeInterval
    var patience: TimeInterval
    var remakes: Int = 0

    func remaining(at time: TimeInterval) -> TimeInterval { max(0, arrivedAt + patience - time) }
    func patienceFraction(at time: TimeInterval) -> Double { patience <= 0 ? 0 : remaining(at: time) / patience }
}

struct DrinkBuild: Hashable {
    var ingredients: Set<String> = []   // normalized names
    var method: MixMethod?
    var glass: Glass?
    var garnished = false

    var isEmpty: Bool { ingredients.isEmpty && method == nil && glass == nil && !garnished }
}

struct ServeOutcome: Hashable {
    var accuracy: Double
    var tip: Int
    var issues: [String]
    var accepted: Bool
}

enum RushEvent: Hashable {
    case arrived(RushOrder)
    case walkedOut(RushOrder)
    case served(RushOrder, ServeOutcome)
    case sentBack(RushOrder, ServeOutcome)
    case shiftOver(score: Int)
}

struct RushConfig: Hashable {
    var seats = 4
    var shiftLength: TimeInterval = 120
    var basePatience: TimeInterval = 45
    var spawnEvery: TimeInterval = 9
    var maxWalkouts = 3

    static func level(_ n: Int) -> RushConfig {
        var c = RushConfig()
        let k = Double(max(0, n - 1))
        c.basePatience = max(22, 45 - k * 5)
        c.spawnEvery = max(4, 9 - k * 1.2)
        c.seats = min(6, 4 + (n - 1) / 2)
        return c
    }
}

final class RushEngine {
    let config: RushConfig
    let menu: [Recipe]
    private(set) var time: TimeInterval = 0
    private(set) var orders: [Int: RushOrder] = [:]   // seat -> order
    private(set) var score = 0
    private(set) var served = 0
    private(set) var perfect = 0
    private(set) var walkouts = 0
    private(set) var combo = 0
    private(set) var isOver = false
    private var nextSpawn: TimeInterval = 1.5
    private var rng: SeededGenerator

    private static let guests = ["Maya", "Jules", "Theo", "Priya", "Sam", "Nico", "Ava", "Leo", "Zoe", "Omar", "Iris", "Kai", "Rosa", "Finn"]

    init(menu: [Recipe], config: RushConfig = RushConfig(), seed: UInt64 = UInt64(Date().timeIntervalSince1970)) {
        self.menu = menu.filter { !$0.ingredients.isEmpty }
        self.config = config
        self.rng = SeededGenerator(seed: seed)
    }

    func recipe(for order: RushOrder) -> Recipe? { menu.first { $0.id == order.recipeID } }

    /// Every ingredient on the rail for this shift, sorted.
    var rail: [String] {
        var seen = Set<String>()
        var names: [String] = []
        for r in menu { for i in r.ingredients where seen.insert(i.normalizedName).inserted { names.append(i.name) } }
        return names.sorted()
    }

    @discardableResult
    func tick(_ dt: TimeInterval) -> [RushEvent] {
        guard !isOver, dt > 0 else { return [] }
        time += dt
        var events: [RushEvent] = []

        for (seat, order) in orders where order.remaining(at: time) <= 0 {
            orders[seat] = nil
            walkouts += 1
            combo = 0
            events.append(.walkedOut(order))
        }

        if time >= nextSpawn, time < config.shiftLength - 5 {
            nextSpawn = time + config.spawnEvery * Double.random(in: 0.7...1.3, using: &rng)
            if let order = spawn() { events.append(.arrived(order)) }
        }

        if time >= config.shiftLength || walkouts >= config.maxWalkouts {
            isOver = true
            events.append(.shiftOver(score: score))
        }
        return events
    }

    @discardableResult
    func spawn() -> RushOrder? {
        let free = (0..<config.seats).filter { orders[$0] == nil }
        guard let seat = free.randomElement(using: &rng), let recipe = menu.randomElement(using: &rng) else { return nil }
        let patience = config.basePatience + Double(recipe.ingredients.count) * 3
        let order = RushOrder(id: UUID(), seat: seat, recipeID: recipe.id,
                              guest: Self.guests.randomElement(using: &rng) ?? "Guest", arrivedAt: time, patience: patience)
        orders[seat] = order
        return order
    }

    static func evaluate(_ build: DrinkBuild, against recipe: Recipe) -> (accuracy: Double, issues: [String]) {
        var checks = 0.0, passed = 0.0
        var issues: [String] = []
        let required = Set(recipe.ingredients.map(\.normalizedName))
        let names = Dictionary(recipe.ingredients.map { ($0.normalizedName, $0.name) }, uniquingKeysWith: { a, _ in a })

        for key in required {
            checks += 1
            if build.ingredients.contains(key) { passed += 1 } else { issues.append("Missing \(names[key] ?? key)") }
        }
        let extras = build.ingredients.subtracting(required)
        if !extras.isEmpty {
            checks += 1
            issues.append("Shouldn't have \(extras.sorted().joined(separator: ", "))")
        }
        checks += 1
        if build.method == recipe.method { passed += 1 } else { issues.append("Should be \(recipe.method.pastTense)") }
        checks += 1
        if build.glass == recipe.glass { passed += 1 } else { issues.append("Wrong glass, use a \(recipe.glass.title.lowercased())") }
        if !recipe.garnish.isEmpty {
            checks += 1
            if build.garnished { passed += 1 } else { issues.append("No garnish (\(recipe.garnish.lowercased()))") }
        }
        return (checks == 0 ? 0 : passed / checks, issues)
    }

    @discardableResult
    func serve(seat: Int, build: DrinkBuild) -> RushEvent? {
        guard !isOver, var order = orders[seat], let recipe = recipe(for: order) else { return nil }
        let (accuracy, issues) = Self.evaluate(build, against: recipe)
        if accuracy < 0.7 {
            combo = 0
            order.patience = max(order.remaining(at: time) * 0.75, 1) + (time - order.arrivedAt)
            order.remakes += 1
            orders[seat] = order
            return .sentBack(order, ServeOutcome(accuracy: accuracy, tip: 0, issues: issues, accepted: false))
        }
        let speed = order.patienceFraction(at: time)
        combo += 1
        let multiplier = 1.0 + Double(min(combo - 1, 5)) * 0.2
        let tip = Int(((10 * accuracy) + (8 * speed)) * multiplier.rounded(toPlaces: 1))
        score += tip
        served += 1
        if issues.isEmpty { perfect += 1 }
        orders[seat] = nil
        return .served(order, ServeOutcome(accuracy: accuracy, tip: tip, issues: issues, accepted: true))
    }
}

extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let p = pow(10.0, Double(places))
        return (self * p).rounded() / p
    }
}
