import AVFoundation
import SwiftUI

/// Speaks build steps aloud on device (no network needed).
final class Narrator: ObservableObject {
    private let synth = AVSpeechSynthesizer()

    func speak(_ text: String) {
        synth.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "en-US")
        u.rate = 0.5
        synth.speak(u)
    }

    func stop() { synth.stopSpeaking(at: .immediate) }
}

/// Manual-style, step-by-step isometric guide showing exactly how the drink is made.
struct BuildGuideView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let recipe: Recipe
    @State private var index = 0
    @State private var startedAt = Date()
    @State private var autoplay = false
    @State private var finished = false
    @StateObject private var narrator = Narrator()

    private var steps: [BuildStep] { BuildPlanner.steps(for: recipe) }

    var body: some View {
        let steps = self.steps
        let step = steps[min(index, steps.count - 1)]
        VStack(spacing: 0) {
            topBar(total: steps.count)
            ZStack(alignment: .topLeading) {
                IsoSceneView(recipe: recipe, step: step, previous: index > 0 ? steps[index - 1] : nil, startedAt: startedAt)
                    .id(index)
                Text("\(step.number)")
                    .font(.system(size: 54, weight: .black, design: .rounded))
                    .foregroundStyle(IsoRenderer.ink)
                    .padding(.leading, 20).padding(.top, 8)
                    .accessibilityHidden(true)
                if case .shake(let secs) = step.action { timerBadge(secs) }
                if case .stir(let secs) = step.action { timerBadge(secs) }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 380)
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .padding(.horizontal, 16)
            .gesture(DragGesture(minimumDistance: 30).onEnded { v in
                if v.translation.width < -40 { go(index + 1, total: steps.count) } else if v.translation.width > 40 { go(index - 1, total: steps.count) }
            })

            VStack(alignment: .leading, spacing: 8) {
                Text(step.title).font(.title2.bold())
                Text(step.detail).font(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .animation(.easeInOut, value: index)

            Spacer(minLength: 0)
            dots(total: steps.count)
            controls(total: steps.count)
        }
        .background(Color(.systemBackground))
        .onAppear { speak(step) }
        .onDisappear { narrator.stop() }
        .task(id: "\(index)-\(autoplay)") {
            guard autoplay else { return }
            let delay: Double = {
                switch step.action {
                case .shake: return 7
                case .stir: return 7
                default: return 4.5
                }
            }()
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled, autoplay else { return }
            if index < steps.count - 1 { go(index + 1, total: steps.count) } else { autoplay = false }
        }
    }

    private func topBar(total: Int) -> some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44).background(Circle().fill(Color(.secondarySystemBackground)))
            }
            .accessibilityLabel("Close")
            Spacer()
            VStack(spacing: 2) {
                Text(recipe.name).font(.headline)
                Text("Step \(index + 1) of \(total)").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                store.update { $0.narrationOn.toggle() }
                if store.state.narrationOn { speak(steps[index]) } else { narrator.stop() }
            } label: {
                Image(systemName: store.state.narrationOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(.headline).frame(width: 44, height: 44).background(Circle().fill(Color(.secondarySystemBackground)))
            }
            .accessibilityLabel(store.state.narrationOn ? "Mute narration" : "Turn on narration")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func timerBadge(_ secs: Int) -> some View {
        TimelineView(.periodic(from: startedAt, by: 0.25)) { ctx in
            let left = max(0, Double(secs) - ctx.date.timeIntervalSince(startedAt))
            Text(left > 0 ? "\(Int(left.rounded(.up)))s" : "Done")
                .font(.system(.title3, design: .rounded).monospacedDigit().bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(Capsule().fill(Theme.gradient))
        }
        .frame(maxWidth: .infinity, alignment: .topTrailing)
        .padding(16)
    }

    private func dots(total: Int) -> some View {
        HStack(spacing: 6) {
            ForEach(0..<total, id: \.self) { i in
                Capsule().fill(i == index ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Color(.tertiarySystemFill)))
                    .frame(width: i == index ? 22 : 8, height: 8)
            }
        }
        .animation(.spring(duration: 0.3), value: index)
        .padding(.bottom, 16)
        .accessibilityHidden(true)
    }

    private func controls(total: Int) -> some View {
        HStack(spacing: 16) {
            Button { go(index - 1, total: total) } label: {
                Image(systemName: "chevron.left").font(.title3.bold()).frame(width: 56, height: 56)
                    .background(Circle().fill(Color(.secondarySystemBackground)))
            }
            .disabled(index == 0)
            .accessibilityLabel("Previous step")
            Button {
                if index == total - 1 && !autoplay {
                    go(0, total: total)
                    autoplay = true
                } else {
                    autoplay.toggle()
                }
            } label: {
                Label(autoplay ? "Pause" : (index == total - 1 ? "Replay" : "Auto-play"), systemImage: autoplay ? "pause.fill" : "play.fill")
            }
            .buttonStyle(PrimaryButtonStyle())
            Button { go(index + 1, total: total) } label: {
                Image(systemName: "chevron.right").font(.title3.bold()).foregroundStyle(.white).frame(width: 56, height: 56)
                    .background(Circle().fill(Theme.gradient))
            }
            .disabled(index >= total - 1)
            .accessibilityLabel("Next step")
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
    }

    private func go(_ i: Int, total: Int) {
        guard i >= 0, i < total, i != index else { return }
        index = i
        if i == total - 1 && !finished {
            finished = true
            store.recordBuildWatched(recipe.id)
        }
        startedAt = Date()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        speak(steps[i])
    }

    private func speak(_ step: BuildStep) {
        guard store.state.narrationOn else { return }
        narrator.speak(step.narration)
    }
}

/// Pick any drink to watch it built.
struct BuildGuideListView: View {
    @EnvironmentObject private var store: AppStore
    @State private var selected: Recipe?

    var body: some View {
        List(store.recipes) { r in
            Button { selected = r } label: {
                HStack(spacing: 14) {
                    DrinkArt(recipe: r).frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.name).font(.headline)
                        Text("\(BuildPlanner.steps(for: r).count) steps · \(r.method.title) · \(r.glass.title)").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "cube.transparent").foregroundStyle(Theme.accent)
                }
                .frame(minHeight: 60)
            }
            .buttonStyle(.plain)
        }
        .navigationTitle("Build Guides")
        .fullScreenCover(item: $selected) { BuildGuideView(recipe: $0) }
    }
}
