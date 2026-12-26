import Foundation
import Translation

enum TranslationError: LocalizedError {
    case emptyInput
    case invalidResponse
    case invalidResponseDetail(String)
    case missingGeminiAPIKey
    case applePackNotInstalled(String)
    case appleUnsupportedOnOS
    case networkError(String)
    case apiError(Int, String)

    var errorDescription: String? {
        switch self {
        case .emptyInput:
            return "Không có văn bản để dịch."
        case .invalidResponse:
            return "Phản hồi từ dịch vụ dịch không hợp lệ."
        case .invalidResponseDetail(let detail):
            return "Phản hồi từ dịch vụ dịch không hợp lệ: \(detail)"
        case .missingGeminiAPIKey:
            return "Bạn chưa nhập Gemini API Key trong mục Cài đặt."
        case .applePackNotInstalled(let pair):
            return "Chưa tải gói dịch Offline (\(pair)). Hãy mở Cài đặt → Tải gói ngôn ngữ Offline của Apple."
        case .appleUnsupportedOnOS:
            return "Dịch Offline trực tiếp trong Phím tắt yêu cầu iOS/iPadOS 26 trở lên. Hãy chọn Google Translate hoặc Gemini AI."
        case .networkError(let msg):
            return "Lỗi kết nối mạng: \(msg)"
        case .apiError(let code, let msg):
            return "Lỗi API (\(code)): \(msg)"
        }
    }
}

