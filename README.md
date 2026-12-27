# VinFast Lux A2.0 — CarPlay Cockpit UI & Simulator

Tùy biến giao diện chia màn hình Apple CarPlay chuẩn màn hình zin **10.4" (768×1024 / vùng CarPlay 16:9 768×432)** cho **VinFast Lux A2.0**.

## Cấu trúc thư mục
- `simulator/` — Web Simulator mô phỏng màn hình VinFast Lux A2.0 chạy trực tiếp trên trình duyệt Windows (`index.html`).
- `hobang_ios/` — Mã nguồn Tweak iOS Jailbreak (`Objective-C / Logos`), kèm sẵn gói cài nhanh `packages/HoBang_SoftUI_v1.6.0_arm64_Rootless.deb` (tương thích iPhone 6s–X `arm64` iOS 15–18 Rootless).
- `.github/workflows/build-ios.yml` — Workflow GitHub Actions tự động biên dịch cả 2 gói `.deb`:
  - `HoBang_iOS_Rootless_Sileo.deb` (`arm64` + `arm64e`, dùng cho Dopamine / palera1n rootless)
  - `HoBang_iOS_Rootful_Sileo.deb` (`arm64` + `arm64e`, dùng cho checkra1n / unc0ver / Taurine / palera1n rootful)

## Điểm mới giao diện Lux A2.0 OEM
- Nền **VinFast Midnight Cobalt** đồng bộ thanh chữ V và dải LED điều hòa đáy màn hình.
- **Auto-fade tiêu đề ô** giữ mặt bản đồ/video sạch sẽ khi lái xe, chạm vào ô để hiện lại.
- **Dock tối giản chuẩn CarPlay** với icon squircle bo mềm và chấm phát sáng báo ứng dụng đang mở.
- **Thẻ Nhạc Kính Mờ (`com.hobang.mediawidget`)** hiển thị bìa album + nút điều khiển `⏮ / ▶-⏸ / ⏭` qua `MediaRemote`.
- Nhóm **4 bố cục khuyên dùng cho Lux A2.0** trong menu chia màn hình (vẫn giữ đủ 10 chế độ chia).
