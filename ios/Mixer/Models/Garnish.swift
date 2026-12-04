import Foundation

enum GarnishGroup: String, CaseIterable, Identifiable {
    case citrus = "Citrus", herb = "Herbs", fruit = "Fruit", rim = "Rims", specialty = "Specialty"
    var id: String { rawValue }
}

/// A prep guide for one garnish.
struct GarnishGuide: Identifiable, Hashable {
    var key: String
    var name: String
    var group: GarnishGroup
    var symbol: String
    var colorHex: String
    var tools: [String]
    var steps: [String]
    var tips: [String]
    var shelfLife: String
    var storage: String
    /// How many garnishes one fruit or unit yields (for prep lists).
    var yieldPerUnit: Double
    var unitName: String
    var id: String { key }
}

enum GarnishLibrary {
    static let all: [GarnishGuide] = [
        .init(key: "lime-wheel", name: "Lime Wheel", group: .citrus, symbol: "circle.circle", colorHex: "#7CB342",
              tools: ["Paring knife", "Cutting board"],
              steps: ["Wash and dry the lime. Cut off both ends.", "Slice straight across into 1/4 inch (6 mm) wheels.",
                      "Cut a slit from the centre to the edge so it sits on the rim.", "Lay the wheels flat in a lidded container lined with a damp towel."],
              tips: ["Wheels should be even. Uneven wheels look sloppy on a rim.", "Skip the end pieces. Use them for juicing."],
              shelfLife: "1 shift", storage: "Covered, chilled, on a damp towel", yieldPerUnit: 8, unitName: "limes"),
        .init(key: "lime-wedge", name: "Lime Wedge", group: .citrus, symbol: "triangle", colorHex: "#8BC34A",
              tools: ["Chef's knife", "Cutting board"],
              steps: ["Trim both nubs off the lime.", "Halve it lengthwise, then cut each half into 4 wedges.",
                      "Trim the white pith off the centre edge.", "Cut a small notch across the middle to hang it on the rim."],
              tips: ["Cut 8 wedges per lime for highballs.", "Squeeze test: a good wedge gives juice easily."],
              shelfLife: "1 shift", storage: "Covered, chilled", yieldPerUnit: 8, unitName: "limes"),
        .init(key: "lemon-twist", name: "Lemon Twist", group: .citrus, symbol: "tornado", colorHex: "#FBC02D",
              tools: ["Y-peeler", "Paring knife", "Channel knife (optional)"],
              steps: ["Peel a 2 to 3 inch strip with the Y-peeler, top to bottom.", "Trim the edges straight to make a neat rectangle.",
                      "Trim away most of the white pith, which is bitter.", "Over the drink, pinch skin-side down to express the oils, then twist and drop it in or hang it on the rim."],
              tips: ["Express over the drink, then run the peel around the rim.", "Peel just before service for the brightest oils."],
              shelfLife: "4 hours", storage: "Covered with a damp towel", yieldPerUnit: 6, unitName: "lemons"),
        .init(key: "orange-peel", name: "Orange Peel (expressed)", group: .citrus, symbol: "seal", colorHex: "#FB8C00",
              tools: ["Y-peeler", "Paring knife"],
              steps: ["Peel a wide coin about the size of two fingers.", "Trim it into a neat oval and shave the pith thin.",
                      "Hold it skin-side down 2 inches above the drink and pinch to spray the oils.", "Wipe it around the rim and drop it in, or discard it as the spec says."],
              tips: ["Old Fashioned and Negroni: express, then drop it in.", "A thick, pithy peel makes a bitter drink."],
              shelfLife: "4 hours", storage: "Covered with a damp towel", yieldPerUnit: 8, unitName: "oranges"),
        .init(key: "flamed-orange", name: "Flamed Orange Peel", group: .citrus, symbol: "flame", colorHex: "#F4511E",
              tools: ["Y-peeler", "Wooden matches or a lighter"],
              steps: ["Cut a fresh coin of peel with a little pith left on to protect it.", "Light a match and warm the skin for 2 to 3 seconds.",
                      "Hold the flame between the peel and the drink, then pinch sharply. The oils flash.", "Rub the peel on the rim and drop it in."],
              tips: ["Keep the flame away from the guest and any hair.", "Use a fresh peel every time. Dry peels won't flash."],
              shelfLife: "Cut to order", storage: "Prep the oranges only", yieldPerUnit: 8, unitName: "oranges"),
        .init(key: "orange-half-wheel", name: "Orange Half-Wheel", group: .citrus, symbol: "circle.lefthalf.filled", colorHex: "#FFA726",
              tools: ["Chef's knife", "Cutting board"],
              steps: ["Trim the ends and slice into 1/4 inch wheels.", "Cut each wheel in half.", "Notch the flesh so it hangs on the rim, or lay it in a spritz."],
              tips: ["Choose thin-skinned oranges for clean wheels."],
              shelfLife: "1 shift", storage: "Covered, chilled", yieldPerUnit: 14, unitName: "oranges"),
        .init(key: "mint-sprig", name: "Mint Sprig", group: .herb, symbol: "leaf", colorHex: "#43A047",
              tools: ["Scissors", "Container of cold water"],
              steps: ["Pick the bushy top 3 inches of the stems.", "Strip the lower leaves (save them for muddling).",
                      "Stand the sprigs in cold water like flowers.", "Before garnishing, give the sprig a light slap between your palms to wake up the aroma."],
              tips: ["Place it next to the straw so the guest smells it on every sip.", "Wilted mint perks up after 10 minutes in ice water."],
              shelfLife: "2 days", storage: "Stems in water, loosely covered, chilled", yieldPerUnit: 10, unitName: "bunches"),
        .init(key: "cherry", name: "Cocktail Cherry", group: .fruit, symbol: "circle.fill", colorHex: "#B71C1C",
              tools: ["Cocktail picks", "Bar spoon"],
              steps: ["Spoon cherries from the jar with a clean bar spoon. Never use your fingers.", "Skewer 1 to 3 on a pick, or drop one in the bottom of the glass.",
                      "Keep a small ramekin of cherries with a little syrup in your well."],
              tips: ["Use quality brandied or Amarena-style cherries for a premium drink."],
              shelfLife: "Opened jar: 3 months", storage: "Refrigerate after opening", yieldPerUnit: 60, unitName: "jars"),
        .init(key: "salt-rim", name: "Salt Rim", group: .rim, symbol: "aqi.low", colorHex: "#B0BEC5",
              tools: ["Rimming tray or a small plate", "Lime wedge", "Kosher or flaky salt"],
              steps: ["Pour salt into a shallow tray.", "Run a lime wedge around the outside of the rim, about half the glass.",
                      "Hold the glass sideways and roll only the outside edge in the salt.", "Tap off the excess so no salt falls into the drink."],
              tips: ["A half rim lets the guest choose salt or no salt.", "Never get salt on the inside of the glass."],
              shelfLife: "Rim to order", storage: "Covered salt tray", yieldPerUnit: 40, unitName: "cups of salt"),
        .init(key: "sugar-rim", name: "Sugar Rim", group: .rim, symbol: "sparkles", colorHex: "#F8BBD0",
              tools: ["Rimming tray", "Lemon wedge", "Fine sugar"],
              steps: ["Fill a tray with superfine sugar.", "Wet the outer rim with a lemon wedge.", "Roll the outside edge in the sugar, then tap off the excess."],
              tips: ["Mix in citrus zest for a brighter rim."],
              shelfLife: "Rim to order", storage: "Covered, dry", yieldPerUnit: 40, unitName: "cups of sugar"),
        .init(key: "coffee-beans", name: "Coffee Beans", group: .specialty, symbol: "circle.grid.2x1.fill", colorHex: "#5D4037",
              tools: ["Small ramekin"],
              steps: ["Choose 3 whole, unbroken beans.", "Float them gently in the centre of the crema in a triangle."],
              tips: ["Three beans stand for health, wealth and happiness.", "Pour the espresso martini hard so the foam holds the beans."],
              shelfLife: "1 month", storage: "Airtight, dry", yieldPerUnit: 300, unitName: "bags"),
        .init(key: "cucumber-ribbon", name: "Cucumber Ribbon", group: .specialty, symbol: "water.waves", colorHex: "#66BB6A",
              tools: ["Y-peeler or mandoline", "Cocktail pick"],
              steps: ["Peel long, thin ribbons lengthwise down the cucumber.", "Discard the first skin-only strip.", "Fold it into waves and skewer it, or line the inside of the glass before adding ice."],
              tips: ["Keep the ribbons in cold water so they stay crisp."],
              shelfLife: "1 shift", storage: "In cold water, chilled", yieldPerUnit: 12, unitName: "cucumbers"),
        .init(key: "pineapple-wedge", name: "Pineapple Wedge & Leaf", group: .fruit, symbol: "triangle.fill", colorHex: "#FDD835",
              tools: ["Chef's knife", "Cutting board"],
              steps: ["Top and tail the pineapple, then quarter it lengthwise.", "Cut each quarter into 1 inch thick triangles, leaving the skin on.",
                      "Notch the flesh so it sits on the rim.", "Tuck 2 or 3 fronds behind it for height."],
              tips: ["Save the best fronds from the crown in water."],
              shelfLife: "2 days", storage: "Covered, chilled", yieldPerUnit: 24, unitName: "pineapples"),
        .init(key: "olive", name: "Olives on a Pick", group: .specialty, symbol: "circle.dotted", colorHex: "#827717",
              tools: ["Cocktail picks", "Bar spoon"],
              steps: ["Pull pitted olives from the brine with a spoon.", "Skewer 1 or 3 olives (odd numbers) on a pick.", "Rest the pick across the glass or drop it in."],
              tips: ["Pat them dry so the brine doesn't cloud the drink unless it's ordered dirty."],
              shelfLife: "Opened jar: 3 weeks", storage: "In brine, chilled", yieldPerUnit: 40, unitName: "jars"),
    ]

