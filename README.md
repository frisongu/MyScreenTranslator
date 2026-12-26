# My Screen Translator (iPadOS / iOS)

Ứng dụng dịch màn hình & truyện tranh **Anh → Việt** miễn phí, **không quảng cáo**, tối ưu cho **iPadOS 27.2.1** (tương thích iOS/iPadOS 18+).  
Hoạt động theo cơ chế giống **EZ Screen Translator**: quét chữ bằng Apple Vision OCR → tự gộp các dòng trong cùng bong bóng thoại → dịch → tự lấy màu nền và vẽ chữ tiếng Việt đè gọn gàng đúng vị trí gốc.

---

## Tính năng chính

- **3 chế độ dịch linh hoạt (chọn trong Cài đặt):**
  1. **Miễn phí (Google Translate):** Không cần API key, chạy nhanh trong Phím tắt.
  2. **Apple Translation (Offline trên máy):** Tải gói Anh & Việt một lần là dịch hoàn toàn offline (cả trong app lẫn Phím tắt trên iPadOS 26/27).
  3. **Gemini AI (Tùy chọn):** Dán API key miễn phí từ [Google AI Studio](https://aistudio.google.com/apikey) — đọc cả trang truyện cùng lúc để dịch thoại, tiếng lóng và xưng hô cực kỳ tự nhiên. (Mặc định `gemini-3.5-flash-lite`).
- **Tối ưu cho truyện tranh tiếng Anh:**
  - Gộp dòng thông minh theo bong bóng thoại (Union-Find + nối từ bị gạch nối + chuẩn hóa chữ IN HOA).
  - Tự động dò màu nền trung vị quanh khung thoại (né viền mực đen).
  - Tự co giãn cỡ chữ tiếng Việt bo tròn (SF Rounded) vừa khít bong bóng.
- **Trình đọc toàn màn hình trên iPad:** Phóng to/kéo mượt, **nhấn giữ** để xem ngay bản gốc tiếng Anh, mở danh sách lời thoại để chỉnh sửa & vẽ lại ngay lập tức, đổi nhanh kiểu nền hoặc dịch lại bằng bộ máy khác.
- **Hỗ trợ Phím tắt (App Intents):** Hai hành động sẵn trong app **Phím tắt (Shortcuts)**:
  - **Dịch ảnh màn hình** (trả về ảnh PNG đã dịch ngay tại chỗ).
  - **Dịch và mở xem ảnh** (dịch xong mở thẳng trình đọc phóng to/so sánh).

---

## Cách build file `.ipa` miễn phí (Không cần máy Mac)

1. Tạo một repository mới trên [GitHub](https://github.com/new) (đặt tên ví dụ `MyScreenTranslator`, để **Public** để dùng máy ảo macOS miễn phí).
2. Tải toàn bộ thư mục mã nguồn này lên repo (nhánh `main`).
3. Vào tab **Actions** trên GitHub → workflow **Build Unsigned IPA** sẽ tự động chạy bằng **Xcode trên macOS 26** (mất khoảng 2–4 phút).
4. Khi chạy xong (dấu tick xanh), kéo xuống mục **Artifacts** và tải về **`MyScreenTranslator-iOS-IPA`** → giải nén để lấy file **`MyScreenTranslator.ipa`**.

---

## Cách cài file `.ipa` lên iPadOS 27.2.1

### Cách khuyên dùng: **SideStore** (gia hạn không dây ngay trên iPad)
1. Cài SideStore từ máy tính Windows **một lần duy nhất** (làm theo hướng dẫn chính thức tại `sidestore.io`).
2. Tải file `MyScreenTranslator.ipa` về app **Tệp (Files)** trên iPad.
3. Mở **SideStore** → tab **My Apps** → bấm dấu **`+`** → chọn **`MyScreenTranslator.ipa`**.
4. Với Apple ID miễn phí, mỗi 7 ngày chỉ cần bấm **Refresh** trong SideStore (qua Wi-Fi, không cần cắm máy tính nữa).

### Cách thay thế: **Sideloadly** hoặc **AltStore** (Windows)
- Kéo thả file `MyScreenTranslator.ipa` vào Sideloadly trên Windows, đăng nhập Apple ID miễn phí → bấm **Start**. Cứ 7 ngày cắm cáp/Wi-Fi sync lại 1 lần.

*(Lưu ý: Khi mở app lần đầu, vào **Cài đặt → Cài đặt chung → Quản lý VPN & thiết bị** trên iPad để bấm **Tin cậy** chứng chỉ nhà phát triển của Apple ID bạn dùng.)*

---

## Cách tạo nút dịch 1 chạm giống EZ Screen Translator (trên iPadOS)

1. Mở app **Phím tắt (Shortcuts)** → bấm **`+`** tạo phím tắt mới.
2. Thêm **Chụp ảnh màn hình (Take Screenshot)**.
3. Tìm **My Screen Translator** → chọn **Dịch ảnh màn hình** (hoặc **Dịch và mở xem ảnh**).
4. Nếu chọn *Dịch ảnh màn hình*, thêm bước cuối là **Xem nhanh (Quick Look)**.
5. Vào **Cài đặt iPad → Trợ năng → Cảm ứng → AssistiveTouch** → Bật → chọn **Chạm đúp** (hoặc **Nhấn giữ**) → gán phím tắt vừa tạo.
6. Khi đang đọc truyện, chỉ cần **chạm đúp vào nút tròn nổi** trên màn hình là dịch đè ngay tức thì!

---

## Cấu trúc dự án

```text
MyScreenTranslator/
├── project.yml                         # Cấu hình XcodeGen (Universal iPhone + iPad)
├── .github/workflows/build-ipa.yml     # Build tự động file .ipa trên macos-26
├── scripts/generate_icon.py            # Script tạo icon 1024x1024
└── MyScreenTranslator/
    ├── App/                            # Entry point, Info.plist, Assets & AppIcon
    ├── Models/                         # ComicModels, AppSettings
    ├── Services/                       # OCR (Vision), BubbleGrouper, TranslationService, OverlayRenderer, Pipeline, HistoryStore, DeepLinkBridge
    ├── Intents/                        # AppIntents & AppShortcutsProvider
    └── Views/                          # Home, ImageComparison, History, Settings, ShortcutGuide
```
