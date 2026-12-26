import SwiftUI

struct ShortcutGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Dùng 1 chạm như EZ Screen Translator")
                            .font(.title2.bold())
                        Text("Trên iPadOS 27.2.1, bạn kết hợp app Phím tắt (Shortcuts) với nút nổi AssistiveTouch hoặc Trung tâm điều khiển để dịch ngay màn hình đang đọc truyện.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    guideCard(
                        badge: "CÁCH 1 — KHUYÊN DÙNG",
                        title: "Tạo Phím tắt “Dịch nhanh tại chỗ”",
                        steps: [
                            "Mở app Phím tắt (Shortcuts) → bấm dấu + để tạo phím tắt mới.",
                            "Thêm hành động: Chụp ảnh màn hình (Take Screenshot).",
                            "Tìm My Screen Translator → chọn “Dịch ảnh màn hình”.",
                            "Đảm bảo đầu vào là “Ảnh màn hình” vừa chụp.",
                            "Thêm hành động cuối: Xem nhanh (Quick Look) để ảnh dịch hiện đè lên màn hình ngay tức thì."
                        ]
                    )

                    guideCard(
                        badge: "CÁCH 2 — ĐỌC TRUYỆN PHÓNG TO",
                        title: "Dịch & mở trình đọc so sánh",
                        steps: [
                            "Bước 1: Chụp ảnh màn hình (Take Screenshot).",
                            "Bước 2: Chọn “Dịch và mở xem ảnh” của My Screen Translator.",
                            "Khi chạy xong, app sẽ tự mở chế độ phóng to, nhấn giữ để so sánh bản gốc tiếng Anh và chỉnh sửa thoại."
                        ]
                    )

                    guideCard(
                        badge: "BƯỚC QUAN TRỌNG TRÊN IPAD",
                        title: "Gán nút tròn nổi AssistiveTouch",
                        steps: [
                            "Mở Cài đặt → Trợ năng → Cảm ứng → AssistiveTouch → Bật.",
                            "Chọn tác vụ “Chạm đúp” (Double-Tap) hoặc “Nhấn giữ” (Long Press).",
                            "Cuộn xuống phần Phím tắt → chọn phím tắt “Dịch nhanh tại chỗ” vừa tạo.",
                            "Từ giờ khi đọc truyện, chỉ cần chạm đúp vào nút tròn nổi trên màn hình là dịch ngay!"
                        ]
                    )

                    guideCard(
                        badge: "MẸO THÊM",
                        title: "Trung tâm điều khiển & Bàn phím",
                        steps: [
                            "Vuốt góc trên phải mở Control Center → bấm dấu + → Thêm điều khiển → Phím tắt → chọn phím tắt dịch của bạn.",
                            "Nếu dùng bàn phím rời cho iPad: vào Cài đặt → Trợ năng → Bàn phím → Truy cập bàn phím đầy đủ để gán tổ hợp phím tắt."
                        ]
                    )
                }
                .padding(20)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Hướng dẫn Phím tắt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Xong") { dismiss() }
                        .bold()
                }
            }
        }
    }

    private func guideCard(badge: String, title: String, steps: [String]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(badge)
                .font(.caption2.bold())
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.accentColor.opacity(0.14))
                .foregroundStyle(Color.accentColor)
                .clipShape(Capsule())

            Text(title)
                .font(.headline)

            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(steps.enumerated()), id: \.offset) { idx, step in
                    HStack(alignment: .top, spacing: 10) {
                        Text("\(idx + 1)")
                            .font(.caption2.bold())
                            .foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background(Color.accentColor)
                            .clipShape(Circle())
                            .padding(.top, 1)

                        Text(step)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
