import SwiftUI

// MARK: - Palette for game feedback

enum GameColor {
    static let correct = Color(hex: "#2BB673")
    static let correctDark = Color(hex: "#1E8A55")
    static let wrong = Color(hex: "#E5484D")
    static let wrongDark = Color(hex: "#B5363A")
    static let flame = Color(hex: "#F57C00")
    static let heart = Color(hex: "#E53935")
    static let tips = Color(hex: "#E8A317")
    static let locked = Color(hex: "#C9C3CF")
    static let lockedDark = Color(hex: "#A59FAC")
}

/// A thick "pressable" button with a darker base, used for path nodes and lesson actions.
struct ChunkyButtonStyle: ButtonStyle {
    var color: Color = Theme.accent
    var shadow: Color? = nil
    var foreground: Color = .white
    var depth: CGFloat = 5
    var cornerRadius: CGFloat = 16

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .font(.headline.weight(.heavy))
            .textCase(.uppercase)
            .kerning(0.6)
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(shadow ?? color.blend(with: .black, amount: 0.25))
                        .offset(y: depth)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(color)
                        .offset(y: pressed ? depth - 1 : 0)
                }
            )
            .offset(y: pressed ? depth - 1 : 0)
            .padding(.bottom, depth)
            .animation(.spring(duration: 0.12), value: pressed)
    }
}

// MARK: - Status bar (streak, tips, hearts)

struct GameStatusBar: View {
    @EnvironmentObject private var store: AppStore
    @State private var sheet: GameSheet?

    enum GameSheet: String, Identifiable {
        case streak, shop, hearts
        var id: String { rawValue }
    }

    var body: some View {
        HStack(spacing: 14) {
            Button { sheet = .streak } label: {
                Label {
                    Text("\(store.streak)").font(.headline.weight(.heavy)).monospacedDigit()
                } icon: {
                    Image(systemName: "flame.fill").foregroundStyle(store.streakDoneToday ? GameColor.flame : GameColor.locked)
                }
            }
            .accessibilityLabel("\(store.streak) day streak")
            Button { sheet = .shop } label: {
                Label {
                    Text("\(store.game.tips)").font(.headline.weight(.heavy)).monospacedDigit()
                } icon: {
                    Image(systemName: "dollarsign.circle.fill").foregroundStyle(GameColor.tips)
                }
            }
            .accessibilityLabel("\(store.game.tips) tips")
            TimelineView(.periodic(from: .now, by: 30)) { ctx in
                Button { sheet = .hearts } label: {
                    Label {
                        Text("\(store.hearts(at: ctx.date))").font(.headline.weight(.heavy)).monospacedDigit()
                    } icon: {
                        Image(systemName: "heart.fill").foregroundStyle(GameColor.heart)
                    }
                }
                .accessibilityLabel("\(store.hearts(at: ctx.date)) hearts")
            }
        }
        .labelStyle(.titleAndIcon)
        .buttonStyle(.plain)
        .sheet(item: $sheet) { s in
            switch s {
            case .streak: StreakSheet().presentationDetents([.medium, .large])
            case .shop: ShopSheet().presentationDetents([.medium, .large])
            case .hearts: HeartsSheet().presentationDetents([.medium])
            }
        }
    }
}

struct StreakSheet: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "flame.fill").font(.system(size: 64)).foregroundStyle(store.streakDoneToday ? GameColor.flame : GameColor.locked)
                .padding(.top, 24)
            Text("\(store.streak) day streak").font(.largeTitle.weight(.heavy))
            Text(store.streakDoneToday ? "You've trained today. See you tomorrow." : "Do a lesson today to keep your streak going.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            WeekStrip(history: store.game.history(days: 7, now: Date()), frozen: store.game.frozenDays)
            HStack {
                Image(systemName: "snowflake").foregroundStyle(Color(hex: "#3A7BD5"))
                Text("Streak freezes: \(store.game.streakFreezes) of \(Streak.maxFreezes)")
                Spacer()
                Text("Missed days are covered automatically").font(.caption).foregroundStyle(.secondary)
            }
            .font(.subheadline)
            .padding(14)
            .card()
            Spacer()
        }
        .padding(.horizontal, 20)
    }
}

