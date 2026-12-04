import XCTest
@testable import Mixer

@MainActor
final class GameStoreTests: XCTestCase {
    private func makeStore() -> (AppStore, URL) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("mixer-game-\(UUID().uuidString).json")
        return (AppStore(fileURL: url), url)
    }

    func testLessonAwardsXPStarsAndUnlocksNextNode() {
        let (store, url) = makeStore()
        defer { try? FileManager.default.removeItem(at: url) }
        let first = store.nextNode!
        XCTAssertEqual(first.id, "basics-glass")
        let tipsBefore = store.game.tips

        let reward = store.completeLesson(node: first, result: LessonResult(total: 8, mistakes: 0, maxCombo: 8, seconds: 70))
        XCTAssertEqual(reward.stars, 3)
        XCTAssertEqual(reward.xp, 15 + 5 + 2)
        XCTAssertEqual(store.xpToday, reward.xp)
        XCTAssertEqual(store.progress.xp, reward.xp)
        XCTAssertEqual(store.streak, 1)
        XCTAssertTrue(store.streakDoneToday)
        XCTAssertEqual(store.game.stars(first.id), 3)
        XCTAssertNotEqual(store.nextNode?.id, first.id)
        XCTAssertEqual(store.dayStats.lessons, 1)
        XCTAssertEqual(store.dayStats.perfects, 1)
        // Lesson tips + daily goal (default 20 XP) + "First Pour" badge.
        XCTAssertEqual(store.game.tips, tipsBefore + 10 + DailyGoal.reward + Achievements.reward)
        XCTAssertNotNil(store.game.achievements["first-pour"])

        // Replaying gives fewer XP and no tips, and never lowers stars.
        let replay = store.completeLesson(node: first, result: LessonResult(total: 8, mistakes: 3, maxCombo: 2, seconds: 90))
        XCTAssertEqual(replay.tips, 0)
        XCTAssertEqual(replay.previousStars, 3)
        XCTAssertEqual(store.game.stars(first.id), 3)
    }

    func testHeartsShopAndDrill() {
        let (store, url) = makeStore()
        defer { try? FileManager.default.removeItem(at: url) }
        for _ in 0..<5 { store.loseHeart() }
        XCTAssertEqual(store.hearts(), 0)
        XCTAssertFalse(store.buyHeartRefill(), "starting tips aren't enough")
        _ = store.finishDrill(correct: 4, total: 6, maxCombo: 3)
        XCTAssertEqual(store.hearts(), 1)
        store.update { $0.game.tips = 200 }
        XCTAssertTrue(store.buyHeartRefill())
        XCTAssertEqual(store.hearts(), Hearts.capacity)
        XCTAssertEqual(store.game.tips, 150)
        XCTAssertTrue(store.buyStreakFreeze())
        XCTAssertEqual(store.game.streakFreezes, 1)
    }

    func testSkillsChestsAndBoss() {
        let (store, url) = makeStore()
        defer { try? FileManager.default.removeItem(at: url) }
        store.recordShakeAlong()
        XCTAssertEqual(store.game.stars("skill-shake-lesson"), 3)

        let chest = store.node("chest-basics")!
        let tips = store.game.tips
        let gained = store.openChest(chest)
        XCTAssertEqual(gained, Curriculum.chestTips("chest-basics"))
        XCTAssertEqual(store.openChest(chest), 0, "a tip jar opens once")
        XCTAssertGreaterThanOrEqual(store.game.tips, tips + gained)

        let boss = store.units[1].nodes.last!
        XCTAssertEqual(store.recordRush(score: 120, served: 2, walkouts: 3, boss: boss), 0)
        XCTAssertEqual(store.game.stars(boss.id), 0)
        XCTAssertEqual(store.recordRush(score: 300, served: 10, walkouts: 0, boss: boss), 3)
        XCTAssertEqual(store.game.stars(boss.id), 3)
        XCTAssertEqual(store.dayStats.rushPlayed, 2)
        XCTAssertEqual(store.progress.bestRushScore, 300)
    }

    func testQuestClaimOnlyOnceWhenComplete() {
        let (store, url) = makeStore()
        defer { try? FileManager.default.removeItem(at: url) }
        let xpQuest = store.todaysQuests[0]
        store.claimQuest(xpQuest)
        XCTAssertFalse(store.dayStats.claimed.contains(xpQuest.id), "can't claim before it's done")
        store.award(xp: xpQuest.target)
        let tips = store.game.tips
        store.claimQuest(xpQuest)
        XCTAssertEqual(store.game.tips, tips + xpQuest.reward)
        store.claimQuest(xpQuest)
        XCTAssertEqual(store.game.tips, tips + xpQuest.reward)
    }

    func testGameStatePersists() {
        let (store, url) = makeStore()
        defer { try? FileManager.default.removeItem(at: url) }
        store.setDailyGoal(30)
        store.award(xp: 12)
        store.saveNow()
        let reloaded = AppStore(fileURL: url)
        XCTAssertEqual(reloaded.game.dailyGoal, 30)
        XCTAssertTrue(reloaded.game.goalChosen)
        XCTAssertEqual(reloaded.xpToday, 12)
    }
}
