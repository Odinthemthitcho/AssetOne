# Hướng dẫn Đóng góp Mã nguồn (Contributing Guide)

Cảm ơn bạn đã quan tâm và đóng góp cho dự án **AssetOne – Ứng dụng Quản lý Tài sản Số và Danh mục Đầu tư của Khách hàng** (*Nhóm 9 – Học phần Lập trình Di động `261IS26A01`, Khoa Công nghệ Thông tin và Kinh tế số, Học viện Ngân hàng*).

Tài liệu này quy định quy trình làm việc nhóm, tiêu chuẩn chất lượng mã nguồn và các cổng kiểm định bắt buộc trước khi hợp nhất mã vào nhánh chính `main`.

---

## 1. Quy trình Nhánh và Quản lý Phiên bản

1. **Nhánh chính (`main`):** Luôn ở trạng thái ổn định, biên dịch thành công ra gói cài đặt Android APK và vượt qua 100% các bài kiểm thử trên **GitHub Actions CI/CD**.
2. **Nhánh tính năng / sửa lỗi:** Khi triển khai hạng mục mới, tạo nhánh riêng từ `main` theo quy ước đặt tên rõ ràng:
   - `feat/<ten-chuc-nang>` — Bổ sung chức năng hoặc màn hình nghiệp vụ mới (ví dụ: `feat/portfolio-cloud-backup`).
   - `fix/<mo-ta-loi>` — Khắc phục lỗi giao diện, số liệu hoặc API (ví dụ: `fix/emulator-api-port`).
   - `test/<pham-vi>` — Bổ sung kiểm thử đơn vị, kiểm thử giao diện hoặc kiểm thử tích hợp API.
   - `docs/<noi-dung>` — Cập nhật tài liệu kỹ thuật, lược đồ hoặc hướng dẫn cài đặt.

---

## 2. Quy ước Thông điệp Commit (Conventional Commits)

Mỗi commit cần ngắn gọn, mô tả đúng một thay đổi nguyên tử và tuân theo định dạng:

```text
<loại>(<phạm-vi>): <mô tả ngắn gọn bằng tiếng Việt hoặc tiếng Anh>
```

**Ví dụ hợp lệ:**
- `feat(auth): bổ sung luồng đặt lại mật khẩu bằng mã xác minh OTP một lần`
- `feat(portfolio): cài đặt mã hóa sao lưu đám mây AES-256-GCM gắn AAD`
- `fix(overview): đồng bộ phông chữ hiển thị số tiền biến động trên tab Giao dịch`
- `ci(actions): ghim phiên bản Flutter 3.44.9 và Temurin JDK 21 cho pipeline`

---

## 3. Tiêu chuẩn Kỹ thuật & Chính sách Bảo mật

- **Chính xác số học tài chính:** Tuyệt đối **không** dùng kiểu số thực dấu phẩy động (`double`) để cộng trừ trực tiếp số dư tiền tệ VND. Mọi phép tính giá trị tài sản, tỷ lệ đồng sở hữu, lãi/lỗ và dư nợ phải đi qua `PortfolioAmounts` và `PortfolioDecimal` (`BigInt`).
- **Phân quyền & Cô lập dữ liệu:** Mọi tuyến API riêng tư trong `backend/src/routes/` bắt buộc đi qua middleware `requireAuth` và chỉ lấy định danh người dùng từ `req.auth.userId` (không tin cậy `userId` gửi từ body/query của client).
- **Bảo mật cấu hình & Khóa bí mật:**
  - Không bao giờ đẩy tệp `.env`, khóa `JWT_SECRET`, `PORTFOLIO_KEY`, mật khẩu ứng dụng SMTP hay tệp khóa ký `.jks` lên GitHub.
  - Chỉ cập nhật khóa mẫu không nhạy cảm trong `backend/.env.example`.

---

## 4. Cổng Kiểm định Chất lượng Trước khi Tạo Pull Request

Trước khi mở Pull Request vào nhánh `main`, thành viên cần chạy đầy đủ các bước kiểm tra cục bộ sau và đảm bảo mã thoát bằng `0`:

### Kiểm định tầng Ứng dụng Di động (Flutter / Dart)
```powershell
flutter pub get
dart format --output=none --set-exit-if-changed lib test integration_test
dart analyze --fatal-infos lib test integration_test
flutter test
```

### Kiểm định tầng Máy chủ (Node.js / Express / SQL)
```powershell
cd backend
npm test
cd ..
node docs/testing/scripts/live_api_probe.mjs
```

---

## 5. Quy trình Duyệt Pull Request (Code Review)

1. Mở **Pull Request** hướng vào nhánh `main`, ghi rõ mục tiêu thay đổi, danh sách màn hình/API bị ảnh hưởng và ảnh chụp minh chứng (nếu thay đổi giao diện).
2. Chờ đường ống **AssetOne Pro CI/CD** trên GitHub Actions hoàn tất xanh cả **4/4 Job** (`flutter-tests`, `backend-api-tests`, `android-build-check`, `ci-summary`).
3. Trưởng nhóm hoặc thành viên phụ trách phân hệ liên quan kiểm tra chéo (review) trước khi hợp nhất (*Squash and merge* hoặc *Merge pull request*).
