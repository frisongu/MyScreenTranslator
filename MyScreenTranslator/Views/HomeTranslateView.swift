import SwiftUI
import PhotosUI
import Translation

struct HomeTranslateView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var bridge: DeepLinkBridge

    @State private var selectedItem: PhotosPickerItem?
    @State private var isProcessing = false
    @State private var currentStage: TranslationStage = .idle
    @State private var errorMessage: String?
    @State private var showError = false
    @State private var showShortcutGuide = false

    @State private var activeRecord: TranslationRecord?
    @State private var activeOriginalImage: UIImage?
    @State private var activeTranslatedImage: UIImage?

    // Used for SwiftUI .translationTask fallback on iPadOS 18–25 when Apple Offline is selected.
    @State private var pendingAppleImage: UIImage?
    @State private var appleTaskConfig: TranslationSession.Configuration?

    private var readerPresentationBinding: Binding<ReaderSheetItem?> {
        Binding(
            get: {
                guard let rec = activeRecord,
                      let orig = activeOriginalImage,
                      let trans = activeTranslatedImage else {
                    return nil
                }
                return ReaderSheetItem(record: rec, originalImage: orig, translatedImage: trans)
            },
            set: { newVal in
                if newVal == nil {
                    activeRecord = nil
                    activeOriginalImage = nil
                    activeTranslatedImage = nil
                }
            }
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    heroHeaderCard
                    actionButtonsSection

                    if isProcessing {
                        progressCard
                    }

                    quickShortcutBanner

                    if !history.records.isEmpty {
                        recentTranslationsSection
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .frame(maxWidth: 920)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("My Screen Translator")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showShortcutGuide = true
                    } label: {
                        Label("Phím tắt", systemImage: "command.square")
                    }
                }
            }
            .onChange(of: selectedItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    await handlePickedPhoto(newItem)
                    selectedItem = nil
                }
            }
            .onChange(of: bridge.pendingRecordID) { _, newID in
                guard let id = newID else { return }
                openSavedRecord(id: id)
                bridge.pendingRecordID = nil
            }
            .onAppear {
                if let id = bridge.pendingRecordID {
                    openSavedRecord(id: id)
                    bridge.pendingRecordID = nil
                }
            }
            .fullScreenCover(item: readerPresentationBinding) { item in
                ImageComparisonView(
                    record: item.record,
                    originalImage: item.originalImage,
                    translatedImage: item.translatedImage
                )
                .environmentObject(settings)
                .environmentObject(history)
            }
            .sheet(isPresented: $showShortcutGuide) {
                ShortcutGuideView()
            }
            .alert("Không thể dịch ảnh", isPresented: $showError) {
                Button("Đóng", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "Đã xảy ra lỗi không xác định.")
            }
            .translationTask(appleTaskConfig) { session in
                guard let imageToTranslate = pendingAppleImage else { return }
                pendingAppleImage = nil
                appleTaskConfig = nil
                do {
                    try await session.prepareTranslation()
                    let res = try await PipelineService.shared.processWithAppleSession(
                        image: imageToTranslate,
                        session: session,
                        settings: settings
                    ) { stage in
                        Task { @MainActor in
                            self.currentStage = stage
                        }
                    }
                    await MainActor.run {
                        self.activeRecord = res.record
                        self.activeOriginalImage = res.originalImage
                        self.activeTranslatedImage = res.translatedImage
                        self.isProcessing = false
                        self.currentStage = .idle
                    }
                } catch {
                    await MainActor.run {
                        self.isProcessing = false
                        self.currentStage = .idle
                        self.errorMessage = error.localizedDescription
                        self.showError = true
                    }
                }
            }
        }
    }

    private var heroHeaderCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.24, green: 0.34, blue: 0.90), Color(red: 0.56, green: 0.32, blue: 0.96)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 56, height: 56)
                    Image(systemName: "text.bubble.fill")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Dịch truyện tranh tức thì")
                        .font(.title3.bold())
                    Text("Không quảng cáo • Miễn phí • Hỗ trợ Phím tắt iPadOS")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Divider()

            HStack(spacing: 10) {
                Label(settings.sourceLanguage.displayName + " → Tiếng Việt", systemImage: "arrow.left.arrow.right")
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.accentColor.opacity(0.12))
                    .foregroundStyle(Color.accentColor)
                    .clipShape(Capsule())

                Label(settings.effectiveEngine.shortName, systemImage: settings.effectiveEngine.iconName)
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color(.tertiarySystemFill))
                    .clipShape(Capsule())

                Spacer()

                if settings.engine == .geminiAI && settings.geminiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("Chưa có key → dùng Google")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }
            }
        }
        .padding(18)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var actionButtonsSection: some View {
        let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]
        return LazyVGrid(columns: columns, spacing: 14) {
            PhotosPicker(selection: $selectedItem, matching: .images, photoLibrary: .shared()) {
                actionTile(
                    title: "Chọn ảnh truyện",
                    subtitle: "Từ thư viện Ảnh",
                    icon: "photo.on.rectangle.angled",
                    colors: [Color(red: 0.25, green: 0.39, blue: 0.96), Color(red: 0.36, green: 0.54, blue: 1.0)]
                )
            }
            .buttonStyle(.plain)
            .disabled(isProcessing)

            Button {
                pasteAndTranslate()
            } label: {
                actionTile(
                    title: "Dán từ Clipboard",
                    subtitle: "Ảnh vừa copy / chụp",
                    icon: "doc.on.clipboard.fill",
                    colors: [Color(red: 0.48, green: 0.30, blue: 0.92), Color(red: 0.68, green: 0.36, blue: 0.95)]
                )
            }
            .buttonStyle(.plain)
            .disabled(isProcessing)
        }
    }

    private func actionTile(title: String, subtitle: String, icon: String, colors: [Color]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.white)
                .padding(10)
                .background(.white.opacity(0.18))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: colors[0].opacity(0.24), radius: 10, y: 4)
    }

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                ProgressView()
                Text(currentStage.rawValue)
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text("\(Int(currentStage.progressFraction * 100))%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: currentStage.progressFraction)
                .tint(.accentColor)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var quickShortcutBanner: some View {
        Button {
            showShortcutGuide = true
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "hand.tap.fill")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 44, height: 44)
                    .background(Color.accentColor.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text("Tạo nút dịch nổi như EZ Screen Translator")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("Kết hợp Phím tắt + AssistiveTouch trên iPadOS để chạm 1 lần dịch ngay màn hình đang đọc.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var recentTranslationsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Gần đây")
                    .font(.headline)
                Spacer()
                Button("Xem tất cả") {
                    bridge.activeTab = 1
                }
                .font(.subheadline)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(history.records.prefix(6)) { rec in
                        Button {
                            openRecord(rec)
                        } label: {
                            RecentRecordCard(record: rec)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func handlePickedPhoto(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                await MainActor.run {
                    errorMessage = "Không thể mở ảnh đã chọn."
                    showError = true
                }
                return
            }
            await runTranslation(on: image)
        } catch {
            await MainActor.run {
                errorMessage = error.localizedDescription
                showError = true
            }
        }
    }

    private func pasteAndTranslate() {
        guard let image = UIPasteboard.general.image else {
            errorMessage = "Clipboard hiện chưa có hình ảnh. Hãy sao chép ảnh chụp màn hình hoặc trang truyện trước rồi thử lại."
            showError = true
            return
        }
        Task {
            await runTranslation(on: image)
        }
    }

    private func runTranslation(on image: UIImage) async {
        await MainActor.run {
            isProcessing = true
            currentStage = .preparingImage
        }

        // If user selected Apple Offline on iOS 18–25, route through SwiftUI .translationTask.
        if settings.effectiveEngine == .appleOffline {
            if #available(iOS 26.0, *) {
                // Direct session works; if pack isn't installed we prompt via SwiftUI .translationTask below.
                let status = await TranslationService.shared.checkAppleLanguageStatus(
                    sourceCode: settings.sourceLanguage.code,
                    targetCode: "vi"
                )
                if status != .installed {
                    await MainActor.run {
                        pendingAppleImage = image
                        appleTaskConfig = TranslationSession.Configuration(
                            source: Locale.Language(identifier: settings.sourceLanguage.code),
                            target: Locale.Language(identifier: "vi")
                        )
                    }
                    return
                }
            } else {
                await MainActor.run {
                    pendingAppleImage = image
                    appleTaskConfig = TranslationSession.Configuration(
                        source: Locale.Language(identifier: settings.sourceLanguage.code),
                        target: Locale.Language(identifier: "vi")
                    )
                }
                return
            }
        }

        do {
            let result = try await PipelineService.shared.process(
                image: image,
                settings: settings
            ) { stage in
                Task { @MainActor in
                    self.currentStage = stage
                }
            }

            await MainActor.run {
                self.activeRecord = result.record
                self.activeOriginalImage = result.originalImage
                self.activeTranslatedImage = result.translatedImage
                self.isProcessing = false
                self.currentStage = .idle
            }
        } catch {
            await MainActor.run {
                self.isProcessing = false
                self.currentStage = .idle
                self.errorMessage = error.localizedDescription
                self.showError = true
            }
        }
    }

    private func openSavedRecord(id: UUID) {
        history.reload()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            if let rec = history.records.first(where: { $0.id == id }) {
                openRecord(rec)
            }
        }
    }

    private func openRecord(_ record: TranslationRecord) {
        guard let orig = history.loadImage(filename: record.originalFilename),
              let trans = history.loadImage(filename: record.translatedFilename) else {
            return
        }
        activeRecord = record
        activeOriginalImage = orig
        activeTranslatedImage = trans
    }
}

struct ReaderSheetItem: Identifiable {
    let id = UUID()
    let record: TranslationRecord
    let originalImage: UIImage
    let translatedImage: UIImage
}

private struct RecentRecordCard: View {
    let record: TranslationRecord
    @EnvironmentObject private var history: HistoryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Group {
                if let img = history.loadImage(filename: record.translatedFilename) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                } else {
                    Color(.tertiarySystemFill)
                        .overlay(Image(systemName: "photo").foregroundStyle(.secondary))
                }
            }
            .frame(width: 118, height: 156)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack(spacing: 4) {
                Text("\(record.bubbleCount) thoại")
                    .font(.caption2.weight(.semibold))
                Spacer()
                Text(record.engine.shortName)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 118)
        }
        .padding(8)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
