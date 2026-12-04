import Foundation

enum DrinkCategory: String, Codable, CaseIterable, Identifiable {
    case cocktail, mocktail, highball, shot

    var id: String { rawValue }
    var title: String {
        switch self {
        case .cocktail: return "Cocktail"
        case .mocktail: return "Mocktail"
        case .highball: return "Highball"
        case .shot: return "Shot"
        }
    }
}

enum MixMethod: String, Codable, CaseIterable, Identifiable {
    case shake, stir, build, blend, muddle

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var pastTense: String {
        switch self {
        case .shake: return "shaken"
        case .stir: return "stirred"
        case .build: return "built in the glass"
        case .blend: return "blended"
        case .muddle: return "muddled"
        }
    }
    var symbol: String {
        switch self {
        case .shake: return "arrow.up.and.down.and.arrow.left.and.right"
        case .stir: return "arrow.triangle.2.circlepath"
        case .build: return "square.stack.3d.up"
        case .blend: return "tornado"
        case .muddle: return "hammer"
        }
    }
}

enum Glass: String, Codable, CaseIterable, Identifiable {
    case coupe, rocks, highball, collins, martini, margarita, mule, nickNora, flute, wine, hurricane, shot, irishCoffee

    var id: String { rawValue }
    var title: String {
        switch self {
        case .coupe: return "Coupe"
        case .rocks: return "Rocks"
        case .highball: return "Highball"
        case .collins: return "Collins"
        case .martini: return "Martini"
        case .margarita: return "Margarita"
        case .mule: return "Copper Mug"
        case .nickNora: return "Nick & Nora"
        case .flute: return "Flute"
        case .wine: return "Wine"
        case .hurricane: return "Hurricane"
        case .shot: return "Shot"
        case .irishCoffee: return "Irish Coffee"
        }
    }
    /// Stemmed glasses are chilled and served up (no ice).
    var isServedUp: Bool { [.coupe, .martini, .nickNora, .flute, .margarita].contains(self) }
}

enum IceType: String, Codable, CaseIterable, Identifiable {
    case none, cubes, crushed, largeCube, spear

    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "Up (no ice)"
        case .cubes: return "Cubed ice"
        case .crushed: return "Crushed ice"
        case .largeCube: return "Large cube"
        case .spear: return "Collins spear"
        }
    }
}

enum Difficulty: String, Codable, CaseIterable, Identifiable {
    case easy, medium, hard
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum MeasureUnit: String, Codable, CaseIterable, Identifiable {
    case oz, ml, dash, barspoon, drop, leaf, wedge, piece, slice, top, pinch

    var id: String { rawValue }
    var title: String {
        switch self {
        case .oz: return "oz"
        case .ml: return "ml"
        case .dash: return "dash"
        case .barspoon: return "bsp"
        case .drop: return "drop"
        case .leaf: return "leaves"
        case .wedge: return "wedge"
        case .piece: return "pc"
        case .slice: return "slice"
        case .top: return "top"
        case .pinch: return "pinch"
        }
    }
    /// Units poured from a bottle / jigger (liquid).
    var isLiquid: Bool { [.oz, .ml, .dash, .barspoon, .drop, .top].contains(self) }
    /// Approximate volume in oz, used for fill levels in build guides.
    func ounces(_ amount: Double) -> Double {
        switch self {
        case .oz: return amount
        case .ml: return amount / 29.57
        case .dash: return amount * 0.03
        case .barspoon: return amount * 0.17
        case .drop: return amount * 0.002
        case .top: return 2.0
        default: return 0
        }
    }
}

struct Ingredient: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var amount: Double
    var unit: MeasureUnit
    var name: String

    var amountText: String {
        if unit == .top { return "Top" }
        let n = Fraction.format(amount)
        switch unit {
        case .dash: return amount == 1 ? "1 dash" : "\(n) dashes"
        case .drop: return amount == 1 ? "1 drop" : "\(n) drops"
        case .leaf: return "\(n) leaves"
        case .wedge: return amount == 1 ? "1 wedge" : "\(n) wedges"
        case .slice: return amount == 1 ? "1 slice" : "\(n) slices"
        default: return "\(n) \(unit.title)"
        }
    }
    var normalizedName: String { name.normalizedKey }
}