struct WeekStrip: View {
    let history: [(date: Date, xp: Int)]
    var frozen: Set<String> = []

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(history.enumerated()), id: \.offset) { item in
                let day = item.element
                let isFrozen = frozen.contains(DayKey.key(day.date))
                VStack(spacing: 6) {
                    Text(day.date.formatted(.dateTime.weekday(.narrow))).font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                    ZStack {
                        Circle().fill(day.xp > 0 ? GameColor.flame : isFrozen ? Color(hex: "#3A7BD5") : Color(.tertiarySystemFill))
                        Image(systemName: day.xp > 0 ? "flame.fill" : isFrozen ? "snowflake" : "circle.dotted")
                            .font(.caption.weight(.bold)).foregroundStyle(day.xp > 0 || isFrozen ? .white : .secondary)
                    }
                    .frame(width: 34, height: 34)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

struct ShopSheet: View {
    @EnvironmentObject private var store: AppStore
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Image(systemName: "dollarsign.circle.fill").font(.largeTitle).foregroundStyle(GameColor.tips)
                        VStack(alignment: .leading) {
                            Text("\(store.game.tips) tips").font(.title2.weight(.heavy))
                            Text("Earn tips from lessons, tip jars, quests, badges and the league.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Section("Spend") {
                    shopRow(title: "Refill hearts", detail: "Back to \(Hearts.capacity) hearts now", symbol: "heart.fill", color: GameColor.heart,
                            cost: Hearts.refillCost, enabled: store.hearts() < Hearts.capacity) {
                        message = store.buyHeartRefill() ? "Hearts refilled." : "Not enough tips yet."
                    }
                    shopRow(title: "Streak freeze", detail: "Covers one missed day. Hold up to \(Streak.maxFreezes).", symbol: "snowflake",
                            color: Color(hex: "#3A7BD5"), cost: Streak.freezeCost, enabled: store.game.streakFreezes < Streak.maxFreezes) {
                        message = store.buyStreakFreeze() ? "Streak freeze equipped." : "Not enough tips yet."
                    }
                }
                if let message { Section { Text(message).foregroundStyle(.secondary) } }
            }
            .navigationTitle("Tip jar")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func shopRow(title: String, detail: String, symbol: String, color: Color, cost: Int, enabled: Bool, buy: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.title2).foregroundStyle(color).frame(width: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: buy) {
                Label("\(cost)", systemImage: "dollarsign.circle.fill").font(.subheadline.weight(.bold))
                    .padding(.horizontal, 12).frame(minHeight: 36)
                    .background(Capsule().fill(enabled && store.game.tips >= cost ? GameColor.tips.opacity(0.2) : Color(.tertiarySystemFill)))
            }
            .buttonStyle(.plain)
            .disabled(!enabled || store.game.tips < cost)
        }
        .padding(.vertical, 4)
    }
}

struct HeartsSheet: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let hearts = store.hearts(at: ctx.date)
            VStack(spacing: 16) {
                HStack(spacing: 6) {
                    ForEach(0..<Hearts.capacity, id: \.self) { i in
                        Image(systemName: i < hearts ? "heart.fill" : "heart").font(.title).foregroundStyle(i < hearts ? GameColor.heart : GameColor.locked)
                    }
                }
                .padding(.top, 28)
                Text(hearts == Hearts.capacity ? "Full hearts" : "\(hearts) hearts").font(.title2.weight(.heavy))
                if let next = Hearts.nextHeartIn(store.game, now: ctx.date) {
                    Text("Next heart in \(Int(next) / 60):\(String(format: "%02d", Int(next) % 60))").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                Text("Path lessons cost a heart for each mistake. Practice (Spec Drill) earns one back, and they refill on their own every 30 minutes.")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button {
                    store.buyHeartRefill()
                } label: {
                    Text("Refill for \(Hearts.refillCost) tips")
                }
                .buttonStyle(ChunkyButtonStyle(color: GameColor.heart))
                .disabled(hearts == Hearts.capacity || store.game.tips < Hearts.refillCost)
                .opacity(hearts == Hearts.capacity || store.game.tips < Hearts.refillCost ? 0.5 : 1)
                Spacer()
            }
            .padding(.horizontal, 24)
        }
    }
}

// MARK: - Toasts

struct ToastOverlay: ViewModifier {
    @EnvironmentObject private var store: AppStore

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let t = store.toasts.first {
                HStack(spacing: 12) {
                    Image(systemName: t.symbol).font(.title3.weight(.bold)).foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(Color(hex: t.colorHex)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.title).font(.headline)
                        Text(t.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.regularMaterial))
                .shadow(color: .black.opacity(0.15), radius: 12, y: 6)
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .transition(.move(edge: .top).combined(with: .opacity))
                .id(t.id)
                .onTapGesture { dismiss(t) }
                .task(id: t.id) {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    try? await Task.sleep(nanoseconds: 2_600_000_000)
                    dismiss(t)
                }
            }
        }
        .animation(.spring(duration: 0.35), value: store.toasts.first?.id)
    }

    private func dismiss(_ t: GameToast) {
        store.toasts.removeAll { $0.id == t.id }
    }
}

extension View {
    func gameToasts() -> some View { modifier(ToastOverlay()) }
}

// MARK: - Confetti

struct ConfettiView: View {
    var colors: [Color] = [Theme.pink, Theme.purple, GameColor.tips, GameColor.correct, Color(hex: "#3A7BD5")]
    @State private var start = Date()

