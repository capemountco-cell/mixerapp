import SwiftUI

/// Plays one lesson on the path: a run of questions with hearts, combos, retries and a results screen.
struct LessonView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let node: PathNode

    @State private var queue: [LessonItem] = []
    @State private var total = 0
    @State private var cleared = 0
    @State private var mistakes = 0
    @State private var combo = 0
    @State private var maxCombo = 0
    @State private var startedAt = Date()

    @State private var choice: String?
    @State private var selection: Set<String> = []
    @State private var ordered: [String] = []
    @State private var verdict: Bool?

    @State private var reward: LessonReward?
    @State private var result: LessonResult?
    @State private var outOfHearts = false
    @State private var confirmQuit = false

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            if let reward, let result {
                LessonCompleteView(node: node, reward: reward, result: result) { dismiss() }
                    .transition(.opacity)
            } else if let item = queue.first {
                VStack(spacing: 0) {
                    topBar
                    ScrollView {
                        question(item)
                            .padding(.horizontal, 20)
                            .padding(.top, 12)
                            .padding(.bottom, 24)
                            .id(item.id)
                    }
                    bottomBar(item)
                }
                .transition(.opacity)
            } else {
                ProgressView()
            }
            if outOfHearts { outOfHeartsCard }
        }
        .animation(.easeInOut(duration: 0.25), value: verdict)
        .animation(.easeInOut(duration: 0.3), value: reward)
        .onAppear(perform: start)
        .confirmationDialog("Quit this lesson? You'll lose the progress from this lesson.", isPresented: $confirmQuit, titleVisibility: .visible) {
            Button("Quit lesson", role: .destructive) { dismiss() }
            Button("Keep learning", role: .cancel) {}
        }
    }

    // MARK: Flow

    private func start() {
        guard queue.isEmpty else { return }
        var rng = SystemRandomNumberGenerator()
        queue = LessonBuilder.items(for: node.kind, pool: store.recipes, using: &rng)
        total = queue.count
        startedAt = Date()
        resetAnswer()
    }

    private func resetAnswer() {
        choice = nil
        selection = []
        ordered = []
        verdict = nil
    }

    private func canCheck(_ item: LessonItem) -> Bool {
        switch item {
        case .choice: return choice != nil
        case .build: return !selection.isEmpty
        case .order(let q, _): return ordered.count == q.steps.count
        }
    }

    private func check(_ item: LessonItem) {
        let correct: Bool
        switch item {
        case .choice: correct = item.isCorrect(choice: choice ?? "")
        case .build: correct = item.isCorrect(selection: selection)
        case .order: correct = item.isCorrect(order: ordered)
        }
        verdict = correct
        store.recordAnswer(recipeID: item.recipeID, correct: correct)
        if correct {
            combo += 1
            maxCombo = max(maxCombo, combo)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            combo = 0
            mistakes += 1
            store.loseHeart()
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }

    private func next() {
        guard let item = queue.first, let verdict else { return }
        queue.removeFirst()
        if verdict {
            cleared += 1
        } else {
            // Missed questions come back at the end, like flash cards.
            queue.append(item)
        }
        resetAnswer()
        if !verdict && store.hearts() == 0 {
            outOfHearts = true
            return
        }
        if queue.isEmpty { finish() }
    }

    private func finish() {
        let r = LessonResult(total: total, mistakes: mistakes, maxCombo: maxCombo, seconds: Date().timeIntervalSince(startedAt))
        result = r
        reward = store.completeLesson(node: node, result: r)
    }

    // MARK: Chrome

    private var topBar: some View {
        HStack(spacing: 14) {
            Button { confirmQuit = true } label: {
                Image(systemName: "xmark").font(.title3.weight(.bold)).foregroundStyle(.secondary).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Quit lesson")
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(.tertiarySystemFill))
                    Capsule().fill(GameColor.correct)
                        .frame(width: max(14, geo.size.width * CGFloat(cleared) / CGFloat(max(1, total))))
                        .overlay(alignment: .top) {
                            Capsule().fill(.white.opacity(0.35)).frame(height: 4).padding(.horizontal, 8).padding(.top, 3)
                        }
                        .animation(.spring(duration: 0.4), value: cleared)
                }
            }
            .frame(height: 16)
            HStack(spacing: 4) {
                Image(systemName: "heart.fill").foregroundStyle(GameColor.heart)
                Text("\(store.hearts())").font(.headline.weight(.heavy)).monospacedDigit().foregroundStyle(GameColor.heart)
            }
            .accessibilityLabel("\(store.hearts()) hearts left")
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }

    @ViewBuilder
    private func bottomBar(_ item: LessonItem) -> some View {
        if let verdict {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: verdict ? "checkmark.circle.fill" : "xmark.circle.fill").font(.title)
                    Text(verdict ? praise : "Not quite").font(.title3.weight(.heavy))
                    Spacer()
                    if verdict && combo >= 3 {
                        Label("\(combo) in a row", systemImage: "bolt.fill").font(.caption.weight(.heavy))
                    }
                }
                if !verdict {
                    Text("Correct answer:").font(.subheadline.weight(.bold))
                    Text(item.answerText).font(.subheadline)
                }
                if !item.explanation.isEmpty {
                    Text(item.explanation).font(.footnote).opacity(0.9)
                }
                Button(verdict ? "Continue" : "Got it") { next() }
                    .buttonStyle(ChunkyButtonStyle(color: verdict ? GameColor.correct : GameColor.wrong,
                                                   shadow: verdict ? GameColor.correctDark : GameColor.wrongDark))
                    .padding(.top, 4)
            }
            .foregroundStyle(verdict ? GameColor.correctDark : GameColor.wrongDark)
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background((verdict ? GameColor.correct : GameColor.wrong).opacity(0.14).ignoresSafeArea(edges: .bottom))
            .transition(.move(edge: .bottom))
        } else {
            VStack {
                Button("Check") { check(item) }
                    .buttonStyle(ChunkyButtonStyle(color: canCheck(item) ? GameColor.correct : GameColor.locked,
                                                   shadow: canCheck(item) ? GameColor.correctDark : GameColor.lockedDark))
                    .disabled(!canCheck(item))
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 10)
            .overlay(alignment: .top) { Divider() }
        }
    }

    private var praise: String {
        let words = ["Nicely done!", "Spot on!", "Great pour!", "Correct!", "That's the spec!", "Clean!"]
        return words[(cleared + combo) % words.count]
    }

    // MARK: Questions

    @ViewBuilder
    private func question(_ item: LessonItem) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(kindLabel(item)).font(.caption.weight(.heavy)).textCase(.uppercase).kerning(1).foregroundStyle(Theme.accent)
            HStack(alignment: .center, spacing: 14) {
                if let r = store.recipe(item.recipeID) {
                    DrinkArt(recipe: r).frame(width: 84, height: 96).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                Text(item.prompt).font(.title2.weight(.heavy)).fixedSize(horizontal: false, vertical: true)
            }
            switch item {
            case .choice(let q): choiceGrid(q)
            case .build(let q, _): buildGrid(q)
            case .order(let q, _): orderBoard(q)
            }
        }
    }

    private func kindLabel(_ item: LessonItem) -> String {
        switch item {
        case .choice(let q):
            switch q.kind {
            case .ingredient: return "Ingredients"
            case .amount: return "House spec"
            case .glass: return "Glassware"
            case .method: return "Technique"
            case .garnish: return "Garnish"
            }
        case .build: return "Build the drink"
        case .order: return "Order the steps"
        }
    }

    private func choiceGrid(_ q: QuizQuestion) -> some View {
        VStack(spacing: 12) {
            ForEach(q.options, id: \.self) { option in
                Button {
                    guard verdict == nil else { return }
                    choice = option
                    UISelectionFeedbackGenerator().selectionChanged()
                } label: {
                    Text(option).font(.headline).multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                        .padding(.horizontal, 16)
                }
                .buttonStyle(TileStyle(state: tileState(option, answer: q.answer, selected: choice == option)))
                .disabled(verdict != nil)
            }
        }
    }

    private func tileState(_ option: String, answer: String, selected: Bool) -> TileStyle.TileState {
        guard let verdict else { return selected ? .selected : .idle }
        if option == answer && (selected || !verdict) { return .right }
        if selected && !verdict { return .wrong }
        return .idle
    }

    private func buildGrid(_ q: BuildQuestion) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(selection.count) selected").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            FlowLayout(spacing: 10) {
                ForEach(q.options, id: \.self) { option in
                    let picked = selection.contains(option)
                    Button {
                        guard verdict == nil else { return }
                        if picked { selection.remove(option) } else { selection.insert(option) }
                        UISelectionFeedbackGenerator().selectionChanged()
                    } label: {
                        HStack(spacing: 6) {
                            if picked { Image(systemName: "checkmark") }
                            Text(option)
                        }
                        .font(.subheadline.weight(.bold))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 46)
                    }
                    .buttonStyle(TileStyle(state: buildState(option, q: q, picked: picked), cornerRadius: 14))
                    .disabled(verdict != nil)
                }
            }
        }
    }

    private func buildState(_ option: String, q: BuildQuestion, picked: Bool) -> TileStyle.TileState {
        guard verdict != nil else { return picked ? .selected : .idle }
        if q.answers.contains(option) { return .right }
        return picked ? .wrong : .idle
    }

    private func orderBoard(_ q: OrderQuestion) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(ordered.enumerated()), id: \.element) { i, step in
                    Button {
                        guard verdict == nil else { return }
                        ordered.remove(at: i)
                    } label: {
                        HStack(spacing: 10) {
                            Text("\(i + 1)").font(.headline.weight(.heavy)).frame(width: 28, height: 28)
                                .background(Circle().fill(.white.opacity(0.25)))
                            Text(step).font(.subheadline.weight(.bold)).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: 48)
                    }
                    .buttonStyle(TileStyle(state: verdict == nil ? .selected : (q.steps.indices.contains(i) && q.steps[i] == step ? .right : .wrong),
                                           cornerRadius: 14))
                    .disabled(verdict != nil)
                }
                ForEach(ordered.count..<max(ordered.count, q.steps.count), id: \.self) { i in
                    HStack {
                        Text("\(i + 1)").font(.headline.weight(.heavy)).foregroundStyle(.tertiary).frame(width: 28)
                        Spacer()
                    }
                    .frame(minHeight: 48)
                    .padding(.horizontal, 12)
                    .background(RoundedRectangle(cornerRadius: 14).strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [6])).foregroundStyle(Color(.separator)))
                }
            }
            if verdict == nil {
                Text("Tap the steps in order. Tap a placed step to take it back.").font(.caption).foregroundStyle(.secondary)
                FlowLayout(spacing: 10) {
                    ForEach(q.shuffled.filter { !ordered.contains($0) }, id: \.self) { step in
                        Button {
                            ordered.append(step)
                            UISelectionFeedbackGenerator().selectionChanged()
                        } label: {
                            Text(step).font(.subheadline.weight(.bold)).padding(.horizontal, 14).frame(minHeight: 46)
                        }
                        .buttonStyle(TileStyle(state: .idle, cornerRadius: 14))
                    }
                }
            }
        }
    }

    // MARK: Out of hearts

    private var outOfHeartsCard: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: "heart.slash.fill").font(.system(size: 54)).foregroundStyle(GameColor.heart)
                Text("You ran out of hearts").font(.title2.weight(.heavy))
                Text("Refill now, or practise in Spec Drill to earn hearts back. Hearts also refill on their own every 30 minutes.")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Refill for \(Hearts.refillCost) tips") {
                    if store.buyHeartRefill() { outOfHearts = false }
                }
                .buttonStyle(ChunkyButtonStyle(color: GameColor.heart))
                .disabled(store.game.tips < Hearts.refillCost)
                .opacity(store.game.tips < Hearts.refillCost ? 0.5 : 1)
                Button("End lesson") { dismiss() }
                    .buttonStyle(ChunkyButtonStyle(color: Color(.secondarySystemBackground), shadow: Color(.systemGray4), foreground: .primary))
            }
            .padding(24)
            .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color(.systemBackground)))
            .padding(24)
        }
        .transition(.opacity)
    }
}

