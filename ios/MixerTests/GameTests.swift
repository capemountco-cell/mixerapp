import XCTest
@testable import Mixer

final class GameTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private func date(_ s: String, _ hour: Int = 12) -> Date {
        let parts = s.split(separator: "-").map { Int($0)! }
        return cal.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: hour))!
    }

    // MARK: Days

    func testDayAndWeekKeys() {
        XCTAssertEqual(DayKey.key(date("2026-12-04"), calendar: cal), "2026-12-04")
        // Friday 4 Dec 2026 → week starts Monday 30 Nov.
        XCTAssertEqual(DayKey.weekKey(date("2026-12-04"), calendar: cal), "2026-11-30")
        XCTAssertEqual(DayKey.weekKey(date("2026-11-30", 0), calendar: cal), "2026-11-30")
        XCTAssertEqual(DayKey.weekKey(date("2026-12-06", 23), calendar: cal), "2026-11-30")
        XCTAssertEqual(DayKey.weekKey(date("2026-12-07"), calendar: cal), "2026-12-07")
    }

    // MARK: Hearts

    func testHeartsLoseAndRegenerate() {
        var g = GameState()
        let t0 = date("2026-12-04", 10)
        Hearts.lose(&g, now: t0)
        Hearts.lose(&g, now: t0)
        XCTAssertEqual(g.hearts, 3)
        XCTAssertEqual(Hearts.current(g, now: t0.addingTimeInterval(29 * 60)), 3)
        XCTAssertEqual(Hearts.current(g, now: t0.addingTimeInterval(31 * 60)), 4)
        XCTAssertEqual(Hearts.current(g, now: t0.addingTimeInterval(61 * 60)), 5)
        XCTAssertEqual(Hearts.current(g, now: t0.addingTimeInterval(500 * 60)), 5)
        let next = Hearts.nextHeartIn(g, now: t0.addingTimeInterval(40 * 60))!
        XCTAssertEqual(next, 20 * 60, accuracy: 1)
        Hearts.regen(&g, now: t0.addingTimeInterval(40 * 60))
        XCTAssertEqual(g.hearts, 4)
        XCTAssertNil(Hearts.nextHeartIn(GameState(), now: t0))
    }

    func testHeartsNeverBelowZeroAndGainCaps() {
        var g = GameState()
        let t = date("2026-12-04")
        for _ in 0..<8 { Hearts.lose(&g, now: t) }
        XCTAssertEqual(g.hearts, 0)
        Hearts.gain(&g, 10, now: t)
        XCTAssertEqual(g.hearts, Hearts.capacity)
        XCTAssertNil(g.heartsUpdatedAt)
    }

    // MARK: Streak

    func testStreakCountsBackFromTodayOrYesterday() {
        var g = GameState()
        for d in ["2026-12-01", "2026-12-02", "2026-12-03"] { g.xpByDay[d] = 10 }
        XCTAssertEqual(Streak.current(g, now: date("2026-12-04"), calendar: cal), 3, "today not done yet keeps yesterday's streak")
        XCTAssertFalse(Streak.doneToday(g, now: date("2026-12-04"), calendar: cal))
        g.xpByDay["2026-12-04"] = 5
        XCTAssertEqual(Streak.current(g, now: date("2026-12-04"), calendar: cal), 4)
        XCTAssertEqual(Streak.current(g, now: date("2026-12-06"), calendar: cal), 0, "missing a whole day breaks it")
    }

    func testFreezesCoverMissedDays() {
        var g = GameState()
        g.xpByDay["2026-12-01"] = 10
        g.xpByDay["2026-12-02"] = 10
        g.streakFreezes = 1
        // Missed the 3rd; it's now the 4th.
        XCTAssertEqual(Streak.applyFreezes(&g, now: date("2026-12-04"), calendar: cal), 1)
        XCTAssertEqual(g.streakFreezes, 0)
        XCTAssertEqual(Streak.current(g, now: date("2026-12-04"), calendar: cal), 3)

        var h = GameState()
        h.xpByDay["2026-12-01"] = 10
        h.streakFreezes = 1
        // Missed two days with one freeze: nothing is spent.
        XCTAssertEqual(Streak.applyFreezes(&h, now: date("2026-12-04"), calendar: cal), 0)
        XCTAssertEqual(h.streakFreezes, 1)

        var empty = GameState()
        empty.streakFreezes = 2
        XCTAssertEqual(Streak.applyFreezes(&empty, now: date("2026-12-04"), calendar: cal), 0, "no streak to protect")
    }

    func testWeeklyXPAndHistory() {
        var g = GameState()
        g.xpByDay["2026-11-29"] = 99   // previous week (Sunday)
        g.xpByDay["2026-11-30"] = 10
        g.xpByDay["2026-12-04"] = 25
        XCTAssertEqual(g.weeklyXP(now: date("2026-12-04"), calendar: cal), 35)
        let h = g.history(days: 7, now: date("2026-12-04"), calendar: cal)
        XCTAssertEqual(h.count, 7)
        XCTAssertEqual(h.last?.xp, 25)
        XCTAssertEqual(h.first?.xp, 0)
    }

    func testRollDayResetsQuestCounters() {
        var g = GameState()
        g.rollDay(date("2026-12-04"), calendar: cal)
        g.day.lessons = 3
        g.rollDay(date("2026-12-04", 22), calendar: cal)
        XCTAssertEqual(g.day.lessons, 3)
        g.rollDay(date("2026-12-05"), calendar: cal)
        XCTAssertEqual(g.day.lessons, 0)
        XCTAssertEqual(g.day.day, "2026-12-05")
    }

    // MARK: Path

    func testBalancedChunks() {
        XCTAssertEqual(Curriculum.balancedChunks(Array(1...9), size: 4).map(\.count), [3, 3, 3])
        XCTAssertEqual(Curriculum.balancedChunks(Array(1...8), size: 4).map(\.count), [4, 4])
        XCTAssertEqual(Curriculum.balancedChunks(Array(1...5), size: 4).map(\.count), [3, 2])
        XCTAssertEqual(Curriculum.balancedChunks([Int](), size: 4).count, 0)
    }

    func testPathCoversEveryDrinkWithStableUniqueIDs() {
        let units = Curriculum.units(for: SeedData.recipes)
        XCTAssertEqual(units.first?.title, "Bar Basics")
        let nodes = units.flatMap(\.nodes)
        XCTAssertEqual(Set(nodes.map(\.id)).count, nodes.count, "node ids are unique")
        let lessonRecipes = nodes.compactMap { n -> UUID? in if case .lesson(let id) = n.kind { return id }; return nil }
        XCTAssertEqual(Set(lessonRecipes), Set(SeedData.recipes.map(\.id)), "every drink gets a lesson")
        XCTAssertEqual(units.map(\.number), Array(1...units.count))
        // Every unit after basics ends with a boss, preceded by a chest.
        for u in units.dropFirst() {
            if case .boss = u.nodes.last!.kind {} else { XCTFail("\(u.title) should end with Rush Hour") }
            if case .chest = u.nodes[u.nodes.count - 2].kind {} else { XCTFail("\(u.title) should have a tip jar before the boss") }
            XCTAssertLessThanOrEqual(u.nodes.filter { if case .lesson = $0.kind { return true }; return false }.count, 4)
        }
        XCTAssertEqual(Curriculum.units(for: SeedData.recipes).flatMap(\.nodes).map(\.id), nodes.map(\.id), "deterministic")
        XCTAssertEqual(nodes.filter { $0.id == "skill-shake-record" }.count, 1)
    }

    func testPathUnlocksInOrderAndOptionalNodesDontBlock() {
        let units = Curriculum.units(for: SeedData.recipes)
        let nodes = units.flatMap(\.nodes)
        var g = GameState()
        var s = Curriculum.statuses(units, game: g)
        XCTAssertEqual(s[nodes[0].id], .open)
        XCTAssertEqual(s[nodes[1].id], .locked)
        XCTAssertEqual(Curriculum.next(units, game: g)?.id, nodes[0].id)

        g.nodeStars[nodes[0].id] = 2
        s = Curriculum.statuses(units, game: g)
        XCTAssertEqual(s[nodes[0].id], .done)
        XCTAssertEqual(s[nodes[1].id], .open)

        // Complete everything up to the optional shake-recording node; the node after it should also open.
        let recordIndex = nodes.firstIndex { $0.id == "skill-shake-record" }!
        for n in nodes[..<recordIndex] {
            if case .chest = n.kind { g.chestsOpened.insert(n.id) } else { g.nodeStars[n.id] = 1 }
        }
        s = Curriculum.statuses(units, game: g)
        XCTAssertEqual(s["skill-shake-record"], .open)
        XCTAssertEqual(s[nodes[recordIndex + 1].id], .open)
        XCTAssertEqual(s[nodes[recordIndex + 2].id], .locked)
        XCTAssertEqual(Curriculum.next(units, game: g)?.id, nodes[recordIndex + 1].id)
    }

    func testChestTipsAreStableAndInRange() {
        let t = Curriculum.chestTips("chest-basics")
        XCTAssertEqual(t, Curriculum.chestTips("chest-basics"))
        for id in ["chest-basics", "chest-sours-0", "chest-builds-1", "x"] {
            XCTAssertTrue((15...30).contains(Curriculum.chestTips(id)))
        }
    }

    func testBossStars() {
        XCTAssertEqual(Boss.target(level: 1), 4)
        XCTAssertEqual(Boss.stars(served: 3, walkouts: 0, level: 1), 0)
        XCTAssertEqual(Boss.stars(served: 4, walkouts: 2, level: 1), 1)
        XCTAssertEqual(Boss.stars(served: 4, walkouts: 1, level: 1), 2)
        XCTAssertEqual(Boss.stars(served: 6, walkouts: 0, level: 1), 3)
    }

    // MARK: Lessons

    func testLessonItemsForADrink() {
        var rng = SeededGenerator(seed: 7)
        let margarita = SeedData.recipes.first { $0.name == "Margarita" }!
        let items = LessonBuilder.items(for: .lesson(margarita.id), pool: SeedData.recipes, using: &rng)
        XCTAssertGreaterThanOrEqual(items.count, 5)
        XCTAssertTrue(items.allSatisfy { $0.recipeID == margarita.id })
        guard case .build(let b, _) = items[items.count - 2], case .order(let o, _) = items.last! else {
            return XCTFail("lesson should end with build then order")
        }
        XCTAssertTrue(b.answers.isSubset(of: Set(b.options)))
        XCTAssertGreaterThan(b.options.count, b.answers.count)
        let ownNames = Set(margarita.ingredients.map(\.name))
        XCTAssertTrue(b.options.filter { !b.answers.contains($0) }.allSatisfy { !ownNames.contains($0) })
        XCTAssertNotEqual(o.shuffled, o.steps)
        XCTAssertEqual(Set(o.shuffled), Set(o.steps))
        XCTAssertTrue(items.last!.isCorrect(order: o.steps))
        XCTAssertFalse(items.last!.isCorrect(order: o.shuffled))
        XCTAssertTrue(items[items.count - 2].isCorrect(selection: b.answers))
        XCTAssertFalse(items[items.count - 2].isCorrect(selection: Set(b.options)))
    }

    func testEveryNodeKindProducesALesson() {
        var rng = SeededGenerator(seed: 3)
        for node in Curriculum.units(for: SeedData.recipes).flatMap(\.nodes) where node.isLessonLike {
            let items = LessonBuilder.items(for: node.kind, pool: SeedData.recipes, using: &rng)
            XCTAssertGreaterThanOrEqual(items.count, 4, node.title)
            for case .choice(let q) in items {
                XCTAssertTrue(q.options.contains(q.answer), q.prompt)
                XCTAssertEqual(Set(q.options).count, q.options.count, q.prompt)
            }
        }
    }

    func testScoring() {
        let perfect = LessonResult(total: 7, mistakes: 0, maxCombo: 7, seconds: 60)
        XCTAssertEqual(LessonScoring.stars(perfect), 3)
        XCTAssertEqual(LessonScoring.xp(perfect), 15 + 5 + 2)
        XCTAssertEqual(LessonScoring.tips(perfect), 10)
        let ok = LessonResult(total: 7, mistakes: 1, maxCombo: 4, seconds: 60)
        XCTAssertEqual(LessonScoring.stars(ok), 2)
        XCTAssertEqual(LessonScoring.xp(ok), 16)
        let rough = LessonResult(total: 7, mistakes: 4, maxCombo: 2, seconds: 60)
        XCTAssertEqual(LessonScoring.stars(rough), 1)
        XCTAssertEqual(rough.accuracy, 7.0 / 11.0, accuracy: 0.001)
    }

    // MARK: Quests, achievements, league

    func testDailyQuestsAreDeterministicPerDay() {
        let a = Quests.today("2026-12-04", goal: 20)
        XCTAssertEqual(a.count, 3)
        XCTAssertEqual(a.first?.target, 30)
        XCTAssertEqual(a.map(\.id), Quests.today("2026-12-04", goal: 20).map(\.id))
        XCTAssertEqual(Set(a.map(\.id)).count, 3)
        var day = DayStats()
        day.lessons = 5
        let lessons = Quests.pool.first { $0.id == "lessons2" }!
        XCTAssertEqual(Quests.progress(lessons, day: day, xpToday: 0), 2)
        XCTAssertTrue(Quests.isComplete(lessons, day: day, xpToday: 0))
        XCTAssertFalse(Quests.isComplete(a[0], day: day, xpToday: 29))
        XCTAssertTrue(Quests.isComplete(a[0], day: day, xpToday: 30))
    }

    func testAchievements() {
        var c = AchievementContext()
        XCTAssertTrue(Achievements.earned(c).isEmpty)
        c.lessons = 1; c.streak = 7; c.onTeam = true; c.totalRecipes = 3; c.mastered = 3
        XCTAssertEqual(Achievements.earned(c), ["first-pour", "streak-7", "team", "spec-master"])
        XCTAssertEqual(Set(Achievements.all.map(\.id)).count, Achievements.all.count)
        XCTAssertTrue(Achievements.earned(AchievementContext(lessons: 1, perfects: 10, streak: 30, mastered: 0, totalRecipes: 0, bestShake: 90,
                                                             bestRush: 300, specEdits: 1, onTeam: true, level: 5, podiums: 1, unitsDone: 1))
            .isSubset(of: Set(Achievements.all.map(\.id))))
    }

    func testLeagueStandings() throws {
        let json = """
        [{"id":"11111111-1111-1111-1111-111111111111","display_name":"Sam","avatar_emoji":"🦊","avatar_color":"#1565C0","role":"bartender","weekly_xp":80,"xp_week":"2026-11-30","streak":3},
         {"id":"22222222-2222-2222-2222-222222222222","display_name":"Ana","avatar_emoji":"🍋","avatar_color":"#2E7D32","role":"bartender","weekly_xp":500,"xp_week":"2026-11-23"},
         {"id":"33333333-3333-3333-3333-333333333333","display_name":"Me","avatar_emoji":"🍸","avatar_color":"#D9468F","role":"manager"}]
        """
        let members = try JSONCoding.decoder.decode([Member].self, from: Data(json.utf8))
        let me = UUID(uuidString: "33333333-3333-3333-3333-333333333333")
        let s = League.standings(members: members, me: me, myName: "Me", myEmoji: "🍸", myColor: "#D9468F",
                                 myWeeklyXP: 60, myStreak: 2, week: "2026-11-30")
        XCTAssertEqual(s.map(\.name), ["Sam", "Me", "Ana"], "last week's XP doesn't count")
        XCTAssertEqual(s.map(\.xp), [80, 60, 0])
        XCTAssertEqual(s.filter(\.isMe).count, 1)
    }

    func testLeagueRolloverPaysAndPromotes() {
        var g = GameState()
        g.tips = 0
        g.league = LeagueSnapshot(week: "2026-11-23", rank: 1, entrants: 4, xp: 120)
        XCTAssertNil(League.rollover(&g, currentWeek: "2026-11-23"))
        let r = League.rollover(&g, currentWeek: "2026-11-30")
        XCTAssertEqual(r?.tips, 50)
        XCTAssertEqual(g.tips, 50)
        XCTAssertEqual(g.leagueTier, 1)
        XCTAssertEqual(g.leaguePodiums, 1)
        XCTAssertEqual(g.league?.week, "2026-11-30")

        g.league = LeagueSnapshot(week: "2026-11-30", rank: 3, entrants: 3, xp: 0)
        League.rollover(&g, currentWeek: "2026-12-07")
        XCTAssertEqual(g.leagueTier, 0, "a week with no XP drops a tier")
        XCTAssertEqual(League.reward(rank: 1, entrants: 1, xp: 100), 0, "no prize for a league of one")
    }
}

final class GameStateDecodingTests: XCTestCase {
    func testMissingFieldsFallBackToDefaults() throws {
        let json = #"{"tips": 77, "xpByDay": {"2026-12-04": 12}, "someFutureField": true}"#
        let g = try JSONDecoder().decode(GameState.self, from: Data(json.utf8))
        XCTAssertEqual(g.tips, 77)
        XCTAssertEqual(g.xpByDay["2026-12-04"], 12)
        XCTAssertEqual(g.hearts, Hearts.capacity)
        XCTAssertEqual(g.dailyGoal, 20)
        let back = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(g))
        XCTAssertEqual(back, g)
    }
}
