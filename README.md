<div align="center">

<img src="docs/images/assetone_logo.png" alt="AssetOne Logo" width="88" />

# AssetOne

**Ứng dụng Quản lý Tài sản Số và Danh mục Đầu tư của Khách hàng**

*Học viện Ngân hàng · Khoa Công nghệ Thông tin và Kinh tế số · Học phần Lập trình Di động (`261IS26A01`)*

[![AssetOne CI/CD](https://github.com/Odinthemthitcho/AssetOne/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Odinthemthitcho/AssetOne/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/Odinthemthitcho/AssetOne?color=0B6B4B&label=Ph%C3%A1t%20h%C3%A0nh)](https://github.com/Odinthemthitcho/AssetOne/releases)
[![Flutter](https://img.shields.io/badge/Flutter-3.44.9-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Node.js](https://img.shields.io/badge/Node.js-24.x%20%C2%B7%20Express%205-339933?logo=nodedotjs&logoColor=white)](backend/package.json)
[![SQL Server](https://img.shields.io/badge/Database-Microsoft%20SQL%20Server-CC2927?logo=microsoftsqlserver&logoColor=white)](backend/schema/assetone_sqlserver_fixed.sql)
[![Tests](https://img.shields.io/badge/Tests-202%2F202%20Passing%20(100%25)-10B981)](.github/workflows/ci.yml)
[![License](https://img.shields.io/badge/License-Apache--2.0-blue.svg)](LICENSE)

</div>

---

## 1. Giới thiệu Dự án

**AssetOne** là hệ thống ứng dụng di động quản lý tài chính cá nhân, tài sản số và danh mục đầu tư đa lớp tài sản dành cho người dùng tại Việt Nam, được phát triển theo kiến trúc ba tầng **Flutter (Clean Architecture) – Node.js / Express 5 RESTful API – Microsoft SQL Server**.

Hệ thống hỗ trợ hoạt động linh hoạt ở cả hai chế độ **Lưu trữ cục bộ trên thiết bị (*Offline-First*)** và **Đồng bộ sao lưu đám mây mã hóa xác thực `AES-256-GCM`**, đảm bảo độ chính xác số học tuyệt đối tới từng đồng Việt Nam (`VND`) nhờ bộ xử lý số học điểm cố định `BigInt` / `PortfolioDecimal` (thang $10^{18}$, triệt tiêu hoàn toàn sai số dấu phẩy động nhị phân IEEE-754).

<p align="center">
  <img src="docs/images/assetone_showcase.png" alt="Giao diện sản phẩm AssetOne trên Android" width="100%" />
</p>

---

## 2. Thông tin Học phần & Nhóm Thực hiện (Nhóm 9)

- **Đơn vị đào tạo:** Học viện Ngân hàng – Khoa Công nghệ Thông tin và Kinh tế số
- **Học phần:** Lập trình Di động (`Mã lớp học phần: 261IS26A01`)
- **Giảng viên hướng dẫn:** **ThS. Nguyễn Hoàng Anh**
- **Nhóm thực hiện:** **Nhóm 9**

| STT | Họ và tên | Mã sinh viên | Vai trò | Mảng phụ trách chính |
| :-: | :--- | :---: | :--- | :--- |
| 1 | **Nguyễn Duy Anh** | `27A4042907` | Backend Developer | Xây dựng RESTful API Node.js/Express 5, kết nối SQL Server, xác thực, kiểm tra đầu vào & xử lý lỗi API |
| 2 | **Đặng Trần Việt Bảo** | `27A4042913` | UI/UX Designer | Thiết kế Design System, bố cục màn hình, luồng điều hướng và Prototype hoàn chỉnh trên Figma |
| 3 | **Dương Hoàng Tuấn Dương** | `27A4042922` | Flutter Developer | Phát triển biểu mẫu, danh sách, chi tiết và nghiệp vụ CRUD cho 7 nhóm tài sản đầu tiên (Nhóm 1–7) |
| 4 | **Trần Thanh Thảo** | `27A4042987` | Flutter Developer | Phát triển biểu mẫu, cập nhật định giá và nghiệp vụ cho 7 nhóm tài sản & khoản nợ còn lại (Nhóm 8–14) |
| 5 | **Phùng Văn Thương** | `27A4042991` | Team Lead · Full-stack | Quản lý dự án, thiết kế ERD & SQL Server, kiến trúc Flutter, Tổng quan, Tài khoản tiền, Thống kê, Kiểm thử & CI/CD |
| 6 | **Phạm Hoa Thủy Tiên** | `27A4042992` | Flutter Developer | Phát triển luồng xác thực người dùng (Đăng ký, Đăng nhập, Ghi nhớ phiên, Quên mật khẩu OTP & Đăng xuất) |

---

## 3. Các Phân hệ Chức năng Chính

1. **Xác thực & Phân quyền đa tầng (`JWT` + `Refresh Token` + Cô lập dữ liệu):**
   - Đăng ký tài khoản (băm mật khẩu `bcrypt` hệ số 12, kiểm tra giới hạn `8..72` byte UTF-8), đăng nhập kèm tùy chọn **Ghi nhớ đăng nhập** (`FlutterSecureStorage`), khôi phục mật khẩu qua mã xác minh OTP một lần (SMTPS TLS 465) và đăng xuất thu hồi phiên.
   - Access Token JWT (`HS256`, hạn `15 phút`) gắn `credential digest`; Refresh Token xoay vòng một lần (`30 ngày` khi ghi nhớ / `1 ngày` mặc định); truy vấn SQL Server cô lập tuyệt đối theo chủ sở hữu (`WHERE oc.user_id = @userId`).
2. **Quản lý Tài khoản Tiền & Sổ Giao dịch Thu – Chi:**
   - Quản lý đa tài khoản thanh khoản (Tiền mặt, Ngân hàng, Ví điện tử), chọn tài khoản chính, ghi nhận Thu nhập / Chi tiêu / Nạp / Rút.
   - **Chuyển tiền nội bộ** giữa hai ví bảo toàn tổng số dư thanh khoản và tự động loại trừ khỏi chi tiêu ngân sách tháng; chống thấu chi ngay cả khi có giao dịch bất đồng bộ đồng thời.
3. **Danh mục 14 Loại Tài sản & Nghĩa vụ Tài chính:**
   - **Đầu tư tài chính:** Cổ phiếu, Chứng chỉ quỹ ETF, Trái phiếu doanh nghiệp, Chứng chỉ quỹ mở, Tiền mã hóa (`Crypto`).
   - **Thanh khoản & Thay thế:** Tiền gửi tiết kiệm có kỳ hạn, Ngoại tệ, Vàng & Kim loại quý (`SJC` lượng/chỉ/gram).
   - **Tài sản thực & Dài hạn:** Bất động sản (hỗ trợ **tỷ lệ đồng sở hữu %**), Phương tiện (Ô tô), Quỹ hưu trí & An sinh, Hợp đồng Bảo hiểm (tách biệt giá trị bảo vệ và giá trị hoàn lại), Tài sản khác / Khoản phải thu và **Khoản vay / Khoản nợ** (theo dõi lịch sử trả gốc, lãi, phí).
4. **Định giá Đa nguồn Thị trường Trực tiếp & Minh bạch Nguồn giá:**
   - Cập nhật giá chứng khoán thời gian thực qua luồng `Server-Sent Events (SSE)`, tra cứu giao dịch trái phiếu `HNX`, `NAV` quỹ mở, giá vàng `SJC`, tra giá tham khảo ô tô `Vucar` & bất động sản, đọc số dư ví On-chain (`ETH`, `SOL`, `ERC-20`) theo chính sách **Fail-Closed** (cảnh báo báo giá quá hạn, không suy đoán số liệu).
5. **Báo cáo, Biểu đồ Trực quan & Ngân sách Tháng:**
   - Tổng hợp **Tài sản ròng (`Net Worth`)**, biểu đồ tròn phân bổ danh mục 6 nhóm, biểu đồ đường biến động tài sản ròng, thiết lập hạn mức chi tiêu tháng, mục tiêu tiết kiệm, tự động tính hạn mức chi khả dụng mỗi ngày và **Xuất sổ cái `CSV UTF-8 BOM`** chống tấn công `CSV Formula Injection`.
6. **Cảnh báo Nhắc hạn Tự động & Sao lưu Đám mây `AES-256-GCM`:**
   - Tự động cảnh báo khoản vay đến hạn/quá hạn, sổ tiết kiệm đáo hạn và báo giá hết hiệu lực.
   - Sao lưu và khôi phục danh mục lên SQL Server mã hóa xác thực **`AES-256-GCM`** gắn dữ liệu bổ sung `AAD (userId + revision)` kết hợp khóa đồng thời lạc quan `MERGE ... WITH (HOLDLOCK)` (`HTTP 409 Conflict` chống ghi đè mất dữ liệu đa thiết bị).

---

## 4. Kiến trúc Hệ thống & Cấu trúc Thư mục

```text
AssetOne/
├── .github/workflows/ci.yml        # Pipeline GitHub Actions CI/CD tự động (4 Jobs)
├── config/
│   ├── development.json            # Cấu hình môi trường phát triển (Emulator 10.0.2.2:3001)
│   └── production.json             # Cấu hình môi trường sản xuất (bắt buộc HTTPS)
├── lib/                            # Ứng dụng di động Flutter (Clean Architecture)
│   ├── main.dart & bootstrap.dart  # Điểm khởi chạy & khởi tạo cấu hình ứng dụng
│   ├── app/                        # Dependency Injection (di/) & Khung điều hướng (shell/)
│   ├── core/                       # Mạng HTTP/SSE, SecureTokenStorage, Theme, Value Objects
│   ├── features/
│   │   ├── auth/                   # Đăng ký, Đăng nhập, Quên mật khẩu OTP, Quản lý phiên
│   │   ├── accounts/               # Quản lý ví tiền mặt, ngân hàng & chuyển khoản nội bộ
│   │   ├── assets/                 # Clean Architecture (data / domain / AssetsController)
│   │   ├── portfolio/              # Sổ cái PortfolioStore, 14 biểu mẫu tài sản & định giá
│   │   ├── overview/               # Tổng quan, Ngân sách tháng, Nhắc lịch & Sao lưu Cloud
│   │   └── verification/           # Thẩm định chứng từ & đối chiếu giá tham khảo
│   └── shared/                     # Thành phần giao diện dùng chung
├── backend/                        # Máy chủ RESTful API (Node.js 24 + Express 5 + Zod)
│   ├── src/
│   │   ├── server.js               # Khởi tạo Express, Helmet Security Headers & Healthcheck
│   │   ├── config/database.js      # Kết nối Pool Microsoft SQL Server (mssql / TLS)
│   │   ├── middleware/             # Xác thực Bearer JWT HS256 (auth.middleware.js)
│   │   ├── routes/                 # Các tuyến /api/auth, /api/assets, /api/portfolio, /api/market
│   │   ├── services/               # Quản lý phiên, mật mã, định giá thị trường & gửi mail OTP
│   │   └── repositories/           # Truy vấn SQL Server tham số hóa cô lập theo @userId
│   ├── schema/                     # Lược đồ CSDL SQL Server (48 bảng, khung nhìn & thủ tục)
│   ├── migrations/                 # Các bản nâng cấp lược đồ (001..003)
│   └── test/                       # 17 tệp kiểm thử đơn vị, bảo mật & REST API Backend (80 ca)
├── test/                           # 14 tệp kiểm thử đơn vị & giao diện Flutter (76 ca)
└── integration_test/               # Kiểm thử tích hợp toàn luồng trên Android Emulator
```

---

## 5. Hướng dẫn Cài đặt & Khởi chạy

### Yêu cầu môi trường
- **Flutter SDK:** `3.44.9` (`Dart 3.12.x`) & **Android Studio** (kèm Android Emulator API 24–36, JDK 21)
- **Node.js:** `v24.x` trở lên
- **Cơ sở dữ liệu:** Microsoft SQL Server / SQL Server Express (`2019` hoặc `2022`)

### Bước 1: Khởi tạo Cơ sở dữ liệu & Máy chủ Backend API
```powershell
cd backend
npm install

# Sao chép tệp cấu hình môi trường mẫu và sinh khóa mật mã JWT_SECRET / PORTFOLIO_KEY
Copy-Item .env.example .env
npm run keys

# Cập nhật thông tin kết nối SQL Server trong backend/.env, nạp lược đồ gốc và chạy migration
npm run migrate

# Khởi chạy máy chủ API tại http://127.0.0.1:3001
npm start
```
> Kiểm tra nhanh trạng thái máy chủ tại `http://127.0.0.1:3001/api/health` và kết nối SQL Server tại `http://127.0.0.1:3001/api/readiness`.

### Bước 2: Khởi chạy Ứng dụng Di động Flutter
Mở thư mục gốc dự án (nơi chứa `pubspec.yaml`), khởi động máy ảo Android Emulator và chạy:

```powershell
flutter pub get
flutter run --dart-define-from-file=config/development.json
```
> Trên Android Emulator, địa chỉ `http://10.0.2.2:3001` trong `config/development.json` tự động ánh xạ trực tiếp về cổng `3001` của máy trạm đang chạy Backend API. Ứng dụng cũng hỗ trợ chế độ **Dùng ngay trên máy** và **Xem dữ liệu mẫu** khi chưa kết nối mạng.

---

## 6. Kiểm thử Tự động & Đường ống CI/CD

Dự án áp dụng quy trình kiểm định chất lượng tự động qua **GitHub Actions** ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)) kích hoạt trên mỗi lượt `push` và `pull_request` vào nhánh `main`, gồm **4 Job**: Phân tích tĩnh & Kiểm thử Flutter, Kiểm thử Backend & Live HTTP Probe, Biên dịch gói cài đặt Android APK và Báo cáo tổng kết CI.

| Hạng mục kiểm định | Lệnh thực thi tiêu chuẩn | Quy mô | Kết quả |
| :--- | :--- | :---: | :---: |
| **Chuẩn hóa & Phân tích tĩnh Dart** | `dart format` & `dart analyze --fatal-infos` | 90 tệp | **100% Sạch lỗi** |
| **Flutter Unit & Widget Tests** | `flutter test` | 76 ca (14 tệp) | **76 / 76 ĐẠT** |
| **Backend Unit, Security & API Tests** | `cd backend && npm test` | 80 ca (17 tệp) | **80 / 80 ĐẠT** |
| **Live HTTP Server Endpoint Probe** | `node docs/testing/scripts/live_api_probe.mjs` | 8 ca | **8 / 8 ĐẠT** |
| **Kiểm thử Lược đồ & Cô lập SQL Server** | `powershell -File backend/scripts/test-sqlserver.ps1` | 48 bảng/view | **4 / 4 ĐẠT** |
| **Kịch bản Nghiệp vụ & Ngoại lệ UI** | `TC-FN-01..24` & `TC-EX-01..20` | 34 kịch bản | **34 / 34 ĐẠT** |

Chạy nhanh toàn bộ kiểm thử cục bộ:
```powershell
# 1. Kiểm tra định dạng, phân tích tĩnh và chạy bộ kiểm thử Flutter
dart format --output=none --set-exit-if-changed lib test integration_test
dart analyze --fatal-infos lib test integration_test
flutter test

# 2. Chạy bộ kiểm thử Backend Node.js & Live HTTP Probe
cd backend
npm test
cd ..
node docs/testing/scripts/live_api_probe.mjs
```

---

## 7. Tài liệu Bổ trợ & Giấy phép

- **Hướng dẫn đóng góp mã nguồn:** [CONTRIBUTING.md](CONTRIBUTING.md)
- **Quy tắc ứng xử cộng đồng:** [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)
- **Kiểm toán bảo mật hệ thống:** [SECURITY_AUDIT.md](SECURITY_AUDIT.md)
- **Giấy phép phân phối:** Phát hành theo giấy phép [Apache License 2.0](LICENSE).