/// Answer tile with a thick base, coloured by state.
struct TileStyle: ButtonStyle {
    enum TileState { case idle, selected, right, wrong }
    var state: TileState
    var cornerRadius: CGFloat = 16

    func makeBody(configuration: Configuration) -> some View {
        let (fill, edge, text): (Color, Color, Color) = {
            switch state {
            case .idle: return (Color(.systemBackground), Color(.systemGray4), .primary)
            case .selected: return (Theme.accent.opacity(0.12), Theme.accent, Theme.accent)
            case .right: return (GameColor.correct.opacity(0.15), GameColor.correct, GameColor.correctDark)
            case .wrong: return (GameColor.wrong.opacity(0.12), GameColor.wrong, GameColor.wrongDark)
            }
        }()
        let pressed = configuration.isPressed
        return configuration.label
            .foregroundStyle(text)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(edge).offset(y: 3)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(Color(.systemBackground))
                        .offset(y: pressed ? 2 : 0)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(fill)
                        .offset(y: pressed ? 2 : 0)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(edge, lineWidth: 2)
                        .offset(y: pressed ? 2 : 0)
                }
            )
            .offset(y: pressed ? 2 : 0)
            .padding(.bottom, 3)
            .animation(.spring(duration: 0.12), value: pressed)
    }
}

