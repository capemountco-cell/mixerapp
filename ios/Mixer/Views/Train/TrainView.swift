import SwiftUI

/// Practice: everything outside the path that still earns XP, hearts and quest progress.
struct TrainView: View {
    @EnvironmentObject private var store: AppStore
    @Binding var tab: AppTab

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    QuestsCard()

                    Text("Games").font(.title3.bold()).padding(.top, 4)
                    NavigationLink { StudyView(focus: nil) } label: {
                        TrainRow(title: "Spec Drill", subtitle: "Review the specs you're shakiest on. Earns a heart back.",
                                 symbol: "rectangle.stack.fill", reward: "+1 ❤️")
                    }
                    NavigationLink { RushSetupView() } label: {
                        TrainRow(title: "Rush Hour", subtitle: "Run a slammed bar. Best: $\(store.progress.bestRushScore)", symbol: "timer", reward: "XP")
                    }
                    NavigationLink { CoachView(mode: .tutor) } label: {
                        TrainRow(title: "Voice Quiz", subtitle: "Mixer Coach fires spec questions at you out loud", symbol: "waveform.circle.fill", reward: "XP")
                    }

                    Text("Shake School").font(.title3.bold()).padding(.top, 8)
                    NavigationLink { ShakeLessonView() } label: {
                        TrainRow(title: "Learn the hard shake", subtitle: "Watch the motion, then shake along to the beat", symbol: "figure.cooldown")
                    }
                    NavigationLink { ShakeRecordView() } label: {
                        TrainRow(title: "Record yourself", subtitle: "AI tracks your arms and tells you what to fix", symbol: "video.badge.checkmark")
                    }
                    NavigationLink { MotionPracticeView() } label: {
                        TrainRow(title: "Phone-in-hand practice", subtitle: "Hold the phone like a tin to measure rhythm and power", symbol: "iphone.radiowaves.left.and.right")
                    }

                    Text("Prep & Build").font(.title3.bold()).padding(.top, 8)
                    NavigationLink { GarnishListView() } label: {
                        TrainRow(title: "Garnish Academy", subtitle: "Cuts, tools, storage, plus your team's prep photos", symbol: "leaf.fill")
                    }
                    NavigationLink { PrepListView() } label: {
                        TrainRow(title: "Shift prep list", subtitle: "How much to cut tonight, worked out from the menu", symbol: "checklist")
                    }
                    NavigationLink { BuildGuideListView() } label: {
                        TrainRow(title: "Build guides", subtitle: "Step-by-step isometric guides for every drink", symbol: "cube.transparent")
                    }

                    Text("AI Coach").font(.title3.bold()).padding(.top, 8)
                    NavigationLink { CoachView(mode: .tutor) } label: {
                        TrainRow(title: "Talk to Mixer Coach", subtitle: "A voice tutor that drills you on your house specs", symbol: "waveform.circle.fill")
                    }

                    if !store.state.shakeHistory.isEmpty {
                        Text("Recent shakes").font(.title3.bold()).padding(.top, 8)
                        ForEach(store.state.shakeHistory.prefix(5)) { a in
                            HStack {
                                ScoreRing(score: a.score, size: 44)
                                VStack(alignment: .leading) {
                                    Text(a.headline).font(.subheadline).lineLimit(2)
                                    Text("\(a.source == "motion" ? "Phone" : "Video") · \(TimeAgo.string(a.date))").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .navigationTitle("Practice")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { GameStatusBar() } }
        }
    }
}

struct TrainRow: View {
    let title: String
    let subtitle: String
    let symbol: String
    var reward: String? = nil
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.title2).foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.gradient))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
            if let reward {
                Text(reward).font(.caption.weight(.heavy)).foregroundStyle(GameColor.tips)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Capsule().fill(GameColor.tips.opacity(0.15)))
            }
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }
        .padding(14)
        .card()
    }
}

struct ScoreRing: View {
    let score: Int
    var size: CGFloat = 120
    var body: some View {
        ZStack {
            Circle().stroke(Color(.tertiarySystemFill), lineWidth: size * 0.1)
            Circle().trim(from: 0, to: CGFloat(score) / 100)
                .stroke(Theme.gradient, style: StrokeStyle(lineWidth: size * 0.1, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(score)").font(.system(size: size * 0.32, weight: .bold, design: .rounded))
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Score \(score) out of 100")
    }
}
