import SwiftUI

/// The learning path: units of lessons built from the house specs, with skills, tip jars and Rush Hour bosses.
struct LearnView: View {
    @EnvironmentObject private var store: AppStore
    @State private var selected: PathNode?
    @State private var lesson: PathNode?
    @State private var route: Route?
    @State private var chest: PathNode?
    @State private var guidebook: PathUnit?
    @State private var showQuests = false
    @State private var showGoalPicker = false

    enum Route: Hashable {
        case shakeLesson, shakeRecord, build(UUID), boss(String)
    }

    var body: some View {
        let units = store.units
        let statuses = Curriculum.statuses(units, game: store.game)
        let next = Curriculum.next(units, game: store.game)
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                        goalCard
                            .padding(.horizontal, 20)
                            .padding(.bottom, 18)
                        ForEach(units) { unit in
                            Section {
                                unitPath(unit, statuses: statuses, next: next)
                                    .padding(.vertical, 22)
                            } header: {
                                UnitBanner(unit: unit, progress: progress(unit, statuses)) { guidebook = unit }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 6)
                                    .background(Color(.systemBackground).opacity(0.96))
                            }
                        }
                        finale.padding(.vertical, 30)
                    }
                    .padding(.bottom, 30)
                }
                .onAppear {
                    if let next { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { withAnimation { proxy.scrollTo(next.id, anchor: .center) } } }
                }
            }
            .navigationTitle("Learn")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text("Mixer").font(.system(.title2, design: .serif).weight(.heavy)).foregroundStyle(Theme.gradient)
                }
                ToolbarItem(placement: .topBarTrailing) { GameStatusBar() }
            }
            .navigationDestination(item: $route) { r in
                switch r {
                case .shakeLesson: ShakeLessonView()
                case .shakeRecord: ShakeRecordView()
                case .build(let id):
                    if let recipe = store.recipe(id) { BuildGuideView(recipe: recipe) } else { Text("This drink was removed from the menu.") }
                case .boss(let id): RushSetupView(boss: store.node(id))
                }
            }
            .sheet(item: $selected) { node in
                NodeCard(node: node, status: statuses[node.id] ?? .locked) { start(node) }
                    .presentationDetents([.height(330)])
                    .presentationDragIndicator(.visible)
            }
            .sheet(item: $guidebook) { unit in GuidebookView(unit: unit) }
            .sheet(isPresented: $showQuests) {
                ScrollView { QuestsCard().padding(20) }.presentationDetents([.medium])
            }
            .sheet(item: $chest) { node in ChestView(node: node).presentationDetents([.medium]) }
            .fullScreenCover(item: $lesson) { node in LessonView(node: node) }
            .sheet(isPresented: $showGoalPicker) { GoalPickerView() }
            .onAppear {
                store.refreshGame()
                if !store.game.goalChosen { showGoalPicker = true }
            }
        }
    }

    private func progress(_ unit: PathUnit, _ statuses: [String: NodeStatus]) -> Double {
        let done = unit.nodes.filter { statuses[$0.id] == .done }.count
        return Double(done) / Double(max(1, unit.nodes.count))
    }

    private func start(_ node: PathNode) {
        selected = nil
        switch node.kind {
        case .lesson, .review, .glassware, .garnishQuiz:
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { lesson = node }
        case .skill(.shakeLesson, _): route = .shakeLesson
        case .skill(.shakeRecord, _): route = .shakeRecord
        case .skill(.buildGuide, let id): if let id { route = .build(id) }
        case .boss: route = .boss(node.id)
        case .chest: DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { chest = node }
        }
    }

    // MARK: Top card

    private var goalCard: some View {
        HStack(spacing: 14) {
            DailyGoalRing(xp: store.xpToday, goal: store.game.dailyGoal, size: 58)
            VStack(alignment: .leading, spacing: 4) {
                Text(store.xpToday >= store.game.dailyGoal ? "Daily goal done" : "Daily goal").font(.headline)
                Text("\(store.xpToday) of \(store.game.dailyGoal) XP · Level \(store.progress.level) \(store.progress.levelTitle)")
                    .font(.caption).foregroundStyle(.secondary)
                ProgressView(value: XP.progressInLevel(store.progress.xp)).tint(Theme.accent)
            }
            Button { showQuests = true } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "scroll.fill").font(.title2).foregroundStyle(GameColor.tips)
                        .frame(width: 48, height: 48)
                        .background(Circle().fill(GameColor.tips.opacity(0.15)))
                    if store.unclaimedQuests > 0 {
                        Text("\(store.unclaimedQuests)").font(.caption2.weight(.heavy)).foregroundStyle(.white)
                            .frame(width: 20, height: 20).background(Circle().fill(GameColor.heart))
                    }
                }
            }
            .accessibilityLabel("Daily quests")
        }
        .padding(14)
        .card()
    }

    // MARK: Path

    private static let offsets: [CGFloat] = [0, 52, 80, 52, 0, -52, -80, -52]

    private func unitPath(_ unit: PathUnit, statuses: [String: NodeStatus], next: PathNode?) -> some View {
        VStack(spacing: 26) {
            ForEach(Array(unit.nodes.enumerated()), id: \.element.id) { i, node in
                PathNodeView(node: node, color: Color(hex: unit.colorHex), status: statuses[node.id] ?? .locked,
                             stars: store.game.stars(node.id), isNext: next?.id == node.id) {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    selected = node
                }
                .offset(x: Self.offsets[i % Self.offsets.count])
                .id(node.id)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var finale: some View {
        VStack(spacing: 10) {
            Image(systemName: "trophy.fill").font(.system(size: 48)).foregroundStyle(GameColor.tips)
            Text("Finish every unit to master the menu").font(.headline)
            Text("New house specs from your team add new lessons here.").font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Unit banner

struct UnitBanner: View {
    let unit: PathUnit
    let progress: Double
    let openGuide: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Unit \(unit.number)").font(.caption.weight(.heavy)).textCase(.uppercase).kerning(1).opacity(0.85)
                Text(unit.title).font(.title3.weight(.heavy))
                Text(unit.subtitle).font(.caption).opacity(0.9)
                ProgressView(value: progress).tint(.white).padding(.top, 2)
            }
            Spacer()
            Button(action: openGuide) {
                Image(systemName: "book.closed.fill").font(.title3)
                    .frame(width: 48, height: 48)
                    .background(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.5), lineWidth: 2))
            }
            .accessibilityLabel("Unit guidebook")
        }
        .foregroundStyle(.white)
        .padding(16)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(hex: unit.colorHex).blend(with: .black, amount: 0.25)).offset(y: 4)
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(hex: unit.colorHex))
            }
        )
        .padding(.bottom, 4)
    }
}

