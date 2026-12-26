import AppIntents
import UniformTypeIdentifiers
import UIKit

/// Primary Shortcuts action: accepts a screenshot/image, translates all English comic bubbles to Vietnamese in-place,
/// and returns the translated PNG image (works cleanly with Quick Look, Save to Photos, or Share).
struct TranslateImageIntent: AppIntent {
    static var title: LocalizedStringResource = "Dịch ảnh màn hình"
    static var description = IntentDescription("Quét chữ tiếng Anh trên ảnh chụp màn hình hoặc trang truyện, dịch sang tiếng Việt và vẽ đè ngay đúng vị trí bong bóng thoại.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Ảnh màn hình", supportedContentTypes: [.image])
    var image: IntentFile

    @Parameter(title: "Mở app để phóng to / so sánh", default: false)
    var openInApp: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Dịch \(\.$image) sang tiếng Việt") {
            \.$openInApp
        }
    }

    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        guard let uiImage = UIImage(data: image.data) else {
            throw PipelineError.invalidImageData
        }

        let result = try await PipelineService.shared.process(
            image: uiImage,
            settings: .shared,
            syncHistoryWrite: true
        )

        if openInApp {
            DeepLinkBridge.queueRecordToOpen(result.record.id)
        }

        guard let pngData = result.translatedImage.pngData() else {
            throw PipelineError.invalidImageData
        }

        let outFile = IntentFile(
            data: pngData,
            filename: "translated_\(Int(Date().timeIntervalSince1970)).png",
            type: .png
        )
        return .result(value: outFile)
    }
}

/// Companion Shortcuts action: translates a screenshot AND opens My Screen Translator directly
/// into the full-screen zoomable comic reader with tap-to-compare Original / Vietnamese.
struct TranslateAndOpenIntent: AppIntent {
    static var title: LocalizedStringResource = "Dịch và mở xem ảnh"
    static var description = IntentDescription("Dịch ảnh chụp màn hình sang tiếng Việt rồi mở thẳng trình đọc truyện để phóng to và so sánh gốc/dịch.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Ảnh màn hình", supportedContentTypes: [.image])
    var image: IntentFile

    static var parameterSummary: some ParameterSummary {
        Summary("Dịch \(\.$image) và mở trình đọc")
    }

    func perform() async throws -> some IntentResult {
        guard let uiImage = UIImage(data: image.data) else {
            throw PipelineError.invalidImageData
        }

        let result = try await PipelineService.shared.process(
            image: uiImage,
            settings: .shared,
            syncHistoryWrite: true
        )

        DeepLinkBridge.queueRecordToOpen(result.record.id)
        return .result()
    }
}

/// Exposes ready-made App Shortcuts in the Apple Shortcuts app.
struct MyScreenTranslatorShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: TranslateImageIntent(),
            phrases: [
                "Dịch ảnh màn hình bằng \(.applicationName)",
                "Translate screen with \(.applicationName)"
            ],
            shortTitle: "Dịch ảnh màn hình",
            systemImageName: "text.bubble.fill"
        )
        AppShortcut(
            intent: TranslateAndOpenIntent(),
            phrases: [
                "Dịch và mở truyện bằng \(.applicationName)",
                "Open translated comic in \(.applicationName)"
            ],
            shortTitle: "Dịch & Mở xem",
            systemImageName: "rectangle.and.text.magnifyingglass"
        )
    }
}
