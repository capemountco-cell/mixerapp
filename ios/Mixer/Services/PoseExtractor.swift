import AVFoundation
import UIKit
import Vision

/// Runs Apple's on-device body-pose model over a recorded video.
enum PoseExtractor {
    struct Output {
        var frames: [PoseFrame]
        var keyframesJPEGBase64: [String]
        var duration: Double
    }

    static func extract(from url: URL, fps: Double = 15, maxSeconds: Double = 25, keyframeCount: Int = 8,
                        progress: @escaping (Double) -> Void) async throws -> Output {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0.5 else { throw APIError(message: "That video is too short.") }
        let length = min(duration, maxSeconds)
        let count = max(4, Int(length * fps))
        let times = (0..<count).map { CMTime(seconds: Double($0) / fps, preferredTimescale: 600) }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 640, height: 640)
        let tolerance = CMTime(seconds: 0.5 / fps, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance

        let keyIndices = Set((0..<keyframeCount).map { Int(Double($0) * Double(count - 1) / Double(max(1, keyframeCount - 1))) })
        var frames: [PoseFrame] = []
        var keyframes: [String] = []
        var index = 0
        for await result in generator.images(for: times) {
            defer { index += 1; progress(Double(index) / Double(count)) }
            guard let image = try? result.image else { continue }
            let t = result.requestedTime.seconds
            frames.append(pose(in: image, time: t))
            if keyIndices.contains(index), let jpeg = UIImage(cgImage: image).jpegData(compressionQuality: 0.55) {
                keyframes.append(jpeg.base64EncodedString())
            }
        }
        return Output(frames: frames, keyframesJPEGBase64: keyframes, duration: length)
    }

    static func pose(in image: CGImage, time: Double) -> PoseFrame {
        var frame = PoseFrame(time: time)
        let request = VNDetectHumanBodyPoseRequest()
        let handler = VNImageRequestHandler(cgImage: image, orientation: .up)
        do {
            try handler.perform([request])
        } catch {
            return frame
        }
        // Pick the largest person in frame.
        guard let obs = request.results?.max(by: { area($0) < area($1) }),
              let points = try? obs.recognizedPoints(.all) else { return frame }
        func p(_ name: VNHumanBodyPoseObservation.JointName) -> CGPoint? {
            guard let pt = points[name], pt.confidence > 0.3 else { return nil }
            return pt.location
        }
        frame.leftWrist = p(.leftWrist)
        frame.rightWrist = p(.rightWrist)
        frame.leftElbow = p(.leftElbow)
        frame.rightElbow = p(.rightElbow)
        frame.leftShoulder = p(.leftShoulder)
        frame.rightShoulder = p(.rightShoulder)
        return frame
    }

    private static func area(_ o: VNHumanBodyPoseObservation) -> CGFloat {
        guard let pts = try? o.recognizedPoints(.all).values.filter({ $0.confidence > 0.3 }), !pts.isEmpty else { return 0 }
        let xs = pts.map(\.location.x), ys = pts.map(\.location.y)
        return (xs.max()! - xs.min()!) * (ys.max()! - ys.min()!)
    }
}
