import SwiftUI

/// Voice conversation with Mixer Coach (ElevenLabs voice, OpenAI brain).
struct CoachView: View {
    @EnvironmentObject private var store: AppStore
    @StateObject private var voice = CoachVoice()
    @State var mode: CoachVoice.Mode
    var context: String = "none"
    @State private var typed = ""
    @State private var activeSince: Date?

    var body: some View {
        VStack(spacing: 0) {
            Picker("Mode", selection: $mode) {
                Text("Tutor").tag(CoachVoice.Mode.tutor)
                Text("Shake Coach").tag(CoachVoice.Mode.shakeCoach)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .disabled(voice.isActive)

            orb
                .frame(height: 220)
                .padding(.vertical, 8)

            Text(statusText).font(.headline).foregroundStyle(statusColor)
                .padding(.bottom, 8)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if voice.lines.isEmpty {
                            Text(hint).font(.subheadline).foregroundStyle(.secondary).padding(.top, 8)
                        }
                        ForEach(voice.lines) { line in
                            HStack {
                                if !line.fromCoach { Spacer(minLength: 40) }
                                Text(line.text)
                                    .padding(12)
                                    .foregroundStyle(line.fromCoach ? Color.primary : Color.white)
                                    .background(RoundedRectangle(cornerRadius: 18).fill(line.fromCoach ? AnyShapeStyle(Color(.secondarySystemBackground)) : AnyShapeStyle(Theme.gradient)))
                                if line.fromCoach { Spacer(minLength: 40) }
                            }
                            .id(line.id)
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .onChange(of: voice.lines.count) { _, _ in
                    if let last = voice.lines.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
            }

            controls
        }
        .navigationTitle("Mixer Coach")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { voice.stop() }
        .onChange(of: voice.isActive) { _, active in
            if active {
                activeSince = Date()
            } else if let since = activeSince {
                activeSince = nil
                store.recordCoachSession(seconds: Date().timeIntervalSince(since))
            }
        }
    }

    private var hint: String {
        switch mode {
        case .tutor: return "Tap Start and the coach will quiz you on your house specs out loud. Answer by talking. Ask anything about technique too."
        case .shakeCoach: return "Tap Start to talk through your last shake. The coach already has your measurements."
        case .referee: return "The referee calls your Rush Hour shift."
        }
    }

    private var orb: some View {
        TimelineView(.animation) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let speaking = voice.status == .speaking
            let pulse = speaking ? 0.08 * sin(t * 9) + 0.06 : Double(min(0.25, voice.inputLevel * 4))
            ZStack {
                Circle().fill(Theme.gradient).opacity(0.18).scaleEffect(1.25 + pulse * 1.5)
                Circle().fill(Theme.gradient).scaleEffect(1 + pulse)
                    .shadow(color: Theme.accent.opacity(0.5), radius: 24)
                Image(systemName: speaking ? "waveform" : voice.isActive ? "mic.fill" : "wineglass.fill")
                    .font(.system(size: 54, weight: .semibold)).foregroundStyle(.white)
                    .symbolEffect(.variableColor.iterative, isActive: speaking)
            }
            .frame(width: 150, height: 150)
        }
    }

    private var statusText: String {
        switch voice.status {
        case .idle: return "Ready when you are"
        case .connecting: return "Connecting…"
        case .listening: return voice.micMuted ? "Mic muted" : "Listening…"
        case .speaking: return "Coach is talking"
        case .error(let m): return m
        }
    }

    private var statusColor: Color {
        if case .error = voice.status { return .red }
        return .primary
    }

    private var controls: some View {
        VStack(spacing: 12) {
            if voice.isActive {
                HStack(spacing: 10) {
                    TextField("Type instead…", text: $typed)
                        .padding(.horizontal, 14).frame(minHeight: 44)
                        .background(Capsule().fill(Color(.secondarySystemBackground)))
                        .submitLabel(.send)
                        .onSubmit { voice.sendText(typed); typed = "" }
                    Button { voice.micMuted.toggle() } label: {
                        Image(systemName: voice.micMuted ? "mic.slash.fill" : "mic.fill").frame(width: 44, height: 44)
                            .background(Circle().fill(Color(.secondarySystemBackground)))
                    }
                    .accessibilityLabel(voice.micMuted ? "Unmute" : "Mute")
                }
                Button(role: .destructive) { voice.stop() } label: { Label("End session", systemImage: "stop.fill") }
                    .buttonStyle(SecondaryButtonStyle())
            } else {
                Button {
                    voice.start(mode: mode, userName: store.state.profileName, houseSpecs: store.houseSpecsText, context: context,
                                firstMessage: firstMessage)
                } label: { Label("Start talking", systemImage: "mic.fill") }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(20)
    }

    private var firstMessage: String {
        let name = store.state.profileName.isEmpty ? "" : " \(store.state.profileName)"
        switch mode {
        case .tutor: return "Hey\(name), Mixer Coach here. Let's drill your house specs. Ready for the first one?"
        case .shakeCoach: return "Hey\(name), I've got your shake numbers here. Want the big fix first?"
        case .referee: return "Alright\(name), doors are open. I'm calling this shift. Let's go!"
        }
    }
}