struct Recipe: Codable, Hashable, Identifiable {
    var id: UUID
    var name: String
    var tagline: String
    var category: DrinkCategory
    var method: MixMethod
    var glass: Glass
    var ice: IceType
    var garnish: String
    var garnishKey: String?
    var difficulty: Difficulty
    var ingredients: [Ingredient]
    var steps: [String]
    var notes: String
    var colorHex: String
    var photoURL: String?
    var isFeatured: Bool
    // Server metadata (filled from the row, not authored).
    var version: Int
    var updatedBy: UUID?
    var updatedAt: Date?

    init(id: UUID = UUID(), name: String, tagline: String = "", category: DrinkCategory = .cocktail,
         method: MixMethod = .shake, glass: Glass = .coupe, ice: IceType = .none, garnish: String = "",
         garnishKey: String? = nil, difficulty: Difficulty = .easy, ingredients: [Ingredient] = [],
         steps: [String] = [], notes: String = "", colorHex: String = "#E8A33D", photoURL: String? = nil,
         isFeatured: Bool = false, version: Int = 1, updatedBy: UUID? = nil, updatedAt: Date? = nil) {
        self.id = id; self.name = name; self.tagline = tagline; self.category = category
        self.method = method; self.glass = glass; self.ice = ice; self.garnish = garnish
        self.garnishKey = garnishKey; self.difficulty = difficulty; self.ingredients = ingredients
        self.steps = steps; self.notes = notes; self.colorHex = colorHex; self.photoURL = photoURL
        self.isFeatured = isFeatured; self.version = version; self.updatedBy = updatedBy; self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, name, tagline, category, method, glass, ice, garnish, garnishKey, difficulty
        case ingredients, steps, notes, colorHex, photoURL, isFeatured, version, updatedBy, updatedAt
    }

    // Tolerant decoding so recipes edited by older/newer app versions never break sync.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        tagline = (try? c.decodeIfPresent(String.self, forKey: .tagline)) ?? ""
        category = (try? c.decodeIfPresent(DrinkCategory.self, forKey: .category)) ?? .cocktail
        method = (try? c.decodeIfPresent(MixMethod.self, forKey: .method)) ?? .shake
        glass = (try? c.decodeIfPresent(Glass.self, forKey: .glass)) ?? .rocks
        ice = (try? c.decodeIfPresent(IceType.self, forKey: .ice)) ?? .none
        garnish = (try? c.decodeIfPresent(String.self, forKey: .garnish)) ?? ""
        garnishKey = try? c.decodeIfPresent(String.self, forKey: .garnishKey)
        difficulty = (try? c.decodeIfPresent(Difficulty.self, forKey: .difficulty)) ?? .easy
        ingredients = (try? c.decodeIfPresent([Ingredient].self, forKey: .ingredients)) ?? []
        steps = (try? c.decodeIfPresent([String].self, forKey: .steps)) ?? []
        notes = (try? c.decodeIfPresent(String.self, forKey: .notes)) ?? ""
        colorHex = (try? c.decodeIfPresent(String.self, forKey: .colorHex)) ?? "#E8A33D"
        photoURL = try? c.decodeIfPresent(String.self, forKey: .photoURL)
        isFeatured = (try? c.decodeIfPresent(Bool.self, forKey: .isFeatured)) ?? false
        version = (try? c.decodeIfPresent(Int.self, forKey: .version)) ?? 1
        updatedBy = try? c.decodeIfPresent(UUID.self, forKey: .updatedBy)
        updatedAt = try? c.decodeIfPresent(Date.self, forKey: .updatedAt)
    }

    var liquidIngredients: [Ingredient] { ingredients.filter { $0.unit.isLiquid } }
    var totalOunces: Double { ingredients.reduce(0) { $0 + $1.unit.ounces($1.amount) } }

    /// Short line like "Tequila · Lime · Triple Sec".
    var ingredientLine: String { ingredients.prefix(3).map(\.name).joined(separator: " · ") }

    func matches(_ query: String) -> Bool {
        let q = query.normalizedKey
        if q.isEmpty { return true }
        if name.normalizedKey.contains(q) || tagline.normalizedKey.contains(q) || garnish.normalizedKey.contains(q) { return true }
        if category.title.normalizedKey.contains(q) || method.title.normalizedKey.contains(q) { return true }
        return ingredients.contains { $0.normalizedName.contains(q) }
    }
}

extension String {
    /// Lowercased, trimmed, diacritics removed, whitespace collapsed.
    var normalizedKey: String {
        folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }
}
