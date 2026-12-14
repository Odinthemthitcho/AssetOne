# AssetOne Pro

Ứng dụng Flutter tiếng Việt để theo dõi danh mục tài sản, tài khoản tiền, thu chi và dư nợ. Sổ được lưu trên thiết bị, có tùy chọn sao lưu qua API Node.js và SQL Server. Bản phát triển hỗ trợ **Dùng ngay trên máy** và **Xem dữ liệu mẫu**.

## Chạy ứng dụng

1. Mở thư mục `AssetOne_Pro` trong Android Studio. Thư mục cần có `pubspec.yaml`, `lib/` và `android/`.
2. Mở **Device Manager**, khởi động một Android Emulator, rồi chọn thiết bị trong thanh công cụ.
3. Chạy `Chay_AssetOne.cmd` với Android Emulator hoặc dùng lệnh bên dưới. Sau phần giới thiệu, chọn **Dùng ngay trên máy**. Đăng ký hoặc đăng nhập để dùng sao lưu và dữ liệu nguồn ngoài.

Nếu chạy từ PowerShell, mở terminal ngay trong thư mục chứa `pubspec.yaml`.

```powershell
flutter pub get
flutter devices
flutter run --dart-define-from-file=config/development.json
```

Thư mục có dấu tiếng Việt có thể gây lỗi với Gradle trên Windows. Có thể dùng trình mở Android Studio đi kèm hoặc giải nén mã nguồn vào thư mục ngắn như `C:\Dev\AssetOne`.

## Các thao tác chính

- Mở **Tài khoản** từ biểu tượng ví để thêm tài khoản, ghi nhận nạp, rút, chuyển nội bộ và chọn tài khoản chính.
- Bấm **+** hoặc mở một nhóm tài sản từ tổng quan. Có 14 biểu mẫu cho 13 loại tài sản và khoản nợ. Trong chi tiết hồ sơ có thao tác phù hợp với loại đang xem như mua, bán, định giá, trả nợ hoặc tất toán sổ tiền gửi.
- **Giao dịch** có tìm kiếm và lọc dòng tiền. **Thị trường** hiển thị định giá đã lưu và thời điểm ghi nhận. **Cá nhân** có tùy chọn ẩn số dư. Mục **Nhắc hạn** lấy các mốc đã nhập trong hồ sơ.
- Trên Android, chọn chứng từ PDF, PNG hoặc JPG và mở lại từ chi tiết hồ sơ. Ứng dụng lưu quyền đọc tệp do Android cấp, nên tệp cần còn ở nơi lưu ban đầu.
- Ô tô và bất động sản có **Tra giá tham khảo**. Chi tiết cổ phiếu/ETF có **Xem giá trực tiếp**. Các nguồn và điều kiện kích hoạt nằm trong [API_COVERAGE.md](API_COVERAGE.md).
- **Ngân sách** có mục tiêu tiết kiệm tháng. **Tài sản khác → Khoản phải thu** ghi gốc còn phải thu và chuyển gốc thu hồi vào tài khoản nhận tiền.

Tài sản ròng bằng tổng giá trị tài khoản tiền và tài sản theo phần sở hữu, trừ dư nợ gốc. Chuyển giữa hai tài khoản không được tính thành dòng tiền vào hoặc ra toàn danh mục. Trả lãi và phí làm giảm tiền thanh toán; chỉ phần trả gốc làm giảm dư nợ. Giá trị bảo vệ của hợp đồng bảo hiểm được lưu riêng với giá trị hoàn lại.

## Mã nguồn

| Vị trí | Nội dung |
| --- | --- |
| `lib/main.dart` | Điểm vào ứng dụng |
| `lib/app/shell/asset_one_root.dart` | Khởi động, giới thiệu và mở phiên |
| `lib/app/shell/portfolio_shell.dart` | Tổng quan và điều hướng chính |
| `lib/features/auth/` | Tạo hồ sơ, đăng nhập, đổi phiên, đặt lại mật khẩu và xóa tài khoản |
| `lib/features/portfolio/` | Biểu mẫu, danh mục, mô hình và sổ giao dịch |
| `lib/features/accounts/presentation/pages/cash_accounts_page.dart` | Tài khoản tiền và nạp, rút, chuyển |
| `lib/features/overview/auxiliary_pages.dart` | Giao dịch, định giá, nhắc hạn và cá nhân |
| `lib/core/storage/` | Lưu cục bộ trên thiết bị hoặc trong trình duyệt |
| `backend/schema/assetone_sqlserver_fixed.sql` | Lược đồ SQL Server |
| `backend/migrations/` | Tích hợp, sao lưu và thủ tục xóa tài khoản |

Các README feature cũ và `THU_TU_LAM_ASSETONE.md` mô tả bộ khung ban đầu. Xem bảng trên để tìm điểm vào của ứng dụng hiện tại.

## Chạy backend

Thiết lập database phát triển riêng theo `backend/schema`, sau đó cấu hình `backend/.env` từ `backend/.env.example`. Chạy `npm run keys`, `npm run migrate` và `npm start` trong `backend`. Từ Android Emulator, `10.0.2.2:3001` trỏ về máy đang chạy API.

Các tài liệu nguồn chuyên sâu nằm trong [HUONG_DAN_XAC_MINH.md](HUONG_DAN_XAC_MINH.md) và [API_COVERAGE.md](API_COVERAGE.md). Xem [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md) khi cấu hình phát hành và [TEST_REPORT.md](TEST_REPORT.md) cho kết quả kiểm thử.

## Kiểm tra

```powershell
flutter pub get
dart format --output=none --set-exit-if-changed lib test
dart analyze --fatal-infos
flutter test
flutter test integration_test -d <device-id>
flutter build apk --debug --dart-define-from-file=config/development.json
```
