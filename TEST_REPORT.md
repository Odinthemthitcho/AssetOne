# Bằng chứng kiểm thử AssetOne Pro

Ngày 11/12/2026. Flutter 3.44.9, Dart 3.12.2, Node.js 24.19.0. Database thử mới trên SQL Server Express cục bộ. Phiên bản Android `0.3.0+3`.

| Kiểm tra | Kết quả |
| --- | --- |
| `flutter pub get` | Đã giải quyết phụ thuộc, gồm `integration_test` từ Flutter SDK. |
| `dart format --output=none --set-exit-if-changed lib test integration_test` | 86 tệp đạt. |
| `dart analyze --fatal-infos lib test integration_test` | Qua trên workspace. |
| `flutter analyze` | Qua trên bản dựng trong đường dẫn ASCII. Mã Dart đối chiếu SHA-256 với workspace. |
| `flutter test` | 46/46 kiểm thử qua. |
| `npm test` | 62/62 kiểm thử qua. Có xác thực, mã hóa backup, cô lập backup, SSE, định danh, dữ liệu cũ và sai mã. |
| `npm audit --omit=dev` | Registry npm báo 0 lỗ hổng tại thời điểm kiểm tra. |
| `backend/scripts/test-sqlserver.ps1` | Qua trên SQL Server Express. Migration 001–003 chạy trên database thử riêng. Mật khẩu sai giữ nguyên dữ liệu, xóa đúng tài khoản và giữ tài khoản đối chứng. |
| Vucar | Mã tích hợp đã nhận bốn phiên bản Toyota Vios 2022 và khoảng 570–675 triệu ₫ cho cấu hình 50.000 km tại thời điểm tra cứu. |
| bds.chat | Đã gọi nguồn thật. Ví dụ đất 80 m² tại Tân Tạo, Bình Tân nhận trạng thái thiếu tin rao đủ điều kiện. Đã kiểm thử công thức và bộ lọc với dữ liệu fixture. |
| SSI trực tiếp | Parser và SSE đã qua kiểm thử. Cần credentials Market Data đủ quyền để đo luồng thật trong phiên. |
| `flutter test integration_test -d emulator-5556` | 1/1 qua trên Pixel 9 Pro XL x86-64. Mở sổ, hiện giao dịch ghi sổ và ẩn số dư. Test dùng sổ bộ nhớ và secure storage thử. |
| Android preview | APK debug đã cài và mở. Chụp tổng quan sáng/tối, giao dịch, thị trường, cá nhân và ngân sách với dữ liệu minh họa. |
| `flutter build apk --release` | Qua. APK unsigned 57.828.744 byte. |
| `flutter build appbundle --release` | Qua. AAB unsigned 55.908.061 byte. |
| Tệp Android | application ID `com.example.assetone`, versionCode 3, min SDK 24, target SDK 36. Quyền Internet và quyền riêng nội bộ do Android tạo cho dynamic receiver. |
| Căn chỉnh 16 KB | `zipalign -c -P 16 4` qua trên APK. Sáu thư viện ELF trong AAB cho arm64-v8a và x86_64 có đoạn LOAD căn chỉnh tối thiểu 16.384 byte. |

Chưa có dữ liệu triển khai để nghiệm thu tích hợp email, SePay, lưu lượng chứng khoán thật, bản ký phát hành hoặc thiết bị vật lý. Các bộ test dùng tài khoản thử và dữ liệu riêng cho từng test.

Trên Windows, chạy cổng Flutter từ bản sao trong đường dẫn ASCII khi `flutter analyze` gặp lỗi giao thức phân tích ở đường dẫn có dấu. Sau `flutter test integration_test`, dùng lệnh build release cho phép Flutter làm mới đăng ký plugin để loại plugin kiểm thử.
