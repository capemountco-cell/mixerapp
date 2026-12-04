import CoreGraphics
import XCTest
@testable import Mixer

final class FractionTests: XCTestCase {
    func testFormat() {
        XCTAssertEqual(Fraction.format(0.75), "¾")
        XCTAssertEqual(Fraction.format(1.5), "1½")
        XCTAssertEqual(Fraction.format(2), "2")
        XCTAssertEqual(Fraction.format(0.25), "¼")
        XCTAssertEqual(Fraction.format(0.33), "⅓")
        XCTAssertEqual(Fraction.format(1.99), "2")
        XCTAssertEqual(Fraction.format(0.45), "0.45")
    }

    func testParse() {
        XCTAssertEqual(Fraction.parse("3/4"), 0.75)
        XCTAssertEqual(Fraction.parse("1 1/2"), 1.5)
        XCTAssertEqual(Fraction.parse("¾"), 0.75)
        XCTAssertEqual(Fraction.parse("1½"), 1.5)
        XCTAssertEqual(Fraction.parse(".5"), 0.5)
        XCTAssertNil(Fraction.parse("abc"))
        XCTAssertNil(Fraction.parse(""))
    }
}

final class RecipeDiffTests: XCTestCase {
    private var daiquiri: Recipe { SeedData.recipes.first { $0.name == "Daiquiri" }! }

    func testSyrupReductionReadsNaturally() {
        var edited = daiquiri
        let i = edited.ingredients.firstIndex { $0.name == "Simple Syrup" }!
        edited.ingredients[i].amount = 0.25
        let details = RecipeDiff.details(old: daiquiri, new: edited)
        XCTAssertEqual(details.count, 1)
        XCTAssertEqual(details[0].text, "Simple Syrup: ¾ oz → ¼ oz (½ oz less)")
        XCTAssertEqual(RecipeDiff.summary(details), "Simple Syrup: ¾ oz → ¼ oz (½ oz less)")
    }

    func testAddRemoveAndFields() {
        var edited = daiquiri
        edited.ingredients.removeAll { $0.name == "White Rum" }
        edited.ingredients.append(Ingredient(amount: 2, unit: .oz, name: "Aged Rum"))
        edited.glass = .nickNora
        edited.garnish = "Lime twist"
        let texts = RecipeDiff.details(old: daiquiri, new: edited).map(\.text)
        XCTAssertTrue(texts.contains("Added 2 oz Aged Rum"))
        XCTAssertTrue(texts.contains("Removed White Rum"))
        XCTAssertTrue(texts.contains("Glass: Coupe → Nick & Nora"))
        XCTAssertTrue(texts.contains("Garnish: Lime wheel → Lime twist"))
        XCTAssertTrue(RecipeDiff.summary(RecipeDiff.details(old: daiquiri, new: edited)).contains("more"))
    }

    func testNoChanges() {
        XCTAssertTrue(RecipeDiff.details(old: daiquiri, new: daiquiri).isEmpty)
    }

    func testIngredientMatchingIgnoresCase() {
        var edited = daiquiri
        let i = edited.ingredients.firstIndex { $0.name == "Lime Juice" }!
        edited.ingredients[i].name = "lime juice"
        XCTAssertTrue(RecipeDiff.details(old: daiquiri, new: edited).isEmpty)
    }
}

