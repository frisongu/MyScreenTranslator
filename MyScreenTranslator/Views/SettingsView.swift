import SwiftUI
import Translation

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings

    @State private var showAPIKey = false
    @State private var showShortcutGuide = false
    @State private var appleStatusText = "Đang kiểm tra…"
    @State private var appleStatusInstalled = false
    @State private var downloadConfig: TranslationSession.Configuration?

    var body: some View {
        NavigationStack {
            Form {
                // MARK: Translation Engine
                Section {
                    Picker("Bộ máy dịch", selection: $settings.engine) {
                        ForEach(TranslationEngine.allCases) { eng in
                            Label(eng.displayName, systemImage: eng.iconName)
                                .tag(eng)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()

                    Text(settings.engine.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Bộ máy dịch thuật")
                }

                // MARK: Apple Offline Pack Status
                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Gói \(settings.sourceLanguage.displayName) → Tiếng Việt")
                                .font(.subheadline.weight(.medium))
                            Text(appleStatusText)
                                .font(.caption)
                                .foregroundStyle(appleStatusInstalled ? .green : .secondary)
                        }
                        Spacer()
                        Button {
                            downloadConfig = TranslationSession.Configuration(
                                source: Locale.Language(identifier: settings.sourceLanguage.code),
                                target: Locale.Language(identifier: "vi")
                            )
                        } label: {
                            Text(appleStatusInstalled ? "Kiểm tra lại" : "Tải gói")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                } header: {
                    Text("Apple Translation (Offline trên iPad)")
                } footer: {
                    Text("Trên iPadOS 26/27, sau khi tải gói ngôn ngữ một lần, bạn có thể dịch hoàn toàn offline cả trong app lẫn trong Phím tắt.")
                }

                // MARK: Gemini API Config
                Section {
                    HStack {
                        Group {
                            if showAPIKey {
                                TextField("Dán Gemini API Key (AIza…)", text: $settings.geminiAPIKey)
                            } else {
                                SecureField("Dán Gemini API Key (AIza…)", text: $settings.geminiAPIKey)
                            }
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                        Button {
                            showAPIKey.toggle()
                        } label: {
                            Image(systemName: showAPIKey ? "eye.slash" : "eye")
                        }
                        .buttonStyle(.borderless)
                    }

                    Picker("Model Gemini", selection: $settings.geminiModel) {
                        ForEach(AppSettings.defaultGeminiModels, id: \.id) { model in
                            Text(model.label).tag(model.id)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Văn phong dịch truyện (Prompt)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        TextEditor(text: $settings.comicTonePrompt)
                            .frame(minHeight: 72)
                            .font(.caption)
                    }

                    Link(destination: URL(string: "https://aistudio.google.com/apikey")!) {
                        Label("Lấy Gemini API Key miễn phí tại Google AI Studio", systemImage: "arrow.up.right.square")
                    }
                } header: {
                    Text("Cấu hình Gemini AI (Tùy chọn)")
                } footer: {
                    Text("Key chỉ lưu cục bộ trên iPad của bạn. Để trống nếu chỉ muốn dùng Google Translate miễn phí hoặc Apple Offline.")
                }

                // MARK: Language
                Section("Ngôn ngữ nguồn") {
                    Picker("Dịch từ", selection: $settings.sourceLanguageCode) {
                        ForEach(SourceLanguageOption.all) { lang in
                            Text(lang.displayName).tag(lang.code)
                        }
                    }
                }

                // MARK: Comic Rendering Style
                Section {
                    Picker("Kiểu nền đè chữ", selection: $settings.overlayStyle) {
                        ForEach(OverlayStyle.allCases) { st in
                            Text(st.displayName).tag(st)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Cỡ chữ tiếng Việt")
                            Spacer()
                            Text("\(Int(settings.fontScale * 100))%")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $settings.fontScale, in: 0.75...1.35, step: 0.05)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Độ rộng vùng che chữ gốc")
                            Spacer()
                            Text(String(format: "%.1fx", settings.bubblePadding))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $settings.bubblePadding, in: 0.6...1.6, step: 0.1)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Độ nhạy gộp dòng thoại")
                            Spacer()
                            Text(String(format: "%.1fx", settings.groupAggressiveness))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $settings.groupAggressiveness, in: 0.6...1.5, step: 0.1)
                    }

                    Toggle("In hoa toàn bộ chữ truyện", isOn: $settings.upperCaseComicText)
                    Toggle("Hiện viền khung thoại (dễ căn chỉnh)", isOn: $settings.showBubbleBorder)

                    Button("Đặt lại hiển thị mặc định") {
                        settings.resetAppearanceDefaults()
                    }
                } header: {
                    Text("Hiển thị bong bóng truyện")
                }

                // MARK: Storage & Shortcuts
                Section("Lưu trữ & Phím tắt") {
                    Toggle("Lưu lịch sử trang đã dịch", isOn: $settings.saveHistory)
                    Toggle("Tự động lưu ảnh dịch vào thư viện Ảnh", isOn: $settings.autoSaveToPhotos)
                    Button {
                        showShortcutGuide = true
                    } label: {
                        Label("Hướng dẫn cài Phím tắt trên iPadOS", systemImage: "command.square")
                    }
                }

                // MARK: About
                Section {
                    HStack {
                        Text("Phiên bản")
                        Spacer()
                        Text("1.0.0 (Không quảng cáo)")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Cài đặt")
            .task(id: settings.sourceLanguageCode) {
                await refreshAppleStatus()
            }
            .translationTask(downloadConfig) { session in
                do {
                    try await session.prepareTranslation()
                    await refreshAppleStatus()
                } catch {
                    await MainActor.run {
                        appleStatusText = "Chưa tải được: \(error.localizedDescription)"
                        appleStatusInstalled = false
                    }
                }
                await MainActor.run {
                    downloadConfig = nil
                }
            }
            .sheet(isPresented: $showShortcutGuide) {
                ShortcutGuideView()
            }
        }
    }

    private func refreshAppleStatus() async {
        let status = await TranslationService.shared.checkAppleLanguageStatus(
            sourceCode: settings.sourceLanguage.code,
            targetCode: "vi"
        )
        await MainActor.run {
            switch status {
            case .installed:
                appleStatusText = "Đã cài đặt — sẵn sàng dịch offline ✓"
                appleStatusInstalled = true
            case .supported:
                appleStatusText = "Hỗ trợ — bấm “Tải gói” để dùng offline"
                appleStatusInstalled = false
            case .unsupported:
                appleStatusText = "Cặp ngôn ngữ này chưa hỗ trợ offline trên máy"
                appleStatusInstalled = false
            @unknown default:
                appleStatusText = "Không xác định trạng thái"
                appleStatusInstalled = false
            }
        }
    }
}
