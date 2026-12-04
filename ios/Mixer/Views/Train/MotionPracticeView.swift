import SwiftUI

struct MotionPracticeView: View {
    @EnvironmentObject private var store: AppStore
    @StateObject private var recorder = MotionShakeRecorder()
    @State private var report: ShakeReport?
    @State private var countdown = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                if let report {
                    ShakeReportView(report: report)
                    Button { self.report = nil } label: { Label("Shake again", systemImage: "arrow.counterclockwise") }
                        .buttonStyle(PrimaryButtonStyle())
                } else {
                    Text("Grip your phone firmly in both hands like a tin (use a wrist strap, or try it over a bed or couch). Then shake for 10 to 15 seconds.")
                        .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    ZStack {
                        Circle().fill(Theme.gradient.opacity(0.15))
                        Circle().stroke(Theme.gradient, lineWidth: 10)
                            .scaleEffect(recorder.isRecording ? 1 + min(0.25, recorder.liveG * 0.06) : 1)
                            .animation(.easeOut(duration: 0.1), value: recorder.liveG)
                        VStack(spacing: 4) {
                            if countdown > 0 {
                                Text("\(countdown)").font(.system(size: 80, weight: .heavy, design: .rounded))
                            } else if recorder.isRecording {
                                Text(String(format: "%.1fs", recorder.elapsed)).font(.system(size: 48, weight: .heavy, design: .rounded)).monospacedDigit()
                                Text("\(recorder.strokes / 2) strokes").font(.headline).foregroundStyle(.secondary)
                            } else {
                                Image(systemName: "iphone.radiowaves.left.and.right").font(.system(size: 54)).foregroundStyle(Theme.accent)
                            }
                        }
                    }
                    .frame(width: 260, height: 260)
                    .padding(.vertical, 10)

                    if recorder.isRecording {
                        Button { finish() } label: { Label("Done", systemImage: "stop.fill") }.buttonStyle(PrimaryButtonStyle())
                    } else {
                        Button { Task { await begin() } } label: { Label("Start (3-second countdown)", systemImage: "play.fill") }
                            .buttonStyle(PrimaryButtonStyle())
                            .disabled(!recorder.isAvailable || countdown > 0)
                        if !recorder.isAvailable {
                            Text("Motion sensors aren't available on this device.").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(20)
        }
        .navigationTitle("Phone Practice")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: recorder.isRecording) { was, now in
            if was && !now && report == nil && recorder.elapsed >= 25 { finish() }
        }
        .onDisappear { if recorder.isRecording { _ = recorder.stop() } }
    }

    private func begin() async {
        for n in stride(from: 3, through: 1, by: -1) {
            countdown = n
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
        countdown = 0
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        recorder.start()
    }

    private func finish() {
        let metrics = recorder.stop()
        let r = ShakeAnalyzer.report(for: metrics)
        report = r
        store.recordShake(r)
    }
}
