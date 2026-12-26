import Foundation
import UIKit
import Vision

enum OCRError: LocalizedError {
    case invalidImage
    case recognitionFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidImage:
            return "Không thể đọc dữ liệu hình ảnh."
        case .recognitionFailed(let reason):
            return "Không nhận diện được chữ: \(reason)"
        }
    }
}

final class OCRService {
    static let shared = OCRService()
    private init() {}

    /// Recognizes text lines in an upright UIImage, returning bounding boxes in image pixel space (top-left origin).
    func recognizeText(in image: UIImage, sourceLanguage: SourceLanguageOption) async throws -> [OCRLine] {
        guard let cgImage = image.cgImage else {
            throw OCRError.invalidImage
        }

        let imageWidth = CGFloat(cgImage.width)
        let imageHeight = CGFloat(cgImage.height)

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest { request, error in
                    if let error = error {
                        continuation.resume(throwing: OCRError.recognitionFailed(error.localizedDescription))
                        return
                    }

                    guard let observations = request.results as? [VNRecognizedTextObservation] else {
                        continuation.resume(returning: [])
                        return
                    }

                    var lines: [OCRLine] = []
                    lines.reserveCapacity(observations.count)

                    for obs in observations {
                        guard let candidate = obs.topCandidates(1).first else { continue }
                        let rawText = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard Self.isUsefulComicText(rawText, confidence: candidate.confidence) else { continue }

                        // Vision returns normalized bottom-left origin coordinates. Convert to pixel top-left origin.
                        let box = obs.boundingBox
                        let x = max(0, box.minX * imageWidth)
                        let y = max(0, (1.0 - box.maxY) * imageHeight)
                        let w = min(imageWidth - x, box.width * imageWidth)
                        let h = min(imageHeight - y, box.height * imageHeight)
                        guard w > 4, h > 4 else { continue }

                        lines.append(OCRLine(
                            text: rawText,
                            rect: CGRect(x: x, y: y, width: w, height: h),
                            confidence: candidate.confidence
                        ))
                    }

                    continuation.resume(returning: lines)
                }

                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                request.minimumTextHeight = 0.008

                var langs = [sourceLanguage.visionCode]
                if sourceLanguage.visionCode != "en-US" {
                    langs.append("en-US")
                }
                request.recognitionLanguages = langs

                let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(throwing: OCRError.recognitionFailed(error.localizedDescription))
                }
            }
        }
    }

    private static func isUsefulComicText(_ text: String, confidence: Float) -> Bool {
        guard !text.isEmpty else { return false }
        if confidence < 0.18 { return false }

        // Keep punctuation-only expressions like "?!", "!!", "..." because they belong inside bubbles.
        let hasAlnum = text.unicodeScalars.contains { CharacterSet.alphanumerics.contains($0) }
        if hasAlnum { return true }

        let meaningfulPunct = Set<Character>(["!", "?", "…"])
        if text.contains(where: { meaningfulPunct.contains($0) }) && text.count <= 6 {
            return true
        }
        return false
    }
}

extension UIImage {
    /// Returns a normalized UIImage with `.up` orientation and a valid backing CGImage.
    func normalizedUpright(maxDimension: CGFloat = 2400) -> UIImage {
        let origSize = size
        guard origSize.width > 0, origSize.height > 0 else { return self }

        let longest = max(origSize.width, origSize.height)
        let scaleFactor: CGFloat = longest > maxDimension ? (maxDimension / longest) : 1.0
        let targetSize = CGSize(
            width: max(1, (origSize.width * scaleFactor).rounded()),
            height: max(1, (origSize.height * scaleFactor).rounded())
        )

        if imageOrientation == .up && scaleFactor == 1.0 && cgImage != nil && scale == 1.0 {
            return self
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            self.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
}