// MARK: - Node

struct PathNodeView: View {
    let node: PathNode
    let color: Color
    let status: NodeStatus
    let stars: Int
    let isNext: Bool
    let action: () -> Void
    @State private var pulse = false

    private var isChest: Bool { if case .chest = node.kind { return true }; return false }
    private var isBoss: Bool { if case .boss = node.kind { return true }; return false }
    private var size: CGFloat { isBoss ? 84 : 72 }

    var body: some View {
        VStack(spacing: 6) {
            if isNext {
                Text("Start")
                    .font(.subheadline.weight(.heavy)).textCase(.uppercase)
                    .foregroundStyle(color)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 12).fill(Color(.systemBackground))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(.systemGray4), lineWidth: 2))
                    )
                    .offset(y: pulse ? -3 : 3)
                    .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulse)
            }
            Button(action: action) {
                ZStack {
                    if isNext {
                        Circle().stroke(color.opacity(0.35), lineWidth: 6).frame(width: size + 18, height: size + 18)
                            .scaleEffect(pulse ? 1.08 : 0.96)
                            .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulse)
                    }
                    Image(systemName: symbol)
                        .font(.system(size: size * 0.38, weight: .heavy))
                        .foregroundStyle(status == .locked ? GameColor.lockedDark : .white)
                }
                .frame(width: size + 18, height: size + 18)
            }
            .buttonStyle(NodeButtonStyle(color: status == .locked ? GameColor.locked : (isChest && status == .done ? GameColor.tips : color),
                                         size: size))
            .accessibilityLabel("\(node.title), \(statusText)")
            if !isChest && status == .done {
                HStack(spacing: 2) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: "star.fill").font(.caption2).foregroundStyle(i < stars ? GameColor.tips : GameColor.locked)
                    }
                }
            } else if isBoss || node.isLessonLike {
                Text(node.title).font(.caption.weight(.bold)).foregroundStyle(status == .locked ? .tertiary : .secondary)
                    .lineLimit(1).frame(maxWidth: 130)
            }
        }
        .onAppear { if isNext { pulse = true } }
    }

    private var symbol: String {
        switch status {
        case .done: return isChest ? "gift" : (isBoss ? "crown.fill" : "checkmark")
        case .open: return node.symbol
        case .locked: return isChest ? "gift.fill" : (node.isLessonLike ? "lock.fill" : node.symbol)
        }
    }

    private var statusText: String {
        switch status {
        case .done: return "complete, \(stars) of 3 stars"
        case .open: return node.blocking ? "ready" : "optional, ready"
        case .locked: return "locked"
        }
    }
}

struct NodeButtonStyle: ButtonStyle {
    var color: Color
    var size: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .background(
                ZStack {
                    Ellipse().fill(color.blend(with: .black, amount: 0.28)).frame(width: size, height: size * 0.92).offset(y: 7)
                    Ellipse().fill(color).frame(width: size, height: size * 0.92).offset(y: pressed ? 5 : 0)
                    Ellipse().fill(.white.opacity(0.18)).frame(width: size * 0.6, height: size * 0.22).offset(y: (pressed ? 5 : 0) - size * 0.26)
                }
            )
            .offset(y: pressed ? 5 : 0)
            .animation(.spring(duration: 0.12), value: pressed)
    }
}

// MARK: - Node card

