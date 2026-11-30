import CoreGraphics
import Foundation
import Vision

/// Reads printed text (menus, recipe screenshots) on-device with Vision.
public enum TextRecognizer {
    /// The text in `image`, top to bottom, one line per observation.
    public static func text(in image: CGImage) async throws -> String {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let observations = try await request.perform(on: image)
        return observations
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
    }
}