final class StudyTests: XCTestCase {
    func testLeitnerPromotesAndResets() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        var s = Leitner.review(nil, correct: true, now: now)
        XCTAssertEqual(s.box, 2)
        XCTAssertEqual(s.due, now.addingTimeInterval(86_400))
        s = Leitner.review(s, correct: true, now: now)
        XCTAssertEqual(s.box, 3)
        s = Leitner.review(s, correct: false, now: now)
        XCTAssertEqual(s.box, 1)
        XCTAssertEqual(s.wrong, 1)
        XCTAssertEqual(s.correct, 2)
        for _ in 0..<10 { s = Leitner.review(s, correct: true, now: now) }
        XCTAssertEqual(s.box, Leitner.maxBox)
    }

    func testQueuePutsDueBeforeUnseenAndSkipsFuture() {
        let now = Date()
        let recipes = Array(SeedData.recipes.prefix(4))
        var p = StudyProgress()
        p.cards[recipes[0].id] = StudyCardState(box: 3, due: now.addingTimeInterval(3600), correct: 2, wrong: 0) // not due
        p.cards[recipes[1].id] = StudyCardState(box: 1, due: now.addingTimeInterval(-60), correct: 0, wrong: 1)  // due
        let q = Leitner.queue(recipes, progress: p, now: now, limit: 10)
        XCTAssertEqual(q.first?.id, recipes[1].id)
        XCTAssertFalse(q.contains { $0.id == recipes[0].id })
        XCTAssertEqual(q.count, 3)
    }

    func testStreak() {
        let cal = Calendar(identifier: .gregorian)
        let d1 = cal.date(from: DateComponents(year: 2026, month: 3, day: 1, hour: 20))!
        var p = StudyProgress()
        XP.registerStudy(&p, now: d1, calendar: cal)
        XCTAssertEqual(p.streakDays, 1)
        XP.registerStudy(&p, now: d1.addingTimeInterval(3600), calendar: cal)
        XCTAssertEqual(p.streakDays, 1)
        XP.registerStudy(&p, now: d1.addingTimeInterval(86_400), calendar: cal)
        XCTAssertEqual(p.streakDays, 2)
        XP.registerStudy(&p, now: d1.addingTimeInterval(86_400 * 4), calendar: cal)
        XCTAssertEqual(p.streakDays, 1)
    }

    func testLevels() {
        XCTAssertEqual(XP.level(for: 0), 1)
        XCTAssertEqual(XP.level(for: 250), 2)
        XCTAssertEqual(XP.title(forLevel: 1), "Barback")
        XCTAssertEqual(XP.title(forLevel: 99), "Legend")
    }

    func testQuizQuestionsAreWellFormed() {
        var rng = SeededGenerator(seed: 42)
        for r in SeedData.recipes {
            let qs = QuizBuilder.questions(for: r, pool: SeedData.recipes, using: &rng)
            XCTAssertGreaterThanOrEqual(qs.count, 3, r.name)
            for q in qs {
                XCTAssertTrue(q.options.contains(q.answer), "\(r.name) \(q.kind)")
                XCTAssertEqual(Set(q.options).count, q.options.count, "duplicate options in \(q.prompt)")
                XCTAssertGreaterThanOrEqual(q.options.count, 3)
            }
        }
    }

    func testSeededGeneratorIsDeterministic() {
        var a = SeededGenerator(seed: 7), b = SeededGenerator(seed: 7)
        XCTAssertEqual((0..<5).map { _ in a.next() }, (0..<5).map { _ in b.next() })
    }
}

final class RushEngineTests: XCTestCase {
    private var margarita: Recipe { SeedData.recipes.first { $0.name == "Margarita" }! }

    private func perfectBuild(_ r: Recipe) -> DrinkBuild {
        DrinkBuild(ingredients: Set(r.ingredients.map(\.normalizedName)), method: r.method, glass: r.glass, garnished: true)
    }

    func testEvaluatePerfectAndMistakes() {
        let r = margarita
        XCTAssertEqual(RushEngine.evaluate(perfectBuild(r), against: r).accuracy, 1)
        var b = perfectBuild(r)
        b.method = .stir
        b.garnished = false
        let result = RushEngine.evaluate(b, against: r)
        XCTAssertLessThan(result.accuracy, 1)
        XCTAssertTrue(result.issues.contains("Should be shaken"))
        XCTAssertTrue(result.issues.contains { $0.hasPrefix("No garnish") })
    }

    func testServeAndWalkout() {
        let engine = RushEngine(menu: [margarita], config: RushConfig(seats: 2, shiftLength: 200, basePatience: 30, spawnEvery: 1000, maxWalkouts: 3), seed: 1)
        let order = engine.spawn()!
        let event = engine.serve(seat: order.seat, build: perfectBuild(margarita))
        guard case .served(_, let out)? = event else { return XCTFail("expected served") }
        XCTAssertGreaterThan(out.tip, 0)
        XCTAssertEqual(engine.served, 1)
        XCTAssertEqual(engine.perfect, 1)

        let second = engine.spawn()!
        var walked = false
        for _ in 0..<1000 where !walked {
            walked = engine.tick(0.1).contains { if case .walkedOut(let o) = $0 { return o.id == second.id } else { return false } }
        }
        XCTAssertTrue(walked)
        XCTAssertEqual(engine.walkouts, 1)
    }

    func testBadDrinkGetsSentBackAndStays() {
        let engine = RushEngine(menu: [margarita], config: RushConfig(seats: 1, shiftLength: 200, basePatience: 30, spawnEvery: 1000, maxWalkouts: 3), seed: 2)
        let order = engine.spawn()!
        let event = engine.serve(seat: order.seat, build: DrinkBuild(ingredients: ["gin"], method: .stir, glass: .flute, garnished: false))
        guard case .sentBack? = event else { return XCTFail("expected sent back") }
        XCTAssertNotNil(engine.orders[order.seat])
        XCTAssertEqual(engine.combo, 0)
    }