struct NodeCard: View {
    @EnvironmentObject private var store: AppStore
    let node: PathNode
    let status: NodeStatus
    let start: () -> Void
    @State private var showHearts = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: node.symbol).font(.title2.weight(.bold)).foregroundStyle(.white)
                    .frame(width: 56, height: 56)
                    .background(RoundedRectangle(cornerRadius: 16).fill(status == .locked ? GameColor.locked : Theme.accent))
                VStack(alignment: .leading, spacing: 3) {
                    Text(node.title).font(.title3.weight(.heavy))
                    Text(node.subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            HStack(spacing: 14) {
                if node.xpReward > 0 { Label("+\(node.xpReward) XP", systemImage: "bolt.fill").foregroundStyle(GameColor.tips) }
                if node.isLessonLike { Label("Costs a heart per mistake", systemImage: "heart.fill").foregroundStyle(GameColor.heart) }
                if !node.blocking { Label("Optional", systemImage: "star.leadinghalf.filled").foregroundStyle(.secondary) }
            }
            .font(.caption.weight(.bold))
            if status == .done && !isChest {
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: "star.fill").foregroundStyle(i < store.game.stars(node.id) ? GameColor.tips : GameColor.locked)
                    }
                    Text(store.game.stars(node.id) < 3 ? "Replay for more stars" : "Mastered").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            Button(action: primary) { Text(buttonTitle) }
                .buttonStyle(ChunkyButtonStyle(color: enabled ? Theme.accent : GameColor.locked,
                                               shadow: enabled ? nil : GameColor.lockedDark))
                .disabled(!enabled)
        }
        .padding(20)
        .padding(.top, 8)
        .sheet(isPresented: $showHearts) { HeartsSheet().presentationDetents([.medium]) }
    }

    private var isChest: Bool { if case .chest = node.kind { return true }; return false }
    private var outOfHearts: Bool { node.isLessonLike && store.hearts() == 0 }

    private var enabled: Bool {
        if status == .locked { return false }
        if isChest && status == .done { return false }
        return true
    }

    private var buttonTitle: String {
        if status == .locked { return "Locked: finish the steps above" }
        if outOfHearts { return "Out of hearts" }
        switch node.kind {
        case .chest: return status == .done ? "Already opened" : "Open the tip jar"
        case .boss: return status == .done ? "Play again" : "Open the bar"
        case .skill: return status == .done ? "Do it again" : "Start"
        default: return status == .done ? "Practise again" : "Start lesson"
        }
    }

    private func primary() {
        if outOfHearts { showHearts = true } else { start() }
    }
}

// MARK: - Chest

struct ChestView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let node: PathNode
    @State private var opened = false
    @State private var amount = 0

    var body: some View {
        ZStack {
            VStack(spacing: 18) {
                Spacer()
                Image(systemName: opened ? "gift.fill" : "gift")
                    .font(.system(size: 90, weight: .bold))
                    .foregroundStyle(GameColor.tips)
                    .rotationEffect(.degrees(opened ? 0 : -6))
                    .scaleEffect(opened ? 1.15 : 1)
                    .animation(opened ? .spring(response: 0.4, dampingFraction: 0.45) : .easeInOut(duration: 0.15).repeatCount(6, autoreverses: true), value: opened)
                Text(opened ? "+\(amount) tips" : "Tip jar").font(.largeTitle.weight(.heavy))
                Text(opened ? "Spend tips on heart refills and streak freezes." : "Tap to open").foregroundStyle(.secondary)
                Spacer()
                Button(opened ? "Nice!" : "Open") {
                    if opened { dismiss() } else {
                        amount = store.openChest(node)
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        opened = true
                    }
                }
                .buttonStyle(ChunkyButtonStyle(color: GameColor.tips))
            }
            .padding(24)
            if opened { ConfettiView().ignoresSafeArea() }
        }
    }
}

// MARK: - Guidebook

struct GuidebookView: View {
    @EnvironmentObject private var store: AppStore
    let unit: PathUnit

    private var recipes: [Recipe] {
        unit.nodes.compactMap { n -> Recipe? in
            if case .lesson(let id) = n.kind { return store.recipe(id) }
            return nil
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(unit.subtitle).foregroundStyle(.secondary)
                }
                if recipes.isEmpty {
                    Section("What you'll learn") {
                        Label("Which glass each drink goes in, and whether it's shaken, stirred or built", systemImage: "wineglass.fill")
                        Label("The hard shake: grip, stroke, rhythm and timing", systemImage: "figure.cooldown")
                        Label("Garnish cuts, yields and storage", systemImage: "leaf.fill")
                    }
                } else {
                    Section("House specs in this unit") {
                        ForEach(recipes) { r in
                            NavigationLink(value: r.id) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(r.name).font(.headline)
                                    Text(r.ingredients.map { "\($0.amountText) \($0.name)" }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                                    Text("\(r.method.title) · \(r.glass.title) · \(r.garnish.isEmpty ? "No garnish" : r.garnish)").font(.caption2).foregroundStyle(.tertiary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Unit \(unit.number): \(unit.title)")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: UUID.self) { RecipeDetailView(recipeID: $0) }
        }
    }
}