final class TranslationService {
    static let shared = TranslationService()

    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 45
        self.session = URLSession(configuration: config)
    }

    /// Translates an array of speech bubble strings in order using the chosen engine (or an explicit override).
    func translateBatch(
        _ texts: [String],
        source: SourceLanguageOption,
        targetCode: String = "vi",
        settings: AppSettings = .shared,
        overrideEngine: TranslationEngine? = nil
    ) async throws -> (results: [String], usedEngine: TranslationEngine) {
        guard !texts.isEmpty else { return ([], overrideEngine ?? settings.effectiveEngine) }

        let chosen = overrideEngine ?? settings.effectiveEngine
        switch chosen {
        case .googleFree:
            let results = try await translateWithGoogleFree(texts: texts, sourceCode: source.code, targetCode: targetCode)
            return (results, .googleFree)

        case .geminiAI:
            let key = settings.geminiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else {
                throw TranslationError.missingGeminiAPIKey
            }
            let model = settings.geminiModel.trimmingCharacters(in: .whitespacesAndNewlines)
            let results = try await translateWithGemini(
                texts: texts,
                source: source,
                targetCode: targetCode,
                apiKey: key,
                model: model.isEmpty ? "gemini-3.5-flash-lite" : model,
                tonePrompt: settings.comicTonePrompt
            )
            return (results, .geminiAI)

        case .appleOffline:
            let results = try await translateWithAppleOffline(texts: texts, sourceCode: source.code, targetCode: targetCode)
            return (results, .appleOffline)
        }
    }

    // MARK: - 1. Google Translate Free (GTX Endpoint)

    private func translateWithGoogleFree(texts: [String], sourceCode: String, targetCode: String) async throws -> [String] {
        // Fast path: batch all bubbles into 1 request with a unique marker when total length is modest.
        if texts.count > 1 && texts.reduce(0, { $0 + $1.count }) < 3200 {
            let marker = "\n[[[MST_B]]]\n"
            let combined = texts.joined(separator: marker)
            if let singleResult = try? await googleSingleRequest(text: combined, sourceCode: sourceCode, targetCode: targetCode) {
                let parts = singleResult
                    .components(separatedBy: "[[[MST_B]]]")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                if parts.count == texts.count {
                    return parts
                }
            }
        }

        // Fallback path: concurrent per-bubble requests (bounded concurrency of 5).
        return try await withThrowingTaskGroup(of: (Int, String).self) { group in
            var results = texts
            var nextIndex = 0
            let maxConcurrent = min(5, texts.count)

            for _ in 0..<maxConcurrent {
                let idx = nextIndex
                nextIndex += 1
                let txt = texts[idx]
                group.addTask {
                    let translated = try await self.googleSingleRequest(text: txt, sourceCode: sourceCode, targetCode: targetCode)
                    return (idx, translated)
                }
            }

            while let (idx, translated) = try await group.next() {
                results[idx] = translated
                if nextIndex < texts.count {
                    let newIdx = nextIndex
                    nextIndex += 1
                    let txt = texts[newIdx]
                    group.addTask {
                        let out = try await self.googleSingleRequest(text: txt, sourceCode: sourceCode, targetCode: targetCode)
                        return (newIdx, out)
                    }
                }
            }
            return results
        }
    }

    private func googleSingleRequest(text: String, sourceCode: String, targetCode: String) async throws -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        var components = URLComponents(string: "https://translate.googleapis.com/translate_a/single")!
        components.queryItems = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: sourceCode == "zh-Hans" ? "zh-CN" : sourceCode),
            URLQueryItem(name: "tl", value: targetCode),
            URLQueryItem(name: "dt", value: "t"),
            URLQueryItem(name: "q", value: trimmed)
        ]

        guard let url = components.url else {
            throw TranslationError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw TranslationError.networkError(error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw TranslationError.apiError(http.statusCode, "Google Translate từ chối yêu cầu.")
        }

        guard
            let root = try? JSONSerialization.jsonObject(with: data) as? [Any],
            let segments = root.first as? [Any]
        else {
            throw TranslationError.invalidResponse
        }

        var output = ""
        for item in segments {
            if let pair = item as? [Any], let chunk = pair.first as? String {
                output += chunk
            }
        }
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - 2. Apple On-Device Translation (Offline)

    func checkAppleLanguageStatus(sourceCode: String, targetCode: String = "vi") async -> LanguageAvailability.Status {
        let availability = LanguageAvailability()
        let src = Locale.Language(identifier: sourceCode)
        let tgt = Locale.Language(identifier: targetCode)
        return await availability.status(from: src, to: tgt)
    }

    func translateWithAppleOffline(texts: [String], sourceCode: String, targetCode: String) async throws -> [String] {
        let status = await checkAppleLanguageStatus(sourceCode: sourceCode, targetCode: targetCode)
        guard status == .installed else {
            throw TranslationError.applePackNotInstalled("\(sourceCode.uppercased()) → \(targetCode.uppercased())")
        }

        if #available(iOS 26.0, *) {
            let translationSession = TranslationSession(
                installedSource: Locale.Language(identifier: sourceCode),
                target: Locale.Language(identifier: targetCode)
            )
            return try await Self.runAppleSession(translationSession, texts: texts)
        } else {
            throw TranslationError.appleUnsupportedOnOS
        }
    }

    /// Reusable helper called by both iOS 26+ direct sessions and SwiftUI `.translationTask` closures.
    static func runAppleSession(_ translationSession: TranslationSession, texts: [String]) async throws -> [String] {
        let requests = texts.enumerated().map { idx, text in
            TranslationSession.Request(sourceText: text, clientIdentifier: "\(idx)")
        }
        let responses = try await translationSession.translations(from: requests)
        var results = texts
        for response in responses {
            if let idStr = response.clientIdentifier, let idx = Int(idStr), idx >= 0 && idx < results.count {
                results[idx] = response.targetText
            }
        }
        return results
    }

    // MARK: - 3. Gemini AI (Interactions REST API)

    private struct GeminiTranslationItem: Decodable {
        let id: Int
        let text: String
    }

    private struct GeminiTranslationPayload: Decodable {
        let translations: [GeminiTranslationItem]
    }

    private func translateWithGemini(
        texts: [String],
        source: SourceLanguageOption,
        targetCode: String,
        apiKey: String,
        model: String,
        tonePrompt: String
    ) async throws -> [String] {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/interactions") else {
            throw TranslationError.invalidResponse
        }

        let targetName = targetCode == "vi" ? "tiếng Việt" : targetCode
        let numberedLines = texts.enumerated().map { idx, line in
            let safe = line.replacingOccurrences(of: "\n", with: " ")
            return "[\(idx)] \(safe)"
        }.joined(separator: "\n")

        let userPrompt = """
        Hãy dịch từng câu thoại truyện tranh sau từ \(source.displayName) sang \(targetName).
        Giữ nguyên đúng id từ 0 đến \(texts.count - 1). Đọc toàn bộ các câu cùng lúc để xưng hô và ngữ cảnh nhất quán.

        \(numberedLines)
        """

        let body: [String: Any] = [
            "model": model,
            "system_instruction": tonePrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? AppSettings.defaultComicTone
                : tonePrompt,
            "input": userPrompt,
            "response_format": [
                "type": "text",
                "mime_type": "application/json",
                "schema": [
                    "type": "object",
                    "properties": [
                        "translations": [
                            "type": "array",
                            "items": [
                                "type": "object",
                                "properties": [
                                    "id": ["type": "integer"],
                                    "text": ["type": "string"]
                                ],
                                "required": ["id", "text"]
                            ]
                        ]
                    ],
                    "required": ["translations"]
                ]
            ]
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.setValue("2026-05-20", forHTTPHeaderField: "Api-Revision")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw TranslationError.networkError(error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let errText = String(data: data, encoding: .utf8) ?? "Không rõ lỗi"
            throw TranslationError.apiError(http.statusCode, String(errText.prefix(240)))
        }

        guard let jsonText = extractTextFromInteractionsResponse(data) else {
            let preview = String(data: data, encoding: .utf8).map { String($0.prefix(180)) } ?? "empty"
            throw TranslationError.invalidResponseDetail("Không tìm thấy văn bản trong phản hồi (\(preview))")
        }

        let cleaned = cleanJSONFence(jsonText)
        guard
            let payloadData = cleaned.data(using: .utf8),
            let decoded = try? JSONDecoder().decode(GeminiTranslationPayload.self, from: payloadData)
        else {
            throw TranslationError.invalidResponseDetail("JSON trả về sai định dạng (\(String(cleaned.prefix(180))))")
        }

        var results = texts
        for item in decoded.translations {
            if item.id >= 0 && item.id < results.count {
                results[item.id] = item.text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return results
    }

    private func extractTextFromInteractionsResponse(_ data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        // 1. Convenience top-level shortcut
        if let outputText = obj["output_text"] as? String, !outputText.isEmpty {
            return outputText
        }

        // 2. Interactions API current schema: steps -> model_output -> content[] -> text
        if let steps = obj["steps"] as? [[String: Any]] {
            for step in steps.reversed() {
                let type = step["type"] as? String
                if type == "model_output" || type == nil {
                    if let text = extractTextFromContentArray(step["content"]) {
                        return text
                    }
                    if let text = step["text"] as? String, !text.isEmpty {
                        return text
                    }
                }
            }
        }

        // 3. Interactions API outputs array (direct text or nested content[])
        if let outputs = obj["outputs"] as? [[String: Any]] {
            for item in outputs.reversed() {
                if let text = item["text"] as? String, !text.isEmpty {
                    return text
                }
                if let text = extractTextFromContentArray(item["content"]) {
                    return text
                }
            }
        }

        // 4. Fallback for candidates[].content.parts[].text
        if let candidates = obj["candidates"] as? [[String: Any]],
           let first = candidates.first,
           let content = first["content"] as? [String: Any],
           let parts = content["parts"] as? [[String: Any]] {
            let joined = parts.compactMap { $0["text"] as? String }.joined()
            if !joined.isEmpty { return joined }
        }

        return nil
    }

    private func extractTextFromContentArray(_ raw: Any?) -> String? {
        guard let content = raw as? [[String: Any]] else { return nil }
        let texts = content.compactMap { block -> String? in
            if let t = block["type"] as? String, t != "text" { return nil }
            guard let text = block["text"] as? String, !text.isEmpty else { return nil }
            return text
        }
        if !texts.isEmpty {
            return texts.joined()
        }
        return nil
    }

    private func cleanJSONFence(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") {
            if let firstNewline = trimmed.firstIndex(of: "\n") {
                trimmed = String(trimmed[trimmed.index(after: firstNewline)...])
            }
            if trimmed.hasSuffix("```") {
                trimmed = String(trimmed.dropLast(3))
            }
        }
        return trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