    func testShiftEndsAfterThreeWalkouts() {
        let engine = RushEngine(menu: [margarita], config: RushConfig(seats: 4, shiftLength: 1000, basePatience: 1, spawnEvery: 0.5, maxWalkouts: 3), seed: 3)
        var over = false
        for _ in 0..<2000 where !over { _ = engine.tick(0.1); over = engine.isOver }
        XCTAssertTrue(over)
        XCTAssertEqual(engine.walkouts, 3)
    }

    func testLevelsGetHarder() {
        XCTAssertLessThan(RushConfig.level(5).basePatience, RushConfig.level(1).basePatience)
        XCTAssertLessThan(RushConfig.level(5).spawnEvery, RushConfig.level(1).spawnEvery)
    }
}

final class ShakeAnalyzerTests: XCTestCase {
    /// Synthetic person shaking a tin at `hz` strokes/s for `seconds`, with given stroke size (normalized units).
    private func frames(hz: Double, seconds: Double, amplitude: Double, fps: Double = 15, handY: Double = 0.62,
                        leadIn: Double = 1, twoHands: Bool = true) -> [PoseFrame] {
        let total = seconds + leadIn * 2
        return (0..<Int(total * fps)).map { i in
            let t = Double(i) / fps
            let shaking = t >= leadIn && t < leadIn + seconds
            let d = shaking ? amplitude * sin(2 * .pi * hz * (t - leadIn)) : 0
            let hand = CGPoint(x: 0.55 + d * 0.8, y: handY + d * 0.6)
            let elbow = CGPoint(x: 0.6 + d * 0.4, y: 0.5 + d * 0.3)
            return PoseFrame(time: t,
                             leftWrist: CGPoint(x: hand.x - 0.03, y: hand.y),
                             rightWrist: twoHands ? CGPoint(x: hand.x + 0.03, y: hand.y + 0.02) : CGPoint(x: 0.2, y: 0.3),
                             leftElbow: elbow, rightElbow: CGPoint(x: elbow.x + 0.1, y: elbow.y),
                             leftShoulder: CGPoint(x: 0.35, y: 0.62), rightShoulder: CGPoint(x: 0.65, y: 0.62))
        }
    }

    func testGoodShakeScoresHigh() {
        let m = ShakeAnalyzer.analyze(frames: frames(hz: 3, seconds: 12, amplitude: 0.15))
        XCTAssertEqual(m.strokesPerSecond, 3, accuracy: 0.5)
        XCTAssertEqual(m.activeSeconds, 12, accuracy: 2)
        XCTAssertGreaterThan(m.rangeOfMotion, 0.6)
        XCTAssertGreaterThan(m.twoHandedShare, 0.9)
        let report = ShakeAnalyzer.report(for: m)
        XCTAssertGreaterThanOrEqual(report.score, 80, "\(report.issues.map(\.title))")
    }

    func testShortSlowTinyShakeIsFlagged() {
        let m = ShakeAnalyzer.analyze(frames: frames(hz: 1.5, seconds: 4, amplitude: 0.05))
        let titles = ShakeAnalyzer.report(for: m).issues.map(\.title)
        XCTAssertTrue(titles.contains("Shake was too short"), "\(titles)")
        XCTAssertTrue(titles.contains("Stroke is too small"), "\(titles)")
    }

    func testLowHandsAndOneHandFlagged() {
        let m = ShakeAnalyzer.analyze(frames: frames(hz: 3, seconds: 12, amplitude: 0.15, handY: 0.05, twoHands: false))
        let titles = ShakeAnalyzer.report(for: m).issues.map(\.title)
        XCTAssertTrue(titles.contains("Tin is too low"), "\(titles)")
        XCTAssertTrue(titles.contains("Use both hands"), "\(titles)")
    }

    func testNoPoseIsReported() {
        let empty = (0..<60).map { PoseFrame(time: Double($0) / 15) }
        let r = ShakeAnalyzer.report(for: ShakeAnalyzer.analyze(frames: empty))
        XCTAssertEqual(r.issues.first?.title, "I couldn't see you clearly")
    }

    func testMotionAnalysis() {
        let rate = 100.0
        let samples = (0..<1000).map { i -> Double in 2.5 * abs(sin(2 * .pi * 3 * Double(i) / rate)) }
        let m = ShakeAnalyzer.analyzeMotion(magnitudes: samples, rate: rate)
        XCTAssertEqual(m.strokesPerSecond, 3, accuracy: 0.3)
        XCTAssertEqual(m.activeSeconds, 10, accuracy: 0.5)
        XCTAssertEqual(m.peakG, 2.5, accuracy: 0.1)
        XCTAssertGreaterThanOrEqual(ShakeAnalyzer.report(for: m).score, 85)
    }
}