    static func guide(for key: String?) -> GarnishGuide? {
        guard let key else { return nil }
        return all.first { $0.key == key }
    }
}

/// Builds a shift prep list from the menu: how many of each garnish to cut and how much fruit to pull.
enum PrepPlanner {
    struct Line: Identifiable, Hashable {
        var key: String
        var name: String
        var count: Int
        var units: Int
        var unitName: String
        var id: String { key }
    }

    /// `expectedDrinks` are spread evenly across the menu, plus a 20% buffer.
    static func plan(menu: [Recipe], expectedDrinks: Int) -> [Line] {
        let withGarnish = menu.compactMap { r -> String? in r.garnishKey }
        guard !withGarnish.isEmpty, !menu.isEmpty else { return [] }
        let perDrink = Double(expectedDrinks) / Double(menu.count)
        var counts: [String: Double] = [:]
        for key in withGarnish { counts[key, default: 0] += perDrink }
        return counts.compactMap { key, raw in
            guard let g = GarnishLibrary.guide(for: key) else { return nil }
            let count = Int((raw * 1.2).rounded(.up))
            let units = max(1, Int((Double(count) / g.yieldPerUnit).rounded(.up)))
            return Line(key: key, name: g.name, count: count, units: units, unitName: g.unitName)
        }
        .sorted { $0.count > $1.count }
    }
}
