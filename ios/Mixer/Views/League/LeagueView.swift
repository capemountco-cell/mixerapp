import SwiftUI

/// Weekly team league, badges and personal stats.
struct LeagueView: View {
    @EnvironmentObject private var store: AppStore
    @Binding var tab: AppTab
    @State private var showGoalPicker = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    tierHeader
                    leaderboard
                    QuestsCard()
                    statsGrid
                    badges
                    goalRow
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
            .navigationTitle("League")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { GameStatusBar() } }
            .refreshable { await store.sync() }
            .sheet(isPresented: $showGoalPicker) { GoalPickerView() }
            .onAppear {
                store.refreshGame()
                store.updateLeagueSnapshot()
            }
        }
    }

    // MARK: Tier

    private var tierHeader: some View {
        let tier = store.game.leagueTier
        return VStack(spacing: 12) {
            HStack(spacing: 10) {
                ForEach(League.tiers.indices, id: \.self) { i in
                    Image(systemName: i <= tier ? "shield.fill" : "shield")
                        .font(.system(size: i == tier ? 44 : 26, weight: .bold))
                        .foregroundStyle(i <= tier ? Color(hex: League.tierColors[i]) : GameColor.locked)
                        .frame(maxWidth: .infinity)
                }
            }
            Text("\(League.tiers[tier]) League").font(.title.weight(.heavy))
            Text(daysLeft).font(.subheadline).foregroundStyle(.secondary)
            Text("Top 3 on your team win tips and move up a league. A week with no XP drops you a league.")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private var daysLeft: String {
        let end = DayKey.addDays(7, to: DayKey.weekStart(Date()))
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: end).day ?? 0
        return days <= 1 ? "Ends tonight" : "\(days) days left this week"
    }

    // MARK: Leaderboard

    private var leaderboard: some View {
        let entries = store.leagueStandings
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(entries.enumerated()), id: \.element.id) { i, e in
                HStack(spacing: 12) {
                    rankBadge(i + 1)
                    AvatarView(emoji: e.emoji, colorHex: e.colorHex, size: 42)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.isMe ? "\(e.name) (you)" : e.name).font(.headline).lineLimit(1)
                        if e.streak > 0 {
                            Label("\(e.streak) day streak", systemImage: "flame.fill").font(.caption).foregroundStyle(GameColor.flame)
                        }
                    }
                    Spacer()
                    Text("\(e.xp) XP").font(.subheadline.weight(.heavy)).monospacedDigit()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(e.isMe ? Theme.accent.opacity(0.1) : Color.clear)
                if i == 2 && entries.count > 3 {
                    HStack {
                        Rectangle().fill(GameColor.correct).frame(height: 2)
                        Label("Promotion zone", systemImage: "arrow.up").font(.caption2.weight(.heavy)).foregroundStyle(GameColor.correct)
                        Rectangle().fill(GameColor.correct).frame(height: 2)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                } else if i < entries.count - 1 {
                    Divider().padding(.leading, 70)
                }
            }
            if store.session == nil {
                VStack(alignment: .leading, spacing: 10) {
                    Text("A league of one is lonely").font(.headline)
                    Text("Start or join your bar's team and everyone's weekly XP lands here. You'll get a ping when someone passes you.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Button("Set up your team") { tab = .team }.buttonStyle(ChunkyButtonStyle())
                }
                .padding(14)
            }
        }
        .card()
    }

    private func rankBadge(_ rank: Int) -> some View {
        Group {
            if rank <= 3 {
                Image(systemName: "medal.fill").font(.title2)
                    .foregroundStyle([GameColor.tips, Color(hex: "#9EA7B3"), Color(hex: "#B87333")][rank - 1])
            } else {
                Text("\(rank)").font(.headline.weight(.heavy)).foregroundStyle(.secondary)
            }
        }
        .frame(width: 30)
    }

    // MARK: Stats

    private var statsGrid: some View {
        let p = store.progress
        return VStack(alignment: .leading, spacing: 12) {
            Text("Your stats").font(.title3.weight(.heavy))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                stat("flame.fill", GameColor.flame, "\(store.streak)", "Day streak")
                stat("bolt.fill", GameColor.tips, "\(p.xp)", "Total XP")
                stat("star.circle.fill", Theme.purple, "Lv \(p.level)", p.levelTitle)
                stat("crown.fill", GameColor.tips, "\(p.mastered(in: store.recipes))/\(store.recipes.count)", "Specs mastered")
                stat("scope", GameColor.correct, "\(Int(p.accuracy * 100))%", "Accuracy")
                stat("figure.cooldown", Color(hex: "#1565C0"), "\(p.bestShakeScore)", "Best shake")
                stat("dollarsign.circle.fill", Color(hex: "#2E7D32"), "$\(p.bestRushScore)", "Best Rush Hour")
                stat("checkmark.seal.fill", Theme.accent, "\(store.game.lessonsCompleted)", "Lessons done")
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("This week").font(.headline)
                WeekStrip(history: store.game.history(days: 7, now: Date()), frozen: store.game.frozenDays)
                Text("\(store.weeklyXP) XP this week").font(.caption).foregroundStyle(.secondary)
            }
            .padding(14)
            .card()
        }
    }

    private func stat(_ symbol: String, _ color: Color, _ value: String, _ label: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.title3).foregroundStyle(color).frame(width: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text(value).font(.headline.weight(.heavy)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                Text(label).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .card()
    }

    // MARK: Badges

    private var badges: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Badges").font(.title3.weight(.heavy))
                Spacer()
                Text("\(store.game.achievements.count)/\(Achievements.all.count)").font(.subheadline.weight(.bold)).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 16) {
                ForEach(Achievements.all) { a in
                    let earned = store.game.achievements[a.id] != nil
                    VStack(spacing: 6) {
                        Image(systemName: a.symbol).font(.title2.weight(.bold))
                            .foregroundStyle(earned ? .white : GameColor.lockedDark)
                            .frame(width: 62, height: 62)
                            .background(
                                ZStack {
                                    Circle().fill(earned ? Color(hex: a.colorHex).blend(with: .black, amount: 0.25) : GameColor.lockedDark.opacity(0.5)).offset(y: 4)
                                    Circle().fill(earned ? Color(hex: a.colorHex) : GameColor.locked.opacity(0.6))
                                }
                            )
                        Text(a.title).font(.caption.weight(.bold)).lineLimit(1)
                        Text(a.detail).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(2)
                    }
                    .opacity(earned ? 1 : 0.75)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(a.title), \(earned ? "earned" : "not earned yet"). \(a.detail)")
                }
            }
        }
    }

    private var goalRow: some View {
        Button { showGoalPicker = true } label: {
            HStack {
                Image(systemName: "target").foregroundStyle(Theme.accent)
                Text("Daily goal")
                Spacer()
                Text("\(store.game.dailyGoal) XP").foregroundStyle(.secondary)
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .padding(16)
            .card()
        }
        .buttonStyle(.plain)
    }
}
