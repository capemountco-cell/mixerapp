import SwiftUI

struct GameCard: View {
    let title: String
    let subtitle: String
    let symbol: String
    let stat: String
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: symbol).font(.system(size: 28)).foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.gradient))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
                Text(stat).font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .card()
    }
}

/// Spaced-repetition quiz.
struct StudyView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let focus: Recipe?
    @State private var questions: [QuizQuestion] = []
    @State private var index = 0
    @State private var picked: String?
    @State private var combo = 0
    @State private var earned = 0
    @State private var correctCount = 0
    @State private var maxCombo = 0
    @State private var finished = false

    var body: some View {
        VStack(spacing: 20) {
            if questions.isEmpty {
                ProgressView()
            } else if index >= questions.count {
                summary
            } else {
                question(questions[index])
            }
        }
        .padding(20)
        .navigationTitle(focus.map { "Quiz: \($0.name)" } ?? "Spec Drill")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if questions.isEmpty { build() } }
    }

    private func build() {
        var rng = SystemRandomNumberGenerator()
        let pool = store.recipes
        let targets = focus.map { [$0] } ?? Leitner.queue(pool, progress: store.progress, now: Date(), limit: 6)
        var qs: [QuizQuestion] = []
        for r in targets {
            let all = QuizBuilder.questions(for: r, pool: pool, using: &rng).shuffled()
            qs += all.prefix(focus == nil ? 2 : 5)
        }
        questions = qs.shuffled()
        index = 0; picked = nil; combo = 0; earned = 0; correctCount = 0; maxCombo = 0; finished = false
    }

    private func question(_ q: QuizQuestion) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("\(index + 1) / \(questions.count)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                if combo >= 2 { Text("🔥 x\(combo)").font(.subheadline.bold()).foregroundStyle(Theme.accent) }
                Text("Practice").font(.subheadline.bold()).foregroundStyle(.secondary)
            }
            ProgressView(value: Double(index), total: Double(questions.count)).tint(Theme.accent)
            if let r = store.recipe(q.recipeID) {
                DrinkArt(recipe: r).frame(height: 150).clipShape(RoundedRectangle(cornerRadius: 18))
            }
            Text(q.prompt).font(.title2.bold()).fixedSize(horizontal: false, vertical: true)
            ForEach(q.options, id: \.self) { option in
                Button { answer(q, option) } label: {
                    HStack {
                        Text(option).font(.headline)
                        Spacer()
                        if picked != nil && option == q.answer { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                        if picked == option && option != q.answer { Image(systemName: "xmark.circle.fill").foregroundStyle(.red) }
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(RoundedRectangle(cornerRadius: 16).fill(fill(for: option, q)))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.chipBorder))
                }
                .buttonStyle(.plain)
                .disabled(picked != nil)
            }
            if picked != nil {
                Text(q.explanation).font(.subheadline).foregroundStyle(.secondary)
                Button(index == questions.count - 1 ? "Finish" : "Next") {
                    picked = nil
                    index += 1
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            Spacer()
        }
    }

    private func fill(for option: String, _ q: QuizQuestion) -> Color {
        guard let picked else { return Color(.systemBackground) }
        if option == q.answer { return .green.opacity(0.15) }
        if option == picked { return .red.opacity(0.12) }
        return Color(.systemBackground)
    }

    private func answer(_ q: QuizQuestion, _ option: String) {
        picked = option
        let correct = option == q.answer
        combo = correct ? combo + 1 : 0
        if correct { correctCount += 1 }
        maxCombo = max(maxCombo, combo)
        store.recordAnswer(recipeID: q.recipeID, correct: correct)
        if correct { UINotificationFeedbackGenerator().notificationOccurred(.success) } else { UINotificationFeedbackGenerator().notificationOccurred(.error) }
    }

    private var summary: some View {
        VStack(spacing: 18) {
            Spacer()
            ScoreRing(score: questions.isEmpty ? 0 : correctCount * 100 / questions.count, size: 150)
            Text("\(correctCount) of \(questions.count) correct").font(.title2.bold())
            Text("+\(earned) XP · \(store.progress.levelTitle)").font(.headline).foregroundStyle(Theme.accent)
            Text("+1 heart for practising. Missed specs come back sooner; mastered ones come back in a week or two.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Spacer()
            Button("Another round") { build() }.buttonStyle(PrimaryButtonStyle())
            if focus != nil { Button("Done") { dismiss() }.buttonStyle(SecondaryButtonStyle()) }
        }
        .onAppear {
            guard !finished else { return }
            finished = true
            earned = store.finishDrill(correct: correctCount, total: questions.count, maxCombo: maxCombo)
        }
    }
}
