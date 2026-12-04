import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Record a shake → on-device pose tracking → OpenAI vision review (via our server) → coaching.
struct ShakeRecordView: View {
    @EnvironmentObject private var store: AppStore
    @State private var showCamera = false
    @State private var videoItem: PhotosPickerItem?
    @State private var stage: Stage = .ready
    @State private var progress = 0.0
    @State private var report: ShakeReport?
    @State private var aiReview: AIReview?
    @State private var aiState: AIState = .idle
    @State private var showCoach = false

    enum Stage: Equatable { case ready, analyzing, done, failed(String) }
    enum AIState: Equatable { case idle, loading, done, unavailable(String) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                switch stage {
                case .ready: instructions
                case .analyzing: analyzing
                case .done: results
                case .failed(let message):
                    ContentUnavailableView("Couldn't analyze that", systemImage: "exclamationmark.triangle", description: Text(message))
                    Button("Try again") { stage = .ready }.buttonStyle(PrimaryButtonStyle())
                }
            }
            .padding(20)
        }
        .navigationTitle("Shake Check")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $showCamera) {
            VideoCapture { url in
                showCamera = false
                if let url { Task { await analyze(url) } }
            }
            .ignoresSafeArea()
        }
        .onChange(of: videoItem) { _, item in
            guard let item else { return }
            Task {
                if let movie = try? await item.loadTransferable(type: MovieFile.self) { await analyze(movie.url) } else { stage = .failed("Couldn't load that video.") }
                videoItem = nil
            }
        }
        .sheet(isPresented: $showCoach) {
            NavigationStack { CoachView(mode: .shakeCoach, context: coachContext) }
        }
    }

    private var instructions: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShakerFigure(strokesPerSecond: 3).frame(height: 220)
                .background(RoundedRectangle(cornerRadius: Theme.cardRadius).fill(IsoRenderer.paper))
            Text("Record a 10–15 second shake").font(.title2.bold())
            VStack(alignment: .leading, spacing: 10) {
                tip("camera.viewfinder", "Prop the phone 2–3 m away, at chest height.")
                tip("person.fill.viewfinder", "Keep your head, shoulders and both hands in frame.")
                tip("sun.max.fill", "Face the light. Avoid a bright window behind you.")
                tip("timer", "Shake like it's a real ticket, for 10 to 15 seconds.")
            }
            Text("Mixer tracks your shoulders, elbows and wrists on your phone, then sends the measurements and a few still frames to the AI coach for a review.")
                .font(.footnote).foregroundStyle(.secondary)
            Button { showCamera = true } label: { Label("Record now", systemImage: "video.fill") }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))
            PhotosPicker(selection: $videoItem, matching: .videos) {
                Label("Choose a video", systemImage: "photo.on.rectangle")
            }
            .buttonStyle(SecondaryButtonStyle())
        }
    }

    private func tip(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(Theme.accent).frame(width: 28)
            Text(text).font(.subheadline)
        }
    }

    private var analyzing: some View {
        VStack(spacing: 18) {
            ProgressView(value: progress).tint(Theme.accent)
            Text(progress < 1 ? "Tracking your movement… \(Int(progress * 100))%" : "Crunching the numbers…").font(.headline)
            Text("Pose tracking runs on your phone.").font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.top, 60)
    }

    @ViewBuilder
    private var results: some View {
        if let report {
            ShakeReportView(report: report)
            aiSection
            HStack(spacing: 12) {
                Button { showCoach = true } label: { Label("Talk it through", systemImage: "waveform") }
                    .buttonStyle(SecondaryButtonStyle())
                Button { reset() } label: { Label("Go again", systemImage: "arrow.counterclockwise") }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    @ViewBuilder
    private var aiSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "sparkles").foregroundStyle(Theme.accent)
                Text("AI Coach review").font(.title3.bold())
            }
            switch aiState {
            case .idle, .loading:
                HStack(spacing: 10) { ProgressView(); Text("The coach is watching your frames…").foregroundStyle(.secondary) }
            case .unavailable(let why):
                Text(why).font(.subheadline).foregroundStyle(.secondary)
            case .done:
                if let ai = aiReview {
                    Text(ai.headline).font(.headline)
                    ForEach(ai.issues, id: \.self) { issue in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(issue.title).font(.subheadline.bold())
                            Text(issue.detail).font(.subheadline).foregroundStyle(.secondary)
                            Label(issue.fix, systemImage: "wrench.and.screwdriver").font(.subheadline).foregroundStyle(Theme.accent)
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color(.secondarySystemBackground)))
                    }
                    if !ai.drill.isEmpty {
                        Label("Drill: \(ai.drill)", systemImage: "figure.run").font(.subheadline)
                    }
                }
            }
        }
        .padding(16)
        .card()
    }

    private var coachContext: String {
        var parts: [String] = []
        if let report {
            parts.append("On-device score \(report.score)/100. Issues: \(report.issues.map(\.title).joined(separator: "; ")).")
            let m = report.metrics
            parts.append(String(format: "Shook %.1f s at %.1f strokes/s, range %.2f shoulder widths, hand height %.2f, two-handed %.0f%%.",
                                m.activeSeconds, m.strokesPerSecond, m.rangeOfMotion, m.handHeight, m.twoHandedShare * 100))
        }
        if let ai = aiReview { parts.append("AI review: \(ai.headline) \(ai.spoken)") }
        return parts.joined(separator: " ")
    }

    private func reset() {
        report = nil; aiReview = nil; aiState = .idle; stage = .ready
    }

    private func analyze(_ url: URL) async {
        stage = .analyzing
        progress = 0
        aiState = .idle
        do {
            let output = try await PoseExtractor.extract(from: url) { p in
                Task { @MainActor in progress = p }
            }
            let metrics = ShakeAnalyzer.analyze(frames: output.frames)
            let r = ShakeAnalyzer.report(for: metrics)
            report = r
            store.recordShake(r)
            stage = .done
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            await requestAIReview(metrics: metrics, frames: output.keyframesJPEGBase64)
        } catch {
            stage = .failed(error.localizedDescription)
        }
    }

    private func requestAIReview(metrics: ShakeMetrics, frames: [String]) async {
        guard let token = store.session?.token else {
            aiState = .unavailable("Join or create a team (Team tab) to unlock the AI coach review. Your on-device feedback is above.")
            return
        }
        aiState = .loading
        do {
            aiReview = try await AIService.reviewShake(token: token, metrics: metrics, framesBase64: frames)
            aiState = .done
        } catch {
            aiState = .unavailable("The AI review isn't available right now (\(error.localizedDescription)). Your on-device feedback above still applies.")
        }
    }
}

