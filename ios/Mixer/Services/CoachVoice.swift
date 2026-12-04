import AVFoundation
import Foundation

/// Live voice session with the "Mixer Coach" ElevenLabs Conversational AI agent.
/// ElevenLabs handles speech-to-text and the bartender voice; the agent's brain is our Supabase
/// `mixer-llm` function calling OpenAI. No API key is on the device: the agent is public and rate-capped.
@MainActor
final class CoachVoice: ObservableObject {
    enum Mode: String {
        case tutor, referee, shakeCoach = "shake coach"

        var title: String {
            switch self {
            case .tutor: return "Tutor"
            case .referee: return "Referee"
            case .shakeCoach: return "Shake Coach"
            }
        }
    }
    enum Status: Equatable { case idle, connecting, listening, speaking, error(String) }

    struct Line: Identifiable, Hashable {
        let id = UUID()
        let fromCoach: Bool
        var text: String
    }

    @Published private(set) var status: Status = .idle
    @Published private(set) var lines: [Line] = []
    @Published var micMuted = false
    @Published private(set) var inputLevel: Float = 0

    private var socket: URLSessionWebSocketTask?
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let wireFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true)!
    private let playFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!
    private var pendingAudio = Data()
    private var pendingBuffers = 0
    private var lastSend = Date()

    var isActive: Bool { status != .idle && !isError }
    private var isError: Bool { if case .error = status { return true } else { return false } }

    // MARK: Session

    func start(mode: Mode, userName: String, houseSpecs: String, context: String = "none", firstMessage: String? = nil) {
        stop()
        status = .connecting
        lines = []
        let agent = AppConfig.elevenLabsAgentID
        guard let url = URL(string: "wss://api.elevenlabs.io/v1/convai/conversation?agent_id=\(agent)") else {
            status = .error("Coach isn't configured.")
            return
        }
        Task {
            guard await requestMic() else {
                status = .error("Microphone access is off. Turn it on in Settings, then try again.")
                return
            }
            do {
                try configureAudio()
            } catch {
                status = .error("Couldn't start audio: \(error.localizedDescription)")
                return
            }
            let task = URLSession.shared.webSocketTask(with: url)
            socket = task
            task.resume()
            var initMsg: [String: Any] = [
                "type": "conversation_initiation_client_data",
                "dynamic_variables": [
                    "user_name": userName.isEmpty ? "bartender" : userName,
                    "mode": mode.rawValue,
                    "house_specs": String(houseSpecs.prefix(6000)),
                    "context": String(context.prefix(3000)),
                ],
            ]
            if let firstMessage {
                initMsg["conversation_config_override"] = ["agent": ["first_message": firstMessage]]
            }
            send(initMsg)
            receive()
        }
    }

    func stop() {
        socket?.cancel(with: .normalClosure, reason: nil)
        socket = nil
        if engine.isRunning {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        player.stop()
        pendingAudio = Data()
        status = .idle
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Feed game or analysis events to the agent without interrupting it (referee mode).
    func contextualUpdate(_ text: String) {
        guard socket != nil else { return }
        send(["type": "contextual_update", "text": text])
    }

    /// Type instead of talk.
    func sendText(_ text: String) {
        guard socket != nil, !text.isEmpty else { return }
        lines.append(Line(fromCoach: false, text: text))
        send(["type": "user_message", "text": text])
    }

    // MARK: Audio

    private func requestMic() async -> Bool {
        await withCheckedContinuation { cont in
            AVAudioApplication.requestRecordPermission { cont.resume(returning: $0) }
        }
    }

    private func configureAudio() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetooth])
        try session.setActive(true)

        if !engine.attachedNodes.contains(player) {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: playFormat)
        }
        let input = engine.inputNode
        // Echo cancellation so the coach doesn't hear itself.
        try? input.setVoiceProcessingEnabled(true)
        let inFormat = input.outputFormat(forBus: 0)
        input.removeTap(onBus: 0)
        converterBox.set(AVAudioConverter(from: inFormat, to: wireFormat), wireFormat)
        let onData: @Sendable (Data, Float) -> Void = { [weak self] data, level in
            Task { @MainActor in self?.handleMic(data, level: level) }
        }
        input.installTap(onBus: 0, bufferSize: 2048, format: inFormat, block: Self.makeTap(box: converterBox, onData: onData))
        engine.prepare()
        try engine.start()
        player.play()
    }

    nonisolated private static func rms(_ buffer: AVAudioPCMBuffer) -> Float {
        guard let ch = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<Int(buffer.frameLength) { sum += ch[i] * ch[i] }
        return (sum / Float(buffer.frameLength)).squareRoot()
    }

    /// Builds the mic tap outside the main actor: it runs on the audio thread.
    nonisolated private static func makeTap(box: ConverterBox, onData: @escaping @Sendable (Data, Float) -> Void) -> AVAudioNodeTapBlock {
        return { buffer, _ in
            let level = rms(buffer)
            guard let data = convertStatic(buffer, converterBox: box) else { return }
            onData(data, level)
        }
    }

    // A thread-safe holder for the converter used on the audio thread.
    private let converterBox = ConverterBox()

    private func handleMic(_ data: Data, level: Float) {
        inputLevel = level
        guard socket != nil, !micMuted else { return }
        pendingAudio.append(data)
        // ~250 ms chunks (16 kHz * 2 bytes * 0.25 s = 8000 bytes).
        if pendingAudio.count >= 8000 {
            send(["user_audio_chunk": pendingAudio.base64EncodedString()])
            pendingAudio.removeAll(keepingCapacity: true)
        }
    }

    private func play(base64: String) {
        guard let data = Data(base64Encoded: base64), data.count > 1 else { return }
        let frames = data.count / 2
        guard let buffer = AVAudioPCMBuffer(pcmFormat: playFormat, frameCapacity: AVAudioFrameCount(frames)) else { return }
        buffer.frameLength = AVAudioFrameCount(frames)
        data.withUnsafeBytes { raw in
            let src = raw.bindMemory(to: Int16.self)
            let dst = buffer.floatChannelData![0]
            for i in 0..<frames { dst[i] = Float(Int16(littleEndian: src[i])) / 32768 }
        }
        status = .speaking
        pendingBuffers += 1
        player.scheduleBuffer(buffer) { @Sendable [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.pendingBuffers -= 1
                if self.pendingBuffers <= 0, self.status == .speaking { self.status = .listening }
            }
        }
        if !player.isPlaying { player.play() }
    }

    // MARK: Socket

    private func send(_ obj: [String: Any]) {
        guard let socket, let data = try? JSONSerialization.data(withJSONObject: obj),
              let text = String(data: data, encoding: .utf8) else { return }
        socket.send(.string(text)) { _ in }
    }

    private func receive() {
        socket?.receive { @Sendable [weak self] result in
            Task { @MainActor in
                guard let self, self.socket != nil else { return }
                switch result {
                case .failure(let error):
                    self.status = .error("Coach disconnected: \(error.localizedDescription)")
                    self.stop()
                    self.status = .error("Coach disconnected. Check your connection and tap Start again.")
                case .success(let message):
                    if case .string(let text) = message { self.handle(text) }
                    if case .data(let data) = message, let text = String(data: data, encoding: .utf8) { self.handle(text) }
                    self.receive()
                }
            }
        }
    }

    private func handle(_ text: String) {
        guard let data = text.data(using: .utf8),
              let msg = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = msg["type"] as? String else { return }
        switch type {
        case "conversation_initiation_metadata":
            status = .listening
        case "audio":
            if let ev = msg["audio_event"] as? [String: Any], let b64 = ev["audio_base_64"] as? String { play(base64: b64) }
        case "agent_response":
            if let ev = msg["agent_response_event"] as? [String: Any], let t = ev["agent_response"] as? String {
                lines.append(Line(fromCoach: true, text: t))
            }
        case "agent_response_correction":
            if let ev = msg["agent_response_correction_event"] as? [String: Any],
               let t = ev["corrected_agent_response"] as? String, let i = lines.lastIndex(where: \.fromCoach) {
                lines[i].text = t
            }
        case "user_transcript":
            if let ev = msg["user_transcription_event"] as? [String: Any], let t = ev["user_transcript"] as? String,
               !t.trimmingCharacters(in: .whitespaces).isEmpty {
                lines.append(Line(fromCoach: false, text: t))
            }
        case "interruption":
            player.stop()
            player.play()
            pendingBuffers = 0
            status = .listening
        case "ping":
            if let ev = msg["ping_event"] as? [String: Any], let id = ev["event_id"] {
                let delay = (ev["ping_ms"] as? Double) ?? 0
                DispatchQueue.main.asyncAfter(deadline: .now() + delay / 1000) { [weak self] in
                    self?.send(["type": "pong", "event_id": id])
                }
            }
        default:
            break
        }
    }

    // MARK: Conversion (audio thread)

    final class ConverterBox: @unchecked Sendable {
        private let lock = NSLock()
        private var converter: AVAudioConverter?
        private var output: AVAudioFormat?
        func set(_ c: AVAudioConverter?, _ f: AVAudioFormat) { lock.lock(); converter = c; output = f; lock.unlock() }
        func get() -> (AVAudioConverter, AVAudioFormat)? {
            lock.lock(); defer { lock.unlock() }
            guard let c = converter, let f = output else { return nil }
            return (c, f)
        }
    }

    nonisolated static func convertStatic(_ buffer: AVAudioPCMBuffer, converterBox: ConverterBox) -> Data? {
        guard let pair = converterBox.get() else { return nil }
        let (converter, format) = pair
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio + 32)
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        var fed = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if fed { status.pointee = .noDataNow; return nil }
            fed = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, out.frameLength > 0, let ch = out.int16ChannelData else { return nil }
        return Data(bytes: ch[0], count: Int(out.frameLength) * 2)
    }
}
