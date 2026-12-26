import Foundation
import CoreGraphics
import UIKit

enum TranslationEngine: String, CaseIterable, Identifiable, Codable {
    case googleFree = "google_free"
    case appleOffline = "apple_offline"
    case geminiAI = "gemini_ai"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .googleFree:
            return "Miễn phí (Google Translate)"
        case .appleOffline:
            return "Offline trên máy (Apple)"
        case .geminiAI:
            return "Gemini AI (Dịch truyện hay nhất)"
        }
    }

    var shortName: String {
        switch self {
        case .googleFree:
            return "Google"
        case .appleOffline:
            return "Apple Offline"
        case .geminiAI:
            return "Gemini AI"
        }
    }

    var subtitle: String {
        switch self {
        case .googleFree:
            return "Không cần API key, chạy nhanh qua mạng, hoạt động tốt trong Phím tắt."
        case .appleOffline:
            return "Dịch trực tiếp trên iPad, không cần mạng sau khi tải gói Anh & Việt."
        case .geminiAI:
            return "Dùng API key miễn phí từ Google AI Studio — dịch hội thoại & xưng hô truyện cực mượt."
        }
    }

    var iconName: String {
        switch self {
        case .googleFree:
            return "globe"
        case .appleOffline:
            return "ipad.and.arrow.forward"
        case .geminiAI:
            return "sparkles"
        }
    }
}

enum OverlayStyle: String, CaseIterable, Identifiable, Codable {
    case adaptiveBubble = "adaptive"
    case crispWhite = "white"
    case crispDark = "dark"
    case translucent = "translucent"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .adaptiveBubble:
            return "Tự động theo nền (Khuyên dùng)"
        case .crispWhite:
            return "Nền trắng chữ đen"
        case .crispDark:
            return "Nền tối chữ trắng"
        case .translucent:
            return "Bán trong suốt mờ"
        }
    }
}

enum TranslationStage: String, Equatable {
    case idle
    case preparingImage = "Đang chuẩn bị ảnh…"
    case recognizingText = "Đang quét chữ tiếng Anh…"
    case groupingBubbles = "Đang gộp bong bóng thoại…"
    case translating = "Đang dịch sang tiếng Việt…"
    case renderingOverlay = "Đang vẽ chữ tiếng Việt lên ảnh…"
    case saving = "Đang lưu kết quả…"
    case completed = "Hoàn tất!"

    var progressFraction: Double {
        switch self {
        case .idle: return 0.0
        case .preparingImage: return 0.12
        case .recognizingText: return 0.30
        case .groupingBubbles: return 0.45
        case .translating: return 0.72
        case .renderingOverlay: return 0.90
        case .saving: return 0.96
        case .completed: return 1.0
        }
    }
}

/// Codable representation of a normalized/pixel-space rectangle.
struct CodableRect: Codable, Equatable, Hashable {
    var x: CGFloat
    var y: CGFloat
    var width: CGFloat
    var height: CGFloat

    init(_ rect: CGRect) {
        self.x = rect.origin.x
        self.y = rect.origin.y
        self.width = rect.size.width
        self.height = rect.size.height
    }

    var cgRect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }
}

/// A single recognized line of text returned by Apple Vision in image pixel coordinates (top-left origin).
struct OCRLine: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let rect: CGRect
    let confidence: Float

    var midX: CGFloat { rect.midX }
    var midY: CGFloat { rect.midY }
    var lineHeight: CGFloat { max(rect.height, 1) }
}

/// Grouped speech bubble or caption block before translation.
struct SpeechBubble: Identifiable, Equatable {
    let id: UUID
    var lines: [OCRLine]
    var unionRect: CGRect
    var originalText: String

    init(id: UUID = UUID(), lines: [OCRLine], unionRect: CGRect, originalText: String) {
        self.id = id
        self.lines = lines
        self.unionRect = unionRect
        self.originalText = originalText
    }
}

/// A translated speech bubble stored in history and used by the interactive reader.
struct TranslatedBubble: Identifiable, Codable, Equatable {
    let id: UUID
    var rect: CodableRect
    var originalText: String
    var translatedText: String
    var backgroundHex: String
    var isDarkBackground: Bool

    init(
        id: UUID = UUID(),
        rect: CGRect,
        originalText: String,
        translatedText: String,
        backgroundHex: String = "#FFFFFF",
        isDarkBackground: Bool = false
    ) {
        self.id = id
        self.rect = CodableRect(rect)
        self.originalText = originalText
        self.translatedText = translatedText
        self.backgroundHex = backgroundHex
        self.isDarkBackground = isDarkBackground
    }
}

/// Saved history item for a translated comic page / screenshot.
struct TranslationRecord: Identifiable, Codable, Equatable {
    let id: UUID
    let createdAt: Date
    let engine: TranslationEngine
    let imageWidth: Int
    let imageHeight: Int
    let originalFilename: String
    let translatedFilename: String
    var bubbles: [TranslatedBubble]

    var bubbleCount: Int { bubbles.count }
}

/// Result returned by PipelineService for immediate display.
struct TranslationPipelineResult {
    let record: TranslationRecord
    let originalImage: UIImage
    let translatedImage: UIImage
}

/// Supported source language presets (English default for user's comics).
struct SourceLanguageOption: Identifiable, Equatable, Hashable {
    let code: String
    let visionCode: String
    let displayName: String

    var id: String { code }

    static let english = SourceLanguageOption(code: "en", visionCode: "en-US", displayName: "Tiếng Anh")
    static let japanese = SourceLanguageOption(code: "ja", visionCode: "ja-JP", displayName: "Tiếng Nhật")
    static let korean = SourceLanguageOption(code: "ko", visionCode: "ko-KR", displayName: "Tiếng Hàn")
    static let chineseSimplified = SourceLanguageOption(code: "zh-Hans", visionCode: "zh-Hans", displayName: "Tiếng Trung (Giản thể)")

    static let all: [SourceLanguageOption] = [.english, .japanese, .korean, .chineseSimplified]

    static func from(code: String) -> SourceLanguageOption {
        all.first { $0.code == code } ?? .english
    }
}

#if canImport(UIKit)
import UIKit
#endif
