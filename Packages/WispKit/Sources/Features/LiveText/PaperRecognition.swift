import CoreGraphics
import Vision

/// Recognize one rendered page at a time. Keep the expensive Vision work off the main actor.
public enum PaperRecognition {
    public static func read(_ image: CGImage, handwriting: Bool) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = handwriting ? .accurate : .fast
            request.usesLanguageCorrection = true
            try VNImageRequestHandler(cgImage: image).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        }.value
    }
}
