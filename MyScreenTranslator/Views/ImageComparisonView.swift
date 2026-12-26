import SwiftUI

struct ImageComparisonView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var history: HistoryStore

    @State var record: TranslationRecord
    let originalImage: UIImage
    @State var translatedImage: UIImage

    @State private var showOriginal = false
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    @State private var showBubbleInspector = false
    @State private var showSaveAlert = false
    @State private var saveMessage = ""
    @State private var isRetranslating = false
    @State private var localStyle: OverlayStyle?

    private var activeStyle: OverlayStyle {
        localStyle ?? settings.overlayStyle
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                GeometryReader { geo in
                    let displayedImage = showOriginal ? originalImage : translatedImage
                    Image(uiImage: displayedImage)
                        .resizable()
                        .scaledToFit()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .scaleEffect(scale)
                        .offset(offset)
                        .gesture(
                            MagnificationGesture()
                                .onChanged { value in
                                    let delta = value / lastScale
                                    lastScale = value
                                    scale = min(max(scale * delta, 1.0), 5.0)
                                }
                                .onEnded { _ in
                                    lastScale = 1.0
                                    if scale <= 1.02 {
                                        withAnimation(.spring(response: 0.25)) {
                                            scale = 1.0
                                            offset = .zero
                                            lastOffset = .zero
                                        }
                                    }
                                }
                        )
                        .simultaneousGesture(
                            DragGesture()
                                .onChanged { value in
                                    guard scale > 1.01 else { return }
                                    offset = CGSize(
                                        width: lastOffset.width + value.translation.width,
                                        height: lastOffset.height + value.translation.height
                                    )
                                }
                                .onEnded { _ in
                                    lastOffset = offset
                                }
                        )
                        .onTapGesture(count: 2) {
                            withAnimation(.spring(response: 0.25)) {
                                if scale > 1.1 {
                                    scale = 1.0
                                    offset = .zero
                                    lastOffset = .zero
                                } else {
                                    scale = 2.2
                                }
                            }
                        }
                        .onLongPressGesture(minimumDuration: 0.2, pressing: { pressing in
                            showOriginal = pressing
                        }, perform: {})
                }

                // Bottom floating pill toolbar
                VStack {
                    if isRetranslating {
                        HStack(spacing: 8) {
                            ProgressView().tint(.white)
                            Text("Đang dịch lại…")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial.opacity(0.95))
                        .clipShape(Capsule())
                        .padding(.top, 12)
                    }

                    Spacer()

                    bottomControlBar
                        .padding(.horizontal, 16)
                        .padding(.bottom, 16)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Label("Đóng", systemImage: "xmark.circle.fill")
                    }
                }

                ToolbarItem(placement: .principal) {
                    Picker("Chế độ xem", selection: $showOriginal) {
                        Text("Tiếng Việt").tag(false)
                        Text("Bản gốc").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 190)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        ShareLink(
                            item: Image(uiImage: translatedImage),
                            preview: SharePreview("Trang truyện đã dịch", image: Image(uiImage: translatedImage))
                        ) {
                            Image(systemName: "square.and.arrow.up")
                        }

                        Menu {
                            Section("Đổi kiểu nền đè") {
                                ForEach(OverlayStyle.allCases) { st in
                                    Button {
                                        localStyle = st
                                        rerenderCurrentBubbles(style: st)
                                    } label: {
                                        Label(st.displayName, systemImage: activeStyle == st ? "checkmark" : "paintpalette")
                                    }
                                }
                            }
                            Section("Dịch lại bằng") {
                                ForEach(TranslationEngine.allCases) { eng in
                                    Button {
                                        Task { await retranslate(with: eng) }
                                    } label: {
                                        Label(eng.shortName, systemImage: eng.iconName)
                                    }
                                }
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                    }
                }
            }
            .sheet(isPresented: $showBubbleInspector) {
                BubbleInspectorSheet(
                    bubbles: $record.bubbles,
                    onApplyChanges: {
                        rerenderCurrentBubbles(style: activeStyle)
                    }
                )
            }
            .alert("Thông báo", isPresented: $showSaveAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(saveMessage)
            }
        }
    }

    private var bottomControlBar: some View {
        HStack(spacing: 12) {
            Button {
                showBubbleInspector = true
            } label: {
                Label("\(record.bubbleCount) thoại", systemImage: "list.bullet.rectangle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.white.opacity(0.16))
                    .clipShape(Capsule())
            }

            Spacer()

            Text("Nhấn giữ để xem gốc")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.72))

            Spacer()

            Button {
                Task {
                    do {
                        try await PipelineService.shared.saveToPhotos(translatedImage)
                        saveMessage = "Đã lưu trang truyện tiếng Việt vào thư viện Ảnh!"
                    } catch {
                        saveMessage = "Không thể lưu ảnh: \(error.localizedDescription)"
                    }
                    showSaveAlert = true
                }
            } label: {
                Label("Lưu ảnh", systemImage: "square.and.arrow.down.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.accentColor)
                    .clipShape(Capsule())
            }
        }
        .padding(10)
        .background(.black.opacity(0.65))
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
        .frame(maxWidth: 640)
    }

    private func rerenderCurrentBubbles(style: OverlayStyle) {
        let updated = OverlayRenderer.rerender(
            baseImage: originalImage,
            translatedBubbles: record.bubbles,
            style: style,
            fontScale: settings.fontScale,
            showBubbleBorder: settings.showBubbleBorder,
            upperCaseComicText: settings.upperCaseComicText
        )
        translatedImage = updated
        history.update(record: record, newTranslatedImage: updated)
    }

    private func retranslate(with engine: TranslationEngine) async {
        await MainActor.run { isRetranslating = true }
        do {
            let texts = record.bubbles.map(\.originalText)
            let res = try await TranslationService.shared.translateBatch(
                texts,
                source: settings.sourceLanguage,
                settings: settings,
                overrideEngine: engine
            )
            var updatedBubbles = record.bubbles
            for idx in updatedBubbles.indices {
                if idx < res.results.count {
                    updatedBubbles[idx].translatedText = res.results[idx]
                }
            }
            let updatedImage = OverlayRenderer.rerender(
                baseImage: originalImage,
                translatedBubbles: updatedBubbles,
                style: activeStyle,
                fontScale: settings.fontScale,
                showBubbleBorder: settings.showBubbleBorder,
                upperCaseComicText: settings.upperCaseComicText
            )
            await MainActor.run {
                record.bubbles = updatedBubbles
                translatedImage = updatedImage
                history.update(record: record, newTranslatedImage: updatedImage)
                isRetranslating = false
            }
        } catch {
            await MainActor.run {
                isRetranslating = false
                saveMessage = error.localizedDescription
                showSaveAlert = true
            }
        }
    }
}

private struct BubbleInspectorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var bubbles: [TranslatedBubble]
    let onApplyChanges: () -> Void

    @State private var copiedID: UUID?

    var body: some View {
        NavigationStack {
            List {
                ForEach(bubbles.indices, id: \.self) { idx in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Thoại #\(idx + 1)")
                                .font(.caption.bold())
                                .foregroundStyle(Color.accentColor)
                            Spacer()
                            Button {
                                UIPasteboard.general.string = bubbles[idx].translatedText
                                copiedID = bubbles[idx].id
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                                    if copiedID == bubbles[idx].id { copiedID = nil }
                                }
                            } label: {
                                Label(copiedID == bubbles[idx].id ? "Đã chép" : "Chép", systemImage: copiedID == bubbles[idx].id ? "checkmark" : "doc.on.doc")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderless)
                        }

                        Text(bubbles[idx].originalText)
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        TextField("Bản dịch tiếng Việt", text: $bubbles[idx].translatedText, axis: .vertical)
                            .textFieldStyle(.roundedBorder)
                            .font(.subheadline)
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("Chỉnh sửa lời thoại")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Đóng") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Áp dụng & Vẽ lại") {
                        onApplyChanges()
                        dismiss()
                    }
                    .bold()
                }
            }
        }
    }
}
