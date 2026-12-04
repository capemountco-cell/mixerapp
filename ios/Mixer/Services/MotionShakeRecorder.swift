import CoreMotion
import Foundation
import UIKit

/// Hold the phone like a shaker tin: measures stroke rate, power and duration with the accelerometer.
@MainActor
final class MotionShakeRecorder: ObservableObject {
    @Published var isRecording = false
    @Published var elapsed: Double = 0
    @Published var liveG: Double = 0
    @Published var strokes = 0

    let rate = 100.0
    private let manager = CMMotionManager()
    private var samples: [Double] = []
    private var startDate: Date?
    private var lastPeak = 0
    private let haptic = UIImpactFeedbackGenerator(style: .rigid)

    var isAvailable: Bool { manager.isDeviceMotionAvailable }

    func start() {
        guard manager.isDeviceMotionAvailable, !isRecording else { return }
        samples = []
        strokes = 0
        elapsed = 0
        lastPeak = 0
        startDate = Date()
        isRecording = true
        haptic.prepare()
        manager.deviceMotionUpdateInterval = 1.0 / rate
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let a = motion?.userAcceleration else { return }
            let g = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
            self.samples.append(g)
            self.liveG = g
            self.elapsed = Date().timeIntervalSince(self.startDate ?? Date())
            let n = self.samples.count
            if n > 3, self.samples[n - 2] > 1.0, self.samples[n - 2] >= self.samples[n - 3], self.samples[n - 2] >= g,
               n - self.lastPeak > Int(0.1 * self.rate) {
                self.lastPeak = n
                self.strokes += 1
                if self.strokes % 2 == 0 { self.haptic.impactOccurred(intensity: 0.5) }
            }
            if self.elapsed >= 25 { self.stop() }
        }
    }

    @discardableResult
    func stop() -> ShakeMetrics {
        manager.stopDeviceMotionUpdates()
        isRecording = false
        return ShakeAnalyzer.analyzeMotion(magnitudes: samples, rate: rate)
    }
}
