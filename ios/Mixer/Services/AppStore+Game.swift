import Foundation

/// A celebration or heads-up shown as a banner at the top of the app.
struct GameToast: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var detail: String
    var symbol: String
    var colorHex: String
}

struct LessonReward: Hashable {
    var xp: Int
    var tips: Int
    var stars: Int
    var previousStars: Int
    var goalHit: Bool
}

/// Everything that turns practice into progress: XP, hearts, streaks, the path, quests, badges and the league.
extension AppStore {
    var game: GameState { state.game }
    var units: [PathUnit] { Curriculum.units(for: state.recipes) }
    var nodeStatuses: [String: NodeStatus] { Curriculum.statuses(units, game: state.game) }
    var nextNode: PathNode? { Curriculum.next(units, game: state.game) }
    var streak: Int { Streak.current(state.game, now: Date()) }
    var streakDoneToday: Bool { Streak.doneToday(state.game, now: Date()) }
    var xpToday: Int { state.game.xp(on: Date()) }
    var weeklyXP: Int { state.game.weeklyXP(now: Date()) }
    var currentWeek: String { DayKey.weekKey(Date()) }
    var todaysQuests: [Quest] { Quests.today(DayKey.key(Date()), goal: state.game.dailyGoal) }
    var dayStats: DayStats {
        let k = DayKey.key(Date())
        return state.game.day.day == k ? state.game.day : DayStats(day: k)
    }
    var unclaimedQuests: Int {
        todaysQuests.filter { Quests.isComplete($0, day: dayStats, xpToday: xpToday) && !dayStats.claimed.contains($0.id) }.count
    }

    func hearts(at now: Date = Date()) -> Int { Hearts.current(state.game, now: now) }

    func node(_ id: String) -> PathNode? { units.flatMap(\.nodes).first { $0.id == id } }

    func toast(_ title: String, _ detail: String, _ symbol: String, _ colorHex: String) {
        toasts.append(GameToast(title: title, detail: detail, symbol: symbol, colorHex: colorHex))
    }

    /// Runs on launch and whenever the app comes forward: refill hearts, spend freezes, settle last week's league.
    func refreshGame() {
        let now = Date()
        var froze = 0
        var payout: (rank: Int, tips: Int)?
        update { s in
            Hearts.regen(&s.game, now: now)
            s.game.rollDay(now)
            froze = Streak.applyFreezes(&s.game, now: now)
            payout = League.rollover(&s.game, currentWeek: DayKey.weekKey(now))
            if s.game.league == nil { s.game.league = LeagueSnapshot(week: DayKey.weekKey(now), rank: 1, entrants: 1, xp: 0) }
            s.progress.streakDays = Streak.current(s.game, now: now)
        }
        if froze > 0 { toast("Streak saved", "A streak freeze covered \(froze) missed day\(froze == 1 ? "" : "s").", "snowflake", "#3A7BD5") }
        if let payout, payout.tips > 0 {
            toast("League payout", "You finished #\(payout.rank) last week: +\(payout.tips) tips", "trophy.fill", "#E8A317")
        }
        checkAchievements()
        rescheduleReminder()
    }

    // MARK: XP

    /// The single place XP is earned. Updates the daily goal, streak, level, badges and league.
    @discardableResult
    func award(xp: Int, tips: Int = 0) -> Bool {
        let now = Date()
        let xp = max(0, xp)
        let beforeLevel = state.progress.level
        let wasDone = Streak.doneToday(state.game, now: now)
        var goalHit = false
        update { s in
            s.game.rollDay(now)
            let k = DayKey.key(now)
            let before = s.game.xpByDay[k] ?? 0
            s.game.xpByDay[k] = before + xp
            s.progress.xp += xp
            s.game.tips += tips
            if before < s.game.dailyGoal && before + xp >= s.game.dailyGoal && s.game.goalRewardDay != k {
                s.game.goalRewardDay = k
                s.game.tips += DailyGoal.reward
                goalHit = true
            }
            s.progress.streakDays = Streak.current(s.game, now: now)
            s.progress.lastStudyDay = now
        }
        if !wasDone && xp > 0 {
            toast("\(streak) day streak!", streak == 1 ? "Streak started. Come back tomorrow to keep it lit." : "Come back tomorrow to keep it going.",
                  "flame.fill", "#F57C00")
        }
        if goalHit { toast("Daily goal reached", "+\(DailyGoal.reward) tips", "target", "#1E9E8A") }
        if state.progress.level > beforeLevel {
            toast("Level \(state.progress.level)!", "You're now a \(state.progress.levelTitle).", "star.circle.fill", "#8E3FE0")
        }
        checkAchievements()
        updateLeagueSnapshot()
        scheduleProgressReport()
        rescheduleReminder()
        return goalHit
    }

    // MARK: Hearts and shop

    func loseHeart() {
        update { s in Hearts.lose(&s.game, now: Date()) }
    }