/// End-of-lesson results: stars, XP, accuracy and time, with confetti.
struct LessonCompleteView: View {
    @EnvironmentObject private var store: AppStore
    let node: PathNode
    let reward: LessonReward
    let result: LessonResult
    let onDone: () -> Void
    @State private var shownStars = 0
    @State private var shownXP = 0

    var body: some View {
        ZStack {
            VStack(spacing: 22) {
                Spacer()
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: "star.fill")
                            .font(.system(size: i == 1 ? 64 : 48, weight: .heavy))
                            .foregroundStyle(i < shownStars ? GameColor.tips : GameColor.locked.opacity(0.5))
                            .scaleEffect(i < shownStars ? 1 : 0.7)
                            .offset(y: i == 1 ? -12 : 0)
                            .animation(.spring(response: 0.4, dampingFraction: 0.5), value: shownStars)
                    }
                }
                Text(result.perfect ? "Perfect lesson!" : "Lesson complete!").font(.largeTitle.weight(.heavy))
                Text(node.title).font(.headline).foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    statTile("Total XP", "\(shownXP)", "bolt.fill", GameColor.tips)
                    statTile(result.perfect ? "Amazing" : "Accuracy", "\(Int((result.accuracy * 100).rounded()))%", "scope", GameColor.correct)
                    statTile("Time", timeText, "stopwatch.fill", Color(hex: "#3A7BD5"))
                }
                if reward.tips > 0 {
                    Label("+\(reward.tips) tips", systemImage: "dollarsign.circle.fill").font(.headline).foregroundStyle(GameColor.tips)
                }
                if reward.goalHit {
                    Label("Daily goal reached!", systemImage: "target").font(.headline).foregroundStyle(GameColor.correct)
                }
                HStack(spacing: 6) {
                    Image(systemName: "flame.fill").foregroundStyle(GameColor.flame)
                    Text("\(store.streak) day streak").font(.subheadline.weight(.bold))
                    Text("·").foregroundStyle(.secondary)
                    Text("\(store.xpToday)/\(store.game.dailyGoal) XP today").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Continue", action: onDone).buttonStyle(ChunkyButtonStyle())
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 12)
            ConfettiView().ignoresSafeArea()
        }
        .task {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            for i in 1...max(1, reward.stars) {
                try? await Task.sleep(nanoseconds: 280_000_000)
                shownStars = i
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
            let steps = 20
            for i in 1...steps {
                try? await Task.sleep(nanoseconds: 30_000_000)
                shownXP = reward.xp * i / steps
            }
        }
    }

    private var timeText: String {
        let s = Int(result.seconds)
        return "\(s / 60):\(String(format: "%02d", s % 60))"
    }

    private func statTile(_ title: String, _ value: String, _ symbol: String, _ color: Color) -> some View {
        VStack(spacing: 0) {
            Text(title).font(.caption.weight(.heavy)).textCase(.uppercase).foregroundStyle(.white)
                .frame(maxWidth: .infinity).padding(.vertical, 6)
                .background(color)
            HStack(spacing: 4) {
                Image(systemName: symbol)
                Text(value).monospacedDigit()
            }
            .font(.title3.weight(.heavy))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Color(.systemBackground))
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(color, lineWidth: 2))
    }
}
