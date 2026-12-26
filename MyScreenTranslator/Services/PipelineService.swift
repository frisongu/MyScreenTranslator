import Foundation
import UIKit
import Photos
import Translation

enum PipelineError: LocalizedError {
    case noTextDetected
    case invalidImageData

    var errorDescription: String? {
        switch self {
        case .noTextDetected:
            return "Không tìm thấy chữ nào trong ảnh. Hãy thử ảnh rõ nét hơn hoặc kiểm tra ngôn ngữ nguồn."
        case .invalidImageData:
            return "Dữ liệu ảnh không hợp lệ."
        }
    }
}

final class PipelineService {
    static let shared = PipelineService()
    private init() {}

    /// Runs the full OCR → Bubble Grouping → Translation → Overlay Render pipeline.
    func process(
        image: UIImage,
        settings: AppSettings = .shared,
        overrideEngine: TranslationEngine? = nil,
        syncHistoryWrite: Bool = false,
        onStage: ((TranslationStage) -> Void)? = nil
    ) async throws -> TranslationPipelineResult {
        onStage?(.preparingImage)
        let upright = image.normalizedUpright(maxDimension: 2400)

        onStage?(.recognizingText)
        let ocrLines = try await OCRService.shared.recognizeText(in: upright, sourceLanguage: settings.sourceLanguage)
        guard !ocrLines.isEmpty else {
            throw PipelineError.noTextDetected
        }

        onStage?(.groupingBubbles)
        let bubbles = BubbleGrouper.group(
            lines: ocrLines,
            imageSize: upright.size,
            aggressiveness: settings.groupAggressiveness
        )
        guard !bubbles.isEmpty else {
            throw PipelineError.noTextDetected
        }

        onStage?(.translating)
        let texts = bubbles.map(\.originalText)
        let res = try await TranslationService.shared.translateBatch(
            texts,
            source: settings.sourceLanguage,
            settings: settings,
            overrideEngine: overrideEngine
        )
        let translatedTexts = res.results
        let usedEngine = res.usedEngine

        onStage?(.renderingOverlay)
        let renderOutput = OverlayRenderer.render(
            baseImage: upright,
            bubbles: bubbles,
            translations: translatedTexts,
            style: settings.overlayStyle,
            fontScale: settings.fontScale,
            bubblePadding: settings.bubblePadding,
            showBubbleBorder: settings.showBubbleBorder,
            upperCaseComicText: settings.upperCaseComicText
        )

        onStage?(.saving)
        let record: TranslationRecord
        if syncHistoryWrite {
            record = HistoryStore.shared.saveSynchronously(
                originalImage: upright,
                translatedImage: renderOutput.image,
                engine: usedEngine,
                bubbles: renderOutput.translatedBubbles
            )
        } else {
            record = HistoryStore.shared.save(
                originalImage: upright,
                translatedImage: renderOutput.image,
                engine: usedEngine,
                bubbles: renderOutput.translatedBubbles,
                persistToHistory: settings.saveHistory
            )
        }

        if settings.autoSaveToPhotos {
            try? await saveToPhotos(renderOutput.image)
        }

        onStage?(.completed)
        return TranslationPipelineResult(
            record: record,
            originalImage: upright,
            translatedImage: renderOutput.image
        )
    }

    /// Variant that uses an active SwiftUI `TranslationSession` (for iPadOS 18–25 offline translation fallback).
    func processWithAppleSession(
        image: UIImage,
        session: TranslationSession,
        settings: AppSettings = .shared,
        onStage: ((TranslationStage) -> Void)? = nil
    ) async throws -> TranslationPipelineResult {
        onStage?(.preparingImage)
        let upright = image.normalizedUpright(maxDimension: 2400)

        onStage?(.recognizingText)
        let ocrLines = try await OCRService.shared.recognizeText(in: upright, sourceLanguage: settings.sourceLanguage)
        guard !ocrLines.isEmpty else { throw PipelineError.noTextDetected }

        onStage?(.groupingBubbles)
        let bubbles = BubbleGrouper.group(
            lines: ocrLines,
            imageSize: upright.size,
            aggressiveness: settings.groupAggressiveness
        )
        guard !bubbles.isEmpty else { throw PipelineError.noTextDetected }

        onStage?(.translating)
        let translatedTexts = try await TranslationService.runAppleSession(session, texts: bubbles.map(\.originalText))

        onStage?(.renderingOverlay)
        let renderOutput = OverlayRenderer.render(
            baseImage: upright,
            bubbles: bubbles,
            translations: translatedTexts,
            style: settings.overlayStyle,
            fontScale: settings.fontScale,
            bubblePadding: settings.bubblePadding,
            showBubbleBorder: settings.showBubbleBorder,
            upperCaseComicText: settings.upperCaseComicText
        )

        onStage?(.saving)
        let record = HistoryStore.shared.save(
            originalImage: upright,
            translatedImage: renderOutput.image,
            engine: .appleOffline,
            bubbles: renderOutput.translatedBubbles,
            persistToHistory: settings.saveHistory
        )

        if settings.autoSaveToPhotos {
            try? await saveToPhotos(renderOutput.image)
        }

        onStage?(.completed)
        return TranslationPipelineResult(
            record: record,
            originalImage: upright,
            translatedImage: renderOutput.image
        )
    }

    func saveToPhotos(_ image: UIImage) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            return
        }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAsset(from: image)
        }
    }
}