struct ShakeReportView: View {
    let report: ShakeReport
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 18) {
                ScoreRing(score: report.score, size: 110)
                VStack(alignment: .leading, spacing: 6) {
                    Text(report.headline).font(.headline)
                    metric("Time", String(format: "%.0fs", report.metrics.activeSeconds))
                    metric("Tempo", String(format: "%.1f strokes/s", report.metrics.strokesPerSecond))
                    if report.metrics.source == "motion" {
                        metric("Power", String(format: "%.1f g", report.metrics.peakG))
                    } else {
                        metric("Stroke", String(format: "%.1f× shoulders", report.metrics.rangeOfMotion))
                    }
                }
            }
            if !report.strengths.isEmpty {
                FlowLayout(spacing: 8) {
                    ForEach(report.strengths, id: \.self) { s in
                        Label(s, systemImage: "checkmark.seal.fill").font(.caption.weight(.semibold)).foregroundStyle(.green)
                            .padding(.horizontal, 10).padding(.vertical, 6).background(Capsule().fill(Color.green.opacity(0.12)))
                    }
                }
            }
            ForEach(report.issues) { issue in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Circle().fill(issue.severity == .high ? Color.red : issue.severity == .medium ? Color.orange : Color.yellow).frame(width: 10, height: 10)
                        Text(issue.title).font(.headline)
                    }
                    Text(issue.detail).font(.subheadline).foregroundStyle(.secondary)
                    Text(issue.fix).font(.subheadline)
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemBackground)))
            }
        }
    }

    private func metric(_ label: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.caption.bold())
        }
    }
}

/// A picked movie copied into our temp folder.
struct MovieFile: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { SentTransferredFile($0.url) } importing: { received in
            let dst = FileManager.default.temporaryDirectory.appendingPathComponent("shake-\(UUID().uuidString).\(received.file.pathExtension)")
            try? FileManager.default.removeItem(at: dst)
            try FileManager.default.copyItem(at: received.file, to: dst)
            return MovieFile(url: dst)
        }
    }
}

/// System camera in video mode, capped at 20 seconds.
struct VideoCapture: UIViewControllerRepresentable {
    let onFinish: (URL?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = [UTType.movie.identifier]
        picker.cameraCaptureMode = .video
        picker.videoMaximumDuration = 20
        picker.videoQuality = .typeMedium
        if UIImagePickerController.isCameraDeviceAvailable(.front) { picker.cameraDevice = .front }
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onFinish: (URL?) -> Void
        init(onFinish: @escaping (URL?) -> Void) { self.onFinish = onFinish }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onFinish(info[.mediaURL] as? URL)
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onFinish(nil) }
    }
}

/// Simple wrapping layout for chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, widest: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > maxWidth, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing
            rowH = max(rowH, s.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}