    @discardableResult
    func buyHeartRefill() -> Bool {
        guard state.game.tips >= Hearts.refillCost, hearts() < Hearts.capacity else { return false }
        update { s in
            s.game.tips -= Hearts.refillCost
            Hearts.gain(&s.game, Hearts.capacity, now: Date())
        }
        return true
    }

    @discardableResult
    func buyStreakFreeze() -> Bool {
        guard state.game.tips >= Streak.freezeCost, state.game.streakFreezes < Streak.maxFreezes else { return false }
        update { s in
            s.game.tips -= Streak.freezeCost
            s.game.streakFreezes += 1
        }
        return true
    }

    func setDailyGoal(_ xp: Int) {
        update { s in
            s.game.dailyGoal = xp
            s.game.goalChosen = true
        }
    }

    // MARK: Path

    func completeLesson(node: PathNode?, result: LessonResult) -> LessonReward {
        let stars = LessonScoring.stars(result)
        let prev = node.map { state.game.stars($0.id) } ?? 0
        let replay = prev > 0
        let xp = LessonScoring.xp(result, base: replay ? 8 : (node?.xpReward ?? 10))
        let tips = replay ? 0 : LessonScoring.tips(result)
        update { s in
            s.game.rollDay(Date())
            if let node { s.game.nodeStars[node.id] = max(prev, stars) }
            s.game.lessonsCompleted += 1
            s.game.day.lessons += 1
            if result.perfect {
                s.game.perfectLessons += 1
                s.game.day.perfects += 1
            }
            s.game.day.bestCombo = max(s.game.day.bestCombo, result.maxCombo)
        }
        let goalHit = award(xp: xp, tips: tips)
        return LessonReward(xp: xp, tips: tips, stars: stars, previousStars: prev, goalHit: goalHit)
    }

    /// Marks real-world skill steps on the path as done (shake lesson, filmed shake, watching a build).
    func completeSkill(_ skill: Skill, recipeID: UUID? = nil, stars: Int = 3) {
        let ids: Set<String>
        switch skill {
        case .shakeLesson: ids = ["skill-shake-lesson"]
        case .shakeRecord: ids = ["skill-shake-record"]
        case .buildGuide: ids = recipeID.map { ["build-\($0.uuidString)"] } ?? []
        }
        let nodes = units.flatMap(\.nodes).filter { ids.contains($0.id) }
        guard !nodes.isEmpty else { return }
        var xp = 0
        update { s in
            for n in nodes {
                let prev = s.game.stars(n.id)
                if prev == 0 { xp += n.xpReward }
                s.game.nodeStars[n.id] = max(prev, stars)
            }
        }
        if xp > 0 {
            toast("Path step complete", nodes[0].title, "checkmark.seal.fill", "#1E9E8A")
            award(xp: xp, tips: 5)
        }
    }

    func openChest(_ node: PathNode) -> Int {
        guard !state.game.chestsOpened.contains(node.id) else { return 0 }
        let tips = Curriculum.chestTips(node.id)
        update { s in
            s.game.chestsOpened.insert(node.id)
            s.game.tips += tips
        }
        checkAchievements()
        return tips
    }

    // MARK: Practice that feeds the game

    /// End of a Spec Drill (practice mode): XP plus one heart back.
    func finishDrill(correct: Int, total: Int, maxCombo: Int) -> Int {
        let xp = min(25, 5 + correct * 2)
        let hadAll = hearts() >= Hearts.capacity
        update { s in
            s.game.rollDay(Date())
            s.game.day.drills += 1
            s.game.day.bestCombo = max(s.game.day.bestCombo, maxCombo)
            Hearts.gain(&s.game, 1, now: Date())
        }
        if !hadAll { toast("+1 heart", "Practice earns hearts back.", "heart.fill", "#E53935") }
        award(xp: xp)
        return xp
    }

    /// Records a Rush Hour shift. Returns the boss stars earned (0 if this wasn't a path boss or it wasn't passed).
    @discardableResult
    func recordRush(score: Int, served: Int, walkouts: Int, boss: PathNode?) -> Int {
        var xp = max(3, min(30, score / 10))
        var tips = 0
        var stars = 0
        update { s in
            s.game.rollDay(Date())
            s.progress.bestRushScore = max(s.progress.bestRushScore, score)
            s.game.day.rushPlayed += 1
        }
        if let boss, case .boss(let level, _) = boss.kind {
            stars = Boss.stars(served: served, walkouts: walkouts, level: level)
            let prev = state.game.stars(boss.id)
            if stars > 0 {
                update { s in s.game.nodeStars[boss.id] = max(prev, stars) }
                if prev == 0 {
                    xp += boss.xpReward
                    tips += 20
                    toast("Unit complete!", "You beat \(boss.title).", "flame.fill", "#F57C00")
                }
            }
        }
        award(xp: xp, tips: tips)
        return stars
    }