final class BuildPlannerTests: XCTestCase {
    func testMargaritaSteps() {
        let r = SeedData.recipes.first { $0.name == "Margarita" }!
        let steps = BuildPlanner.steps(for: r)
        XCTAssertEqual(steps.first?.title, "Grab a rocks glass")
        XCTAssertTrue(steps.contains { $0.title == "Rim with salt" })
        XCTAssertEqual(steps.filter { if case .pour = $0.action { return true } else { return false } }.count, 4)
        XCTAssertTrue(steps.contains { if case .shake = $0.action { return true } else { return false } })
        XCTAssertEqual(steps.last?.title, "Garnish: Lime wheel")
        XCTAssertEqual(steps.map(\.number), Array(1...steps.count))
        // Fill rises in the tin, then moves to the glass.
        let pours = steps.filter { if case .pour = $0.action { return true } else { return false } }
        XCTAssertEqual(pours.map(\.vesselFill), pours.map(\.vesselFill).sorted())
        XCTAssertGreaterThan(steps.last!.glassFill, 0.8)
    }

    func testBuiltDrinkPoursIntoGlassOverIce() {
        let r = SeedData.recipes.first { $0.name == "Gin & Tonic" }!
        let steps = BuildPlanner.steps(for: r)
        let iceIndex = steps.firstIndex { if case .addIce = $0.action { return true } else { return false } }!
        let pourIndex = steps.firstIndex { if case .pour = $0.action { return true } else { return false } }!
        XCTAssertLessThan(iceIndex, pourIndex)
        XCTAssertTrue(steps.contains { $0.title == "Top with Tonic Water" })
        XCTAssertFalse(steps.contains { if case .strain = $0.action { return true } else { return false } })
    }

    func testServedUpShakeIsDoubleStrained() {
        let r = SeedData.recipes.first { $0.name == "Daiquiri" }!
        let steps = BuildPlanner.steps(for: r)
        XCTAssertEqual(steps.first?.title, "Chill the coupe")
        XCTAssertTrue(steps.contains { if case .strain(let d) = $0.action { return d } else { return false } })
    }

    func testEverySeedRecipePlans() {
        for r in SeedData.recipes {
            let steps = BuildPlanner.steps(for: r)
            XCTAssertGreaterThanOrEqual(steps.count, 3, r.name)
            XCTAssertFalse(steps.contains { $0.title.isEmpty }, r.name)
        }
    }

    func testGarnishRimSplit() {
        XCTAssertEqual(BuildPlanner.rimFrom(garnish: "Salt rim, lime wheel"), "salt")
        XCTAssertEqual(BuildPlanner.garnishOnly("Salt rim, lime wheel", removingRim: "salt"), "Lime wheel")
        XCTAssertNil(BuildPlanner.rimFrom(garnish: "Orange peel"))
    }
}

final class PrepPlannerTests: XCTestCase {
    func testPlanScalesWithVolume() {
        let slow = PrepPlanner.plan(menu: SeedData.recipes, expectedDrinks: 60)
        let busy = PrepPlanner.plan(menu: SeedData.recipes, expectedDrinks: 300)
        XCTAssertFalse(slow.isEmpty)
        let slowLime = slow.first { $0.key == "lime-wheel" }!
        let busyLime = busy.first { $0.key == "lime-wheel" }!
        XCTAssertGreaterThan(busyLime.count, slowLime.count)
        // 3 of 20 drinks use lime wheels: 60 drinks → 9 → +20% → 11 wheels → 2 limes.
        XCTAssertEqual(slowLime.count, 11)
        XCTAssertEqual(slowLime.units, 2)
    }
}

final class SyncTests: XCTestCase {
    private func row(_ r: Recipe, version: Int, deleted: Bool = false) -> ServerRecipe {
        ServerRecipe(id: r.id, data: r, version: version, updatedBy: nil, updatedAt: Date(), deleted: deleted)
    }

    func testApplyUpdatesAddsAndDeletes() {
        let local = Array(SeedData.recipes.prefix(3))
        var edited = local[1]
        edited.notes = "Changed"
        let newDrink = Recipe(name: "House Sour")
        let merged = SyncMerge.apply([row(edited, version: 4), row(local[2], version: 2, deleted: true), row(newDrink, version: 1)], to: local)
        XCTAssertEqual(merged.map(\.id), [local[0].id, local[1].id, newDrink.id])
        XCTAssertEqual(merged[1].notes, "Changed")
        XCTAssertEqual(merged[1].version, 4)
    }