    private struct Piece {
        var x: Double, speed: Double, drift: Double, spin: Double, size: Double, color: Int, delay: Double
    }

    private let pieces: [Piece] = {
        var rng = SystemRandomNumberGenerator()
        return (0..<90).map { _ in
            Piece(x: .random(in: 0...1, using: &rng), speed: .random(in: 0.25...0.55, using: &rng), drift: .random(in: -0.12...0.12, using: &rng),
                  spin: .random(in: 2...9, using: &rng), size: .random(in: 6...12, using: &rng), color: .random(in: 0...4, using: &rng),
                  delay: .random(in: 0...0.6, using: &rng))
        }
    }()

    var body: some View {
        TimelineView(.animation) { ctx in
            Canvas { gc, size in
                let t = ctx.date.timeIntervalSince(start)
                for p in pieces {
                    let life = t - p.delay
                    guard life > 0 else { continue }
                    let y = -0.1 + life * p.speed
                    guard y < 1.1 else { continue }
                    let x = p.x + sin(life * 2 + p.spin) * p.drift
                    var g = gc
                    g.translateBy(x: x * size.width, y: y * size.height)
                    g.rotate(by: .radians(life * p.spin))
                    let rect = CGRect(x: -p.size / 2, y: -p.size / 4, width: p.size, height: p.size / 2)
                    g.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(colors[p.color % colors.count]))
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear { start = Date() }
        .accessibilityHidden(true)
    }
}

// MARK: - Daily goal and quests

struct DailyGoalRing: View {
    let xp: Int
    let goal: Int
    var size: CGFloat = 56

    var body: some View {
        let p = min(1, Double(xp) / Double(max(1, goal)))
        ZStack {
            Circle().stroke(Color(.tertiarySystemFill), lineWidth: size * 0.12)
            Circle().trim(from: 0, to: p)
                .stroke(p >= 1 ? AnyShapeStyle(GameColor.correct) : AnyShapeStyle(Theme.gradient),
                        style: StrokeStyle(lineWidth: size * 0.12, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if p >= 1 {
                Image(systemName: "checkmark").font(.system(size: size * 0.32, weight: .heavy)).foregroundStyle(GameColor.correct)
            } else {
                Text("\(xp)").font(.system(size: size * 0.28, weight: .heavy, design: .rounded)).monospacedDigit()
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel("\(xp) of \(goal) XP today")
    }
}

struct QuestsCard: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        let day = store.dayStats
        let xpToday = store.xpToday
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Daily quests").font(.title3.weight(.heavy))
                Spacer()
                Text(timeLeft).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            ForEach(store.todaysQuests) { q in
                let done = Quests.isComplete(q, day: day, xpToday: xpToday)
                let claimed = day.claimed.contains(q.id)
                HStack(spacing: 12) {
                    Image(systemName: q.symbol).font(.title3).foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(RoundedRectangle(cornerRadius: 12).fill(done ? GameColor.correct : Theme.accent))
                    VStack(alignment: .leading, spacing: 6) {
                        Text(q.title).font(.subheadline.weight(.bold))
                        ProgressView(value: Double(Quests.progress(q, day: day, xpToday: xpToday)), total: Double(q.target))
                            .tint(done ? GameColor.correct : GameColor.tips)
                    }
                    if claimed {
                        Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(GameColor.correct)
                    } else if done {
                        Button { store.claimQuest(q) } label: {
                            Label("+\(q.reward)", systemImage: "dollarsign.circle.fill").font(.caption.weight(.heavy))
                                .padding(.horizontal, 10).frame(minHeight: 36)
                                .background(Capsule().fill(GameColor.tips))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text("\(Quests.progress(q, day: day, xpToday: xpToday))/\(q.target)").font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(16)
        .card()
    }

    private var timeLeft: String {
        let end = Calendar.current.startOfDay(for: DayKey.addDays(1, to: Date()))
        let h = max(0, Int(end.timeIntervalSinceNow / 3600))
        return h > 0 ? "\(h)h left" : "Ends soon"
    }
}

struct GoalPickerView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var picked = 20

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Pick a daily goal").font(.largeTitle.weight(.heavy)).padding(.top, 28)
            Text("Hit it every day to build a streak. You can change it any time in League.").foregroundStyle(.secondary)
            ForEach(DailyGoal.options, id: \.xp) { o in
                Button { picked = o.xp } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(o.name).font(.headline)
                            Text(o.detail).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(o.xp) XP a day").font(.subheadline.weight(.bold))
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 16).fill(picked == o.xp ? Theme.accent.opacity(0.12) : Color(.secondarySystemBackground)))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(picked == o.xp ? Theme.accent : .clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Button("Let's go") {
                store.setDailyGoal(picked)
                dismiss()
            }
            .buttonStyle(ChunkyButtonStyle())
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 12)
        .onAppear { picked = store.game.dailyGoal }
        .interactiveDismissDisabled()
    }
}
