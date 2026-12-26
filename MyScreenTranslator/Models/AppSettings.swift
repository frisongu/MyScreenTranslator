import Foundation
import Combine

/// Shared settings backed by UserDefaults so both SwiftUI views and App Intents read the same configuration.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults: UserDefaults

    private enum Keys {
        static let engine = "mst_engine"
        static let sourceLanguageCode = "mst_source_lang"
        static let geminiAPIKey = "mst_gemini_api_key"
        static let geminiModel = "mst_gemini_model"
        static let comicTonePrompt = "mst_comic_tone_prompt"
        static let overlayStyle = "mst_overlay_style"
        static let fontScale = "mst_font_scale"
        static let bubblePadding = "mst_bubble_padding"
        static let showBubbleBorder = "mst_show_bubble_border"
        static let autoSaveToPhotos = "mst_auto_save_photos"
        static let saveHistory = "mst_save_history"
        static let upperCaseComicText = "mst_uppercase_comic"
        static let groupaggressiveness = "mst_group_aggressiveness"
        static let openReaderAfterShortcut = "mst_open_reader_after_shortcut"
    }

    static let defaultGeminiModels: [(id: String, label: String)] = [
        ("gemini-3.5-flash-lite", "Gemini 3.5 Flash-Lite (Nhanh & rẻ nhất)"),
        ("gemini-3.6-flash", "Gemini 3.6 Flash (Chất lượng cao)"),
    ]

    static let defaultComicTone = "Dịch truyện tranh tự nhiên, gần gũi như lời thoại truyện Việt Nam; giữ đúng cảm xúc, tiếng lóng, dấu câu (! ? …) và xưng hô nhất quán giữa các câu. Không thêm giải thích."

    @Published var engine: TranslationEngine {
        didSet { defaults.set(engine.rawValue, forKey: Keys.engine) }
    }

    @Published var sourceLanguageCode: String {
        didSet { defaults.set(sourceLanguageCode, forKey: Keys.sourceLanguageCode) }
    }

    @Published var geminiAPIKey: String {
        didSet { defaults.set(geminiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.geminiAPIKey) }
    }

    @Published var geminiModel: String {
        didSet { defaults.set(geminiModel.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.geminiModel) }
    }

    @Published var comicTonePrompt: String {
        didSet { defaults.set(comicTonePrompt, forKey: Keys.comicTonePrompt) }
    }

    @Published var overlayStyle: OverlayStyle {
        didSet { defaults.set(overlayStyle.rawValue, forKey: Keys.overlayStyle) }
    }

    /// Multiplier applied to auto-fitted font size (0.75...1.35).
    @Published var fontScale: Double {
        didSet { defaults.set(fontScale, forKey: Keys.fontScale) }
    }

    /// Extra padding around each detected speech bubble patch (pixels in image space scale factor).
    @Published var bubblePadding: Double {
        didSet { defaults.set(bubblePadding, forKey: Keys.bubblePadding) }
    }

    @Published var showBubbleBorder: Bool {
        didSet { defaults.set(showBubbleBorder, forKey: Keys.showBubbleBorder) }
    }

    @Published var autoSaveToPhotos: Bool {
        didSet { defaults.set(autoSaveToPhotos, forKey: Keys.autoSaveToPhotos) }
    }

    @Published var saveHistory: Bool {
        didSet { defaults.set(saveHistory, forKey: Keys.saveHistory) }
    }

    @Published var upperCaseComicText: Bool {
        didSet { defaults.set(upperCaseComicText, forKey: Keys.upperCaseComicText) }
    }

    /// 0.5 (strict grouping) ... 1.5 (aggressive merging across larger line gaps).
    @Published var groupAggressiveness: Double {
        didSet { defaults.set(groupAggressiveness, forKey: Keys.groupaggressiveness) }
    }

    @Published var openReaderAfterShortcut: Bool {
        didSet { defaults.set(openReaderAfterShortcut, forKey: Keys.openReaderAfterShortcut) }
    }

    var sourceLanguage: SourceLanguageOption {
        SourceLanguageOption.from(code: sourceLanguageCode)
    }

    var effectiveEngine: TranslationEngine {
        if engine == .geminiAI && geminiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .googleFree
        }
        return engine
    }

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let rawEngine = defaults.string(forKey: Keys.engine) ?? TranslationEngine.googleFree.rawValue
        self.engine = TranslationEngine(rawValue: rawEngine) ?? .googleFree

        self.sourceLanguageCode = defaults.string(forKey: Keys.sourceLanguageCode) ?? SourceLanguageOption.english.code
        self.geminiAPIKey = defaults.string(forKey: Keys.geminiAPIKey) ?? ""

        let storedModel = defaults.string(forKey: Keys.geminiModel)
        self.geminiModel = (storedModel?.isEmpty == false) ? storedModel! : "gemini-3.5-flash-lite"

        let storedTone = defaults.string(forKey: Keys.comicTonePrompt)
        self.comicTonePrompt = (storedTone?.isEmpty == false) ? storedTone! : Self.defaultComicTone

        let rawStyle = defaults.string(forKey: Keys.overlayStyle) ?? OverlayStyle.adaptiveBubble.rawValue
        self.overlayStyle = OverlayStyle(rawValue: rawStyle) ?? .adaptiveBubble

        let storedScale = defaults.object(forKey: Keys.fontScale) as? Double
        self.fontScale = storedScale ?? 1.0

        let storedPadding = defaults.object(forKey: Keys.bubblePadding) as? Double
        self.bubblePadding = storedPadding ?? 1.0

        self.showBubbleBorder = defaults.object(forKey: Keys.showBubbleBorder) as? Bool ?? false
        self.autoSaveToPhotos = defaults.object(forKey: Keys.autoSaveToPhotos) as? Bool ?? false
        self.saveHistory = defaults.object(forKey: Keys.saveHistory) as? Bool ?? true
        self.upperCaseComicText = defaults.object(forKey: Keys.upperCaseComicText) as? Bool ?? false

        let storedGroup = defaults.object(forKey: Keys.groupaggressiveness) as? Double
        self.groupAggressiveness = storedGroup ?? 1.0

        self.openReaderAfterShortcut = defaults.object(forKey: Keys.openReaderAfterShortcut) as? Bool ?? true
    }

    func resetAppearanceDefaults() {
        overlayStyle = .adaptiveBubble
        fontScale = 1.0
        bubblePadding = 1.0
        showBubbleBorder = false
        upperCaseComicText = false
        groupAggressiveness = 1.0
    }
}