    func testNotifyOnlyOthersAndNew() {
        let me = UUID(), other = UUID()
        let changes = [
            RecipeChange(id: 5, recipeId: UUID(), recipeName: "A", memberId: other, kind: .edited, summary: "", details: [], createdAt: Date()),
            RecipeChange(id: 6, recipeId: UUID(), recipeName: "B", memberId: me, kind: .edited, summary: "", details: [], createdAt: Date()),
            RecipeChange(id: 7, recipeId: UUID(), recipeName: "C", memberId: other, kind: .added, summary: "", details: [], createdAt: Date()),
        ]
        XCTAssertEqual(SyncMerge.toNotify(changes, me: me, after: 5).map(\.id), [7])
        XCTAssertEqual(SyncMerge.mergeFeed(Array(changes.prefix(1)), changes).map(\.id), [7, 6, 5])
    }

    func testDecodesServerPayload() throws {
        let json = """
        {"team":{"id":"16055131-0f12-4cd7-80f9-11659c83ef1b","name":"Bar","join_code":"NP52DX"},
         "member":{"id":"29c15d26-5ef3-4b72-993f-41e27c3b029b","role":"manager","avatar_color":"#D9468F","avatar_emoji":"🧪","display_name":"Tester","last_seen_at":"2026-12-04T09:38:32.773088+00:00"},
         "server_time":"2026-12-04T09:38:33.27667+00:00",
         "members":[],
         "recipes":[{"id":"11111111-2222-3333-4444-555555555555","data":{"id":"11111111-2222-3333-4444-555555555555","name":"Test Sour","colorHex":"#FFFFFF","garnishKey":"cherry"},"version":2,"updated_by":"29c15d26-5ef3-4b72-993f-41e27c3b029b","updated_at":"2026-12-04T09:38:33.27667+00:00","deleted":false}],
         "changes":[{"id":1,"kind":"edited","details":[{"field":"Simple Syrup","from":"¾ oz","to":"¼ oz","text":"Simple Syrup: ¾ oz → ¼ oz (½ oz less)"}],"summary":"x","member_id":"29c15d26-5ef3-4b72-993f-41e27c3b029b","recipe_id":"11111111-2222-3333-4444-555555555555","created_at":"2026-12-04T09:38:33.27667+00:00","recipe_name":"Test Sour"}],
         "garnish_photos":[{"garnish_key":"lime-wheel","photo_url":"https://x/y.jpg","updated_by":null,"updated_at":"2026-12-04T09:38:33+00:00"}]}
        """
        let p = try JSONCoding.decoder.decode(SyncPayload.self, from: Data(json.utf8))
        XCTAssertEqual(p.team.joinCode, "NP52DX")
        XCTAssertEqual(p.member.avatarEmoji, "🧪")
        XCTAssertEqual(p.recipes.first?.recipe.name, "Test Sour")
        XCTAssertEqual(p.recipes.first?.recipe.version, 2)
        XCTAssertEqual(p.recipes.first?.recipe.garnishKey, "cherry")
        XCTAssertEqual(p.recipes.first?.recipe.method, .shake)
        XCTAssertEqual(p.changes.first?.details.first?.to, "¼ oz")
        XCTAssertEqual(p.garnishPhotos.first?.garnishKey, "lime-wheel")
    }

    func testRecipeRoundTripsThroughPayloadEncoding() throws {
        let r = SeedData.recipes[0]
        let data = try JSONCoding.encoder.encode(r)
        let back = try JSONCoding.decoder.decode(Recipe.self, from: data)
        XCTAssertEqual(back, r)
    }

    @MainActor
    func testStorePersistsAndReloads() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("mixer-test-\(UUID().uuidString).json")
        let store = AppStore(fileURL: url)
        XCTAssertEqual(store.recipes.count, SeedData.recipes.count)
        let id = store.recipes[0].id
        store.toggleFavorite(id)
        var edited = store.recipes[0]
        edited.notes = "Local edit"
        try await store.save(recipe: edited)   // no team: saves locally
        store.saveNow()
        let reloaded = AppStore(fileURL: url)
        XCTAssertTrue(reloaded.isFavorite(id))
        XCTAssertEqual(reloaded.recipe(id)?.notes, "Local edit")
        XCTAssertEqual(reloaded.recipe(id)?.version, 2)
        try? FileManager.default.removeItem(at: url)
    }
}
