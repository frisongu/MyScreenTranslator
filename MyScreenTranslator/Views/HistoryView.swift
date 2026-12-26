import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var history: HistoryStore

    @State private var selectedItem: ReaderSheetItem?
    @State private var showClearConfirm = false

    private let gridColumns = [
        GridItem(.adaptive(minimum: 160, maximum: 220), spacing: 14)
    ]

    var body: some View {
        NavigationStack {
            Group {
                if history.records.isEmpty {
                    ContentUnavailableView(
                        "Chưa có trang nào",
                        systemImage: "books.vertical",
                        description: Text("Ảnh bạn dịch trong app hoặc qua Phím tắt sẽ xuất hiện ở đây để đọc lại.")
                    )
                } else {
                    ScrollView {
                        LazyVGrid(columns: gridColumns, spacing: 14) {
                            ForEach(history.records) { rec in
                                Button {
                                    openRecord(rec)
                                } label: {
                                    HistoryTile(record: rec)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button {
                                        openRecord(rec)
                                    } label: {
                                        Label("Mở đọc", systemImage: "book.pages")
                                    }
                                    if let img = history.loadImage(filename: rec.translatedFilename) {
                                        Button {
                                            Task { try? await PipelineService.shared.saveToPhotos(img) }
                                        } label: {
                                            Label("Lưu vào Ảnh", systemImage: "square.and.arrow.down")
                                        }
                                    }
                                    Button(role: .destructive) {
                                        history.delete(rec)
                                    } label: {
                                        Label("Xóa", systemImage: "trash")
                                    }
                                }
                            }
                        }
                        .padding(18)
                    }
                    .background(Color(.systemGroupedBackground))
                }
            }
            .navigationTitle("Lịch sử dịch")
            .toolbar {
                if !history.records.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(role: .destructive) {
                            showClearConfirm = true
                        } label: {
                            Label("Xóa hết", systemImage: "trash")
                        }
                    }
                }
            }
            .confirmationDialog("Xóa toàn bộ lịch sử?", isPresented: $showClearConfirm, titleVisibility: .visible) {
                Button("Xóa tất cả", role: .destructive) {
                    history.clearAll()
                }
                Button("Hủy", role: .cancel) {}
            }
            .fullScreenCover(item: $selectedItem) { item in
                ImageComparisonView(
                    record: item.record,
                    originalImage: item.originalImage,
                    translatedImage: item.translatedImage
                )
                .environmentObject(settings)
                .environmentObject(history)
            }
        }
    }

    private func openRecord(_ rec: TranslationRecord) {
        guard let orig = history.loadImage(filename: rec.originalFilename),
              let trans = history.loadImage(filename: rec.translatedFilename) else {
            return
        }
        selectedItem = ReaderSheetItem(record: rec, originalImage: orig, translatedImage: trans)
    }
}

private struct HistoryTile: View {
    let record: TranslationRecord
    @EnvironmentObject private var history: HistoryStore

    private static let dateFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "vi_VN")
        f.unitsStyle = .abbreviated
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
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
                .frame(height: 210)
                .frame(maxWidth: .infinity)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                Text(record.engine.shortName)
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.black.opacity(0.65))
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
                    .padding(8)
            }

            HStack {
                Label("\(record.bubbleCount)", systemImage: "text.bubble")
                    .font(.caption.weight(.semibold))
                Spacer()
                Text(Self.dateFormatter.localizedString(for: record.createdAt, relativeTo: Date()))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(8)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