    func recordShake(_ report: ShakeReport) {
        update { s in
            s.game.rollDay(Date())
            s.progress.bestShakeScore = max(s.progress.bestShakeScore, report.score)
            s.game.day.bestShake = max(s.game.day.bestShake, report.score)
            s.shakeHistory.insert(ShakeAttempt(date: Date(), score: report.score, source: report.metrics.source, headline: report.headline), at: 0)
            s.shakeHistory = Array(s.shakeHistory.prefix(50))
        }
        award(xp: max(2, min(20, report.score / 5)))
        if report.score >= 60 { completeSkill(.shakeRecord, stars: report.score >= 85 ? 3 : report.score >= 72 ? 2 : 1) }
    }

    func recordBuildWatched(_ recipeID: UUID) {
        let key = recipeID.uuidString
        let fresh = !state.game.buildsToday.contains(key) && state.game.buildsToday.count < 5
        update { s in
            s.game.rollDay(Date())
            s.game.day.builds += 1
            if fresh { s.game.buildsToday.append(key) }
        }
        if fresh { award(xp: 5) }
        completeSkill(.buildGuide, recipeID: recipeID)
    }

    func recordShakeAlong() {
        completeSkill(.shakeLesson)
    }

    func recordPrepDone() {
        let k = "prep-\(DayKey.key(Date()))"
        guard !state.game.buildsToday.contains(k) else { return }
        update { s in s.game.buildsToday.append(k) }
        toast("Prep's done", "The bar is ready for service.", "checklist.checked", "#1E9E8A")
        award(xp: 10, tips: 5)
    }

    func recordSpecEdit() {
        update { s in s.game.specEdits += 1 }
        award(xp: 10)
    }

    func recordCoachSession(seconds: TimeInterval) {
        guard seconds >= 60 else { return }
        award(xp: min(20, Int(seconds / 30)))
    }

    // MARK: Quests

    func claimQuest(_ q: Quest) {
        let day = dayStats
        guard Quests.isComplete(q, day: day, xpToday: xpToday), !day.claimed.contains(q.id) else { return }
        update { s in
            s.game.rollDay(Date())
            s.game.day.claimed.insert(q.id)
            s.game.tips += q.reward
        }
    }

    // MARK: Badges

    func checkAchievements() {
        let g = state.game
        let unitsDone = units.filter { u in u.nodes.allSatisfy { !$0.blocking || Curriculum.isDone($0, game: g) } }.count
        let ctx = AchievementContext(lessons: g.lessonsCompleted, perfects: g.perfectLessons, streak: streak,
                                     mastered: state.progress.mastered(in: state.recipes), totalRecipes: state.recipes.count,
                                     bestShake: state.progress.bestShakeScore, bestRush: state.progress.bestRushScore,
                                     specEdits: g.specEdits, onTeam: state.session != nil, level: state.progress.level,
                                     podiums: g.leaguePodiums, unitsDone: unitsDone)
        let new = Achievements.earned(ctx).subtracting(g.achievements.keys)
        guard !new.isEmpty else { return }
        update { s in
            for id in new { s.game.achievements[id] = Date() }
            s.game.tips += Achievements.reward * new.count
        }
        for a in Achievements.all where new.contains(a.id) {
            toast("Badge: \(a.title)", "\(a.detail) · +\(Achievements.reward) tips", a.symbol, a.colorHex)
        }
    }

    // MARK: League

    var leagueStandings: [LeagueEntry] {
        League.standings(members: state.members, me: state.session?.member.id, myName: state.profileName,
                         myEmoji: state.profileEmoji, myColor: state.profileColor,
                         myWeeklyXP: weeklyXP, myStreak: streak, week: currentWeek)
    }

    func updateLeagueSnapshot() {
        let s = leagueStandings
        guard let i = s.firstIndex(where: \.isMe) else { return }
        let snap = LeagueSnapshot(week: currentWeek, rank: i + 1, entrants: s.count, xp: weeklyXP)
        if state.game.league != snap { update { $0.game.league = snap } }
    }

    /// Teammates currently ahead of me this week.
    func leagueAhead() -> Set<UUID> {
        let s = leagueStandings
        guard let mine = s.first(where: \.isMe) else { return [] }
        return Set(s.filter { !$0.isMe && $0.xp > mine.xp }.map(\.id))
    }

    func notifyLeaguePasses(since before: Set<UUID>) {
        guard state.session != nil else { return }
        let passed = leagueAhead().subtracting(before)
        for e in leagueStandings where passed.contains(e.id) {
            Notifier.postLeaguePass(name: e.name, emoji: e.emoji, theirXP: e.xp, myXP: weeklyXP)
        }
    }

    func scheduleProgressReport() {
        guard state.session != nil else { return }
        progressTask?.cancel()
        progressTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            await self?.reportProgress()
        }
    }

    func reportProgress() async {
        guard let token = state.session?.token else { return }
        _ = try? await client.rpcData("mixer_report_progress", [
            "p_token": token, "p_total_xp": state.progress.xp, "p_weekly_xp": weeklyXP, "p_week": currentWeek,
            "p_streak": streak, "p_level_title": state.progress.levelTitle,
        ])
    }

    func rescheduleReminder() {
        Notifier.scheduleStreakReminder(streak: streak, doneToday: streakDoneToday, goal: state.game.dailyGoal)
    }
}
