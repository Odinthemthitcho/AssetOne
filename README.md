# ỨNG DỤNG QUẢN LÝ TÀI SẢN SỐ VÀ DANH MỤC ĐẦU TƯ — ASSETONE

![Giao diện tổng quan ứng dụng AssetOne trong báo cáo bài tập lớn](docs/images/trang-chu.png)

## Cài đặt môi trường

**1. Clone repository**

```bash
git clone https://github.com/Odinthemthitcho/AssetOne.git
cd AssetOne
```

**2. Chạy nhanh ứng dụng và máy chủ API trên Windows**

```powershell
.\Chay_API.cmd
.\Chay_AssetOne.cmd
```

| Thành phần | Địa chỉ cục bộ |
| --- | --- |
| Ứng dụng Flutter (Android Emulator) | `http://10.0.2.2:3001` (ánh xạ về máy chủ cục bộ) |
| Backend API | [http://127.0.0.1:3001](http://127.0.0.1:3001) |
| Kiểm tra trạng thái máy chủ và CSDL | [http://127.0.0.1:3001/api/health](http://127.0.0.1:3001/api/health) · [http://127.0.0.1:3001/api/readiness](http://127.0.0.1:3001/api/readiness) |
| Microsoft SQL Server | `localhost:1433` (`AssetOne`) |
| Bản cài đặt Android APK | [AssetOne v0.3.0 Release](https://github.com/Odinthemthitcho/AssetOne/releases/tag/v0.3.0) |

SQL Server khởi tạo cấu trúc 48 bảng, khung nhìn và thủ tục từ [assetone_sqlserver_fixed.sql](backend/schema/assetone_sqlserver_fixed.sql) cùng các bản nâng cấp trong [backend/migrations](backend/migrations). Khi chưa kết nối máy chủ, ứng dụng vẫn hoạt động độc lập trên thiết bị ở chế độ sổ cá nhân cục bộ hoặc chế độ xem dữ liệu mẫu.

**3. Chạy ứng dụng trực tiếp và quản lý cơ sở dữ liệu**

- Chuẩn bị Microsoft SQL Server (`2019`/`2022` hoặc `SQL Server Express`) và nạp lược đồ gốc từ [assetone_sqlserver_fixed.sql](backend/schema/assetone_sqlserver_fixed.sql).
- Tạo `backend/.env` từ [mẫu cấu hình backend](backend/.env.example). Chạy `npm run keys` trong `backend/` để sinh khóa mật mã `JWT_SECRET` và `PORTFOLIO_KEY`, điền thông tin kết nối SQL Server rồi chạy `npm run migrate`.
- Kiểm tra [mẫu cấu hình Flutter](config/development.json) với `API_BASE_URL=http://10.0.2.2:3001` khi dùng Android Emulator (hoặc `http://127.0.0.1:3001` khi chạy trực tiếp trên máy trạm) và [mẫu cấu hình sản xuất](config/production.example.json).
- Trong hai terminal riêng, chạy `npm ci` rồi `npm start` trong `backend/`, và chạy `flutter pub get` rồi `flutter run --dart-define-from-file=config/development.json` tại thư mục gốc dự án.

## Mục lục

[1. Giới thiệu phần mềm](#1-giới-thiệu-phần-mềm)

&nbsp;&nbsp;[1.1. Tổng quan dự án](#11-tổng-quan-dự-án)

&nbsp;&nbsp;[1.2. Công nghệ sử dụng](#12-công-nghệ-sử-dụng)

&nbsp;&nbsp;[1.3. Thiết kế phần mềm](#13-thiết-kế-phần-mềm)

&nbsp;&nbsp;[1.4. Thiết kế kiến trúc](#14-thiết-kế-kiến-trúc)

[2. Kế hoạch kiểm thử](#2-kế-hoạch-kiểm-thử)

&nbsp;&nbsp;[2.1. Hạng mục được kiểm thử](#21-hạng-mục-được-kiểm-thử)

&nbsp;&nbsp;[2.2. Chiến lược kiểm thử](#22-chiến-lược-kiểm-thử)

[3. Thiết kế kiểm thử](#3-thiết-kế-kiểm-thử)

&nbsp;&nbsp;[3.1. Quy trình thiết kế kiểm thử theo V-Model](#31-quy-trình-thiết-kế-kiểm-thử-theo-v-model)

&nbsp;&nbsp;[3.2. Kỹ thuật thiết kế kiểm thử](#32-kỹ-thuật-thiết-kế-kiểm-thử)

&nbsp;&nbsp;[3.3. Phương pháp thiết kế kiểm thử](#33-phương-pháp-thiết-kế-kiểm-thử)

[4. Báo cáo kiểm thử](#4-báo-cáo-kiểm-thử)

&nbsp;&nbsp;[4.1. Báo cáo trường hợp kiểm thử](#41-báo-cáo-trường-hợp-kiểm-thử)

&nbsp;&nbsp;[4.2. Báo cáo lỗi](#42-báo-cáo-lỗi)

[5. Hoàn thiện và mở rộng giải pháp](#5-hoàn-thiện-và-mở-rộng-giải-pháp)

&nbsp;&nbsp;[5.1. So sánh các phương án cải tiến](#51-so-sánh-các-phương-án-cải-tiến)

&nbsp;&nbsp;[5.2. Sao lưu đám mây mã hóa xác thực AES-256-GCM](#52-sao-lưu-đám-mây-mã-hóa-xác-thực-aes-256-gcm)

## 1. Giới thiệu phần mềm

### 1.1. Tổng quan dự án

AssetOne là ứng dụng di động quản lý tài chính cá nhân, tài sản số và danh mục đầu tư đa lớp tài sản dành cho khách hàng cá nhân. Người dùng có thể theo dõi tập trung 14 loại tài sản và nghĩa vụ nợ, quản lý đa tài khoản tiền mặt và ngân hàng, ghi nhận thu chi, lập ngân sách tháng, tra cứu định giá thị trường trực tiếp, nhận cảnh báo nhắc hạn và sao lưu danh mục mã hóa lên đám mây. Toàn bộ phép tính giá trị ròng và sổ cái sử dụng số học điểm cố định chính xác tới từng đồng Việt Nam (`VND`), loại bỏ sai số dấu phẩy động nhị phân.

Đây là bài tập lớn học phần Lập trình Di động (`261IS26A01`) tại Khoa Công nghệ Thông tin và Kinh tế số — Học viện Ngân hàng do **Nhóm 9** thực hiện dưới sự hướng dẫn của **ThS. Nguyễn Hoàng Anh**.

| Họ và tên | Mã sinh viên | Vai trò và hạng mục phụ trách |
| --- | --- | --- |
| **Nguyễn Duy Anh** | `27A4042907` | Phát triển Backend RESTful API Node.js/Express, kết nối SQL Server, kiểm tra dữ liệu đầu vào và xử lý lỗi API. |
| **Đặng Trần Việt Bảo** | `27A4042913` | Thiết kế hệ thống giao diện (Design System), bố cục màn hình, luồng điều hướng và nguyên mẫu trên Figma. |
| **Dương Hoàng Tuấn Dương** | `27A4042922` | Phát triển giao diện biểu mẫu, danh sách, chi tiết và nghiệp vụ CRUD trên Flutter cho nhóm tài sản 1–7. |
| **Trần Thanh Thảo** | `27A4042987` | Phát triển giao diện biểu mẫu, định giá và nghiệp vụ theo dõi trên Flutter cho nhóm tài sản và khoản nợ 8–14. |
| **Phùng Văn Thương** | `27A4042991` | Quản lý dự án, thiết kế ERD và SQL Server, kiến trúc Flutter, Tổng quan, Tài khoản, Thống kê, Kiểm thử và CI/CD. |
| **Phạm Hoa Thủy Tiên** | `27A4042992` | Phát triển luồng xác thực người dùng trên Flutter (Đăng ký, Đăng nhập, Ghi nhớ phiên, Quên mật khẩu OTP, Đăng xuất). |

### 1.2. Công nghệ sử dụng

| Danh mục | Công cụ và công nghệ |
| --- | --- |
| Ứng dụng di động | Flutter `3.44.9`, Dart `3.12.x`, Material 3, `ChangeNotifier`, Clean Architecture |
| Lưu trữ cục bộ và bảo mật thiết bị | Sổ cái JSON nguyên tử trên thiết bị, `FlutterSecureStorage` (Android Keystore) |
| Backend | Node.js `24.x`, Express `5`, Zod Schema Validation, Helmet, `mssql` Connection Pool |
| Cơ sở dữ liệu | Microsoft SQL Server (`48` bảng, khung nhìn và thủ tục lưu trữ, giao dịch `TDS/TLS`) |
| Xác thực và mật mã | JWT `HS256` gắn `credential digest`, Refresh Token xoay vòng, `bcrypt` (cost `12`), `AES-256-GCM` |
| Dữ liệu thị trường và thông báo | Luồng giá chứng khoán `SSE`, trái phiếu `HNX`, vàng `SJC`, `NAV` quỹ mở, định giá ô tô/BĐS, ví On-chain, Gmail `SMTPS` |
| Kiểm thử | `flutter_test`, `integration_test`, `node:test`, kịch bản Live HTTP Probe và kiểm thử tích hợp SQL Server |
| CI/CD và phát hành | GitHub Actions (pipeline 4 Job tự động kiểm thử và biên dịch Android APK) |

### 1.3. Thiết kế phần mềm

### 1.3.1. Bối cảnh nghiệp vụ

| Nghiệp vụ | Phạm vi |
| --- | --- |
| Tài khoản người dùng | Đăng ký, đăng nhập, ghi nhớ phiên an toàn, đặt lại mật khẩu qua mã xác minh OTP email, ẩn số dư và đăng xuất thu hồi phiên. |
| Tiền và ngân hàng | Quản lý ví tiền mặt, tài khoản ngân hàng, chọn tài khoản chính, nạp, rút, chuyển tiền nội bộ bảo toàn tổng số dư và liên kết chỉ đọc qua SePay OAuth. |
| Tài sản và đầu tư | Quản lý 13 lớp tài sản (Cổ phiếu, ETF, Trái phiếu, Quỹ mở, Tiền mã hóa, Tiền gửi kỳ hạn, Ngoại tệ, Vàng, Bất động sản đồng sở hữu, Xe cộ, Hưu trí, Bảo hiểm, Tài sản khác). |
| Khoản nợ và khoản phải thu | Ghi nhận khoản vay, theo dõi dư nợ gốc, lịch trả góp, phân bổ thanh toán gốc/lãi/phí và thu hồi khoản phải thu về tài khoản nhận tiền. |
| Thu chi và ngân sách | Ghi nhận giao dịch thu nhập và chi tiêu theo danh mục, thiết lập hạn mức chi tiêu tháng, mục tiêu tiết kiệm và tính hạn mức chi khả dụng mỗi ngày. |
| Báo cáo, nhắc hạn và sao lưu | Tổng hợp tài sản ròng (`Net Worth`), biểu đồ phân bổ 6 nhóm, cảnh báo nợ quá hạn/báo giá hết hiệu lực, xuất sổ cái `CSV UTF-8 BOM` và sao lưu đám mây. |

### 1.3.2. Quy trình nghiệp vụ

**Quy trình luồng tổng quan hệ thống.** Người dùng khởi động ứng dụng, xác thực tài khoản hoặc chọn chế độ sổ cục bộ, sau đó điều phối tập trung giữa các phân hệ Tài sản, Tài khoản tiền, Khoản vay và Kế hoạch tài chính từ màn hình chính.

![Sơ đồ luồng tổng quan AssetOne](docs/images/quy-trinh-tong-quan.png)

**Quy trình đăng ký, đăng nhập và khôi phục mật khẩu.** Hệ thống kiểm tra hợp lệ thông tin định danh, băm mật khẩu bằng `bcrypt`, cấp cặp `Access Token` và `Refresh Token` lưu trong kho bảo mật thiết bị, hoặc gửi mã OTP một lần qua email khi người dùng yêu cầu đặt lại mật khẩu.

![Sơ đồ quy trình đăng ký, đăng nhập và quên mật khẩu](docs/images/quy-trinh-xac-thuc.png)

**Quy trình quản lý tài khoản tiền và chuyển khoản nội bộ.** Người dùng theo dõi tổng thanh khoản, phân bổ số dư giữa tiền mặt và ngân hàng, kiểm tra dòng tiền trong tháng và thực hiện chuyển tiền nội bộ không làm sai lệch chi tiêu ngân sách.

![Sơ đồ quy trình quản lý tài khoản tiền](docs/images/quy-trinh-tai-khoan.png)

**Quy trình đầu tư, định giá và giao dịch chứng khoán.** Người dùng khai báo mã cổ phiếu, khối lượng và giá vốn, cập nhật thị giá trực tiếp hoặc ghi nhận lệnh mua/bán để hệ thống tự động tính lại giá trị thị trường và lãi/lỗ chưa thực hiện.

![Sơ đồ quy trình quản lý và định giá cổ phiếu](docs/images/quy-trinh-co-phieu.png)

**Quy trình theo dõi khoản vay và thanh toán dư nợ.** Hệ thống ghi nhận dư nợ gốc ban đầu, lãi suất, kỳ hạn đáo hạn, cập nhật giảm trừ dư nợ gốc sau mỗi đợt thanh toán và kích hoạt cảnh báo tự động khi sắp đến hạn hoặc quá hạn.

![Sơ đồ quy trình quản lý khoản vay và khoản nợ](docs/images/quy-trinh-khoan-vay.png)

### 1.3.3. Use case

**Sơ đồ tổng quan**

![Sơ đồ use case tổng quan hệ thống AssetOne](docs/images/use-case-tong-quan.png)

**UC1 · Kiểm soát truy cập và tài khoản người dùng**

![Use case đăng ký, đăng nhập, đặt lại mật khẩu và quản lý hồ sơ](docs/images/use-case-truy-cap.png)

**UC2 · Xem tổng quan tài sản và phân bổ danh mục**

![Use case tổng hợp tài sản ròng, phân bổ danh mục và biến động](docs/images/use-case-tong-quan-ts.png)

**UC3 · Quản lý cổ phiếu và chứng khoán niêm yết**

![Use case thêm, giao dịch mua bán và tra cứu giá cổ phiếu](docs/images/use-case-co-phieu.png)

**UC4 · Quản lý tiền gửi có kỳ hạn**

![Use case mở sổ tiết kiệm, tính lãi dự kiến và tất toán kỳ hạn](docs/images/use-case-tien-gui.png)

**UC5 · Quản lý vàng và kim loại quý**

![Use case theo dõi khối lượng lượng/chỉ/gram và cập nhật giá vàng](docs/images/use-case-vang.png)

**UC6 · Quản lý bất động sản và tỷ lệ đồng sở hữu**

![Use case quản lý hồ sơ bất động sản, tỷ lệ sở hữu và định giá tham khảo](docs/images/use-case-bat-dong-san.png)

### 1.3.4. Phân rã chức năng miền nghiệp vụ

Mô hình phân rã chức năng chia hệ thống thành sáu miền nghiệp vụ độc lập nhưng liên thông chặt chẽ qua sổ cái trung tâm `PortfolioStore`: tài khoản người dùng, tiền và ngân hàng, tài sản và đầu tư, khoản nợ và khoản phải thu, thu chi và ngân sách, cùng báo cáo và sao lưu dữ liệu.

![Sơ đồ phân rã chức năng tổng thể của hệ thống AssetOne](docs/images/so-do-phan-ra.png)

Giao diện thực tế trên Android phản ánh trực tiếp cấu trúc miền nghiệp vụ với màn hình tổng quan tài sản ròng, biểu đồ tròn phân bổ 6 nhóm danh mục và hệ thống 14 biểu mẫu thêm, xem, sửa, xóa tài sản có kiểm soát ràng buộc dữ liệu.

![Giao diện tổng quan tài sản ròng và biểu đồ phân bổ danh mục](docs/images/ui-tong-quan-phan-bo.png)

![Giao diện thêm, xem, sửa và xóa danh mục tài sản](docs/images/ui-crud-tai-san.png)

### 1.3.5. Data model

**Mô hình thực thể kết hợp mức khái niệm**

![Mô hình dữ liệu mức khái niệm của hệ thống AssetOne](docs/images/erd-khai-niem.png)

**Mô hình thực thể kết hợp mức logic**

![Mô hình cơ sở dữ liệu quan hệ mức logic trên SQL Server](docs/images/erd-logic.png)

**Mô hình vật lý.** Xem [lược đồ SQL Server 48 bảng và khung nhìn](backend/schema/assetone_sqlserver_fixed.sql), [tầng repository truy vấn tham số hóa](backend/src/repositories) và [lịch sử migration](backend/migrations).

### 1.4. Thiết kế kiến trúc

### 1.4.1. Sơ đồ khối

Ứng dụng Flutter vận hành trên thiết bị di động, quản lý trạng thái qua `PortfolioStore` / `AssetsController` và gọi RESTful API qua `HttpApiClient`. Ở phía máy chủ, yêu cầu đi qua cổng `Caddy Reverse Proxy` vào `Express 5`, được kiểm tra xác thực JWT, hợp lệ hóa lược đồ bằng `Zod` rồi truy cập Microsoft SQL Server qua trình điều khiển `mssql`.

![Sơ đồ khối tích hợp giữa Flutter, Backend API và SQL Server](docs/images/so-do-khoi.png)

```text
lib/
├── app/                Khởi tạo Dependency Injection và khung điều hướng chính
├── core/               HttpApiClient, luồng SSE, SecureTokenStorage và kiểu số học
├── features/           Các phân hệ auth, accounts, assets, portfolio, overview, verification
└── shared/             Thành phần giao diện và định dạng tiền tệ dùng chung
backend/
├── src/routes/         Khai báo các tuyến endpoint (/api/auth, /api/assets, /api/portfolio, ...)
├── src/controllers/    Điều phối xử lý yêu cầu HTTP
├── src/middleware/     Xác thực Bearer JWT HS256 (auth.middleware.js)
├── src/services/       Quản lý phiên, mật mã, định giá thị trường và gửi email OTP
├── src/repositories/   Truy vấn SQL Server tham số hóa cô lập theo @userId
├── schema/             Lược đồ cơ sở dữ liệu SQL Server (assetone_sqlserver_fixed.sql)
├── migrations/         Lịch sử nâng cấp schema (001..003)
└── test/               17 tệp kiểm thử đơn vị, bảo mật và hợp đồng REST API
test/                   14 tệp kiểm thử đơn vị, số học VND và giao diện Widget Flutter
integration_test/       Kiểm thử tích hợp toàn luồng trên Android Emulator
config/                 Cấu hình môi trường development.json và production.example.json
docs/                   Tài liệu kiểm thử, kịch bản probe và hình minh họa
```

### 1.4.2. Kiến trúc C4

**C1 · System Context**

![C4 mức ngữ cảnh hệ thống AssetOne](docs/images/c4-context.png)

**C2 · Container**

![C4 mức container của hệ thống AssetOne](docs/images/c4-container.png)

**C3 · Component**

![C4 mức thành phần ứng dụng Flutter và Backend API](docs/images/c4-component.png)

**C4 · Code**

![C4 mức lớp mã nguồn toàn hệ thống AssetOne](docs/images/c4-code.png)

**Luồng giao tiếp giữa các thành phần**

![Sơ đồ luồng giao tiếp và danh mục tuyến HTTP của AssetOne](docs/images/so-do-giao-tiep.png)

### 1.4.3. Sơ đồ triển khai

![Sơ đồ triển khai hệ thống AssetOne](docs/images/so-do-trien-khai.png)

Môi trường phát triển kết nối máy ảo Android Emulator với máy chủ Express cục bộ qua địa chỉ `http://10.0.2.2:3001` khai báo trong [config/development.json](config/development.json). Môi trường sản xuất trong [config/production.example.json](config/production.example.json) cưỡng bức giao thức `HTTPS` kết hợp reverse proxy và kiểm tra chứng chỉ TLS tới SQL Server theo cấu hình tại [backend/.env.example](backend/.env.example).

## 2. Kế hoạch kiểm thử

### 2.1. Hạng mục được kiểm thử

Phạm vi kiểm thử tập trung vào độ chính xác số học của sổ cái tài chính, an toàn xác thực và cô lập dữ liệu cá nhân, tính ổn định của 14 biểu mẫu tài sản và khả năng chống chịu lỗi khi mất kết nối hoặc khi dịch vụ định giá bên thứ ba không phản hồi.

### 2.1.1. Chức năng

- Kiểm tra đăng ký, đăng nhập, duy trì phiên, đặt lại mật khẩu OTP và đăng xuất thu hồi phiên.
- Kiểm tra thêm, xem, sửa, xóa và xử lý ràng buộc trên 14 biểu mẫu tài sản và khoản nợ.
- Kiểm tra quản lý ví tiền mặt, tài khoản ngân hàng, ghi thu/chi, chuyển tiền nội bộ và lập ngân sách tháng.
- Kiểm tra sao lưu và khôi phục danh mục đồng bộ với máy chủ SQL Server.

### 2.1.2. Tính chính xác của số liệu tài chính

Đối chiếu số dư từng ví, tổng thanh khoản, chi tiêu phát sinh trong tháng, giá trị sở hữu theo tỷ lệ phần trăm (bất động sản đồng sở hữu), lãi/lỗ chưa thực hiện, quy đổi đa đơn vị vàng/ngoại tệ và dư nợ gốc còn lại trước và sau mỗi thao tác.

### 2.1.3. Giao diện và khả năng sử dụng

Đối chiếu bố cục hiển thị trên cả chế độ Sáng/Tối, chế độ ẩn số dư riêng tư, phông chữ tiếng Việt có dấu và ký hiệu tiền tệ `₫`, biểu đồ tròn phân bổ và thông báo phản hồi tức thời trên từng biểu mẫu.

### 2.1.4. Bảo mật và phân quyền

Kiểm tra truy cập thiếu `Bearer JWT`, token hết hạn hoặc bị giả mạo chữ ký, thu hồi tức thời token cũ khi đổi mật khẩu (`credential digest`), giới hạn `8..72` byte UTF-8 cho `bcrypt`, tiêu đề bảo mật `Helmet` và chống `CSV Formula Injection` khi xuất sổ cái.

### 2.1.5. Cơ sở dữ liệu

Đối chiếu tính toàn vẹn của 48 bảng và view trên SQL Server, truy vấn tham số hóa chống `SQL Injection` và điều kiện cô lập chủ sở hữu `WHERE oc.user_id = @userId` ngăn truy cập chéo dữ liệu giữa các người dùng.

### 2.1.6. Xử lý ngoại lệ và độ tin cậy

Kiểm tra các tình huống người dùng nhập sai định dạng email, bỏ trống trường bắt buộc, nhập số lượng âm, chuyển tiền vượt số dư, mất kết nối mạng, máy chủ API ngừng hoạt động hoặc xung đột phiên bản sao lưu đa thiết bị (`HTTP 409 Conflict`).

### 2.1.7. RESTful API và nguồn dữ liệu ngoài

Kiểm tra hợp đồng phản hồi HTTP (`200`, `201`, `400`, `401`, `404`, `409`, `413`, `502`) và chính sách **Fail-Closed** khi nguồn báo giá chứng khoán, vàng, trái phiếu hoặc dịch vụ định giá bên ngoài gặp sự cố (cảnh báo rõ trạng thái quá hạn, tuyệt đối không suy đoán giá trị).

### 2.1.8. Hồi quy

Tự động chạy lại phân tích tĩnh Dart, bộ kiểm thử đơn vị/giao diện Flutter, bộ kiểm thử Backend Node.js và kiểm tra biên dịch gói cài đặt APK trên mỗi lượt cập nhật mã nguồn.

### 2.2. Chiến lược kiểm thử

### 2.2.1. Phương pháp kiểm thử

Nhóm ưu tiên kiểm thử dựa trên rủi ro tài chính và bảo mật. Mọi phép tính tiền tệ, chuyển khoản nội bộ, cập nhật dư nợ và mã hóa bản sao lưu đều được kiểm tra bằng cả bộ dữ liệu hợp lệ, giá trị biên lẫn dữ liệu bất thường. Các dịch vụ bên thứ ba (SSI, WiFeed, SJC, HNX, Vucar, Etherscan) được cô lập bằng dữ liệu giả lập tất định để kiểm thử tự động chạy ổn định, kết hợp bài kiểm tra Live HTTP và SQL Server thực tế.

### 2.2.2. Loại kiểm thử

- **Chức năng và đối chiếu số liệu.** Xác minh hành vi giao diện, hợp đồng API và các bất biến kế toán trên sổ cái.
- **Phi chức năng và bảo mật.** Xác minh xác thực JWT, mã hóa `AES-256-GCM`, phân quyền dữ liệu, giới hạn kích thước gói tin và độ ổn định giao diện khi lỗi mạng.
- **Hồi quy.** Thực thi tự động toàn bộ 156 ca kiểm thử đơn vị/tích hợp cùng 90 tệp phân tích tĩnh sau mỗi lần sửa lỗi.

### 2.2.3. Cấp độ kiểm thử

| Cấp độ | Cách thực hiện |
| --- | --- |
| Phân tích tĩnh | `dart format` và `dart analyze --fatal-infos` kiểm tra nghiêm ngặt 90 tệp mã nguồn Dart. |
| Đơn vị | `flutter_test` kiểm tra `PortfolioDecimal`, `PortfolioStore`, ngân sách, xuất CSV và 14 biểu mẫu Widget (76 ca). `node:test` kiểm tra dịch vụ định giá, phiên và mật mã Backend (52 ca). |
| Tích hợp | Kiểm thử hợp đồng REST API trên Express (28 ca), kịch bản Live HTTP Server Probe (8 ca) và kịch bản tích hợp lược đồ/cô lập dữ liệu trên SQL Server thực (4 ca). |
| Hệ thống và chấp nhận | Thực thi và đối chiếu số liệu trực tiếp trên máy ảo Android Emulator cho 24 kịch bản chức năng (`TC-FN-01..24`) và 10 kịch bản ngoại lệ giao diện (`TC-EX-11..20`). |

![Kim tự tháp kiểm thử tự động và bán tự động của hệ thống AssetOne](docs/images/kim-tu-thap-kiem-thu.png)

## 3. Thiết kế kiểm thử

### 3.1. Quy trình thiết kế kiểm thử theo V-Model

![Quy trình thiết kế và thực thi kiểm thử theo mô hình V-Model của AssetOne](docs/images/v-model.png)

### 3.1.1. Phân tích yêu cầu

Xác định tiêu chí nghiệm thu từ 6 phân hệ chức năng, 14 lớp tài sản/khoản nợ và các quy tắc bảo toàn số dư kế toán.

### 3.1.2. Phân tích hệ thống

Xác định các luồng trải nghiệm đầu-cuối trên thiết bị Android từ bước đăng ký, thiết lập ví, thêm tài sản, chuyển khoản đến sao lưu và khôi phục đám mây.

### 3.1.3. Phân tích kiến trúc

Xác định ranh giới tích hợp và cơ chế xử lý lỗi giữa `HttpApiClient` trên Flutter, middleware xác thực/hợp lệ hóa trên Express, cơ sở dữ liệu SQL Server và các nguồn định giá thị trường.

### 3.1.4. Phân tích module

Đặc tả đầu vào, đầu ra và bất biến toán học cho từng đơn vị xử lý cốt lõi như `PortfolioDecimal` (thang $10^{18}$), bộ tính hạn mức ngân sách `MonthPlan`, bộ khử độc `CSV` và hàm mã hóa `AES-256-GCM`.

### 3.1.5. Kiểm thử đơn vị

Kiểm tra từng lớp nghiệp vụ và Widget độc lập với số tiền cực lớn, tỷ lệ sở hữu lẻ, số âm, chuỗi rỗng và trường hợp tràn biên.

### 3.1.6. Kiểm thử tích hợp

Kiểm tra toàn bộ chu trình gọi REST API qua HTTP, xác thực chữ ký JWT, kiểm soát xung đột phiên bản sao lưu và truy vấn cô lập theo `@userId` trên SQL Server.

### 3.1.7. Kiểm thử hệ thống

Thực thi các kịch bản thao tác người dùng và kịch bản gây lỗi chủ động (tắt máy chủ API, nhập vượt số dư, sai mật khẩu) trực tiếp trên Android Emulator.

### 3.1.8. Kiểm thử chấp nhận

Đối chiếu bảng số liệu trước và sau giao dịch trên giao diện thực tế để xác nhận tài sản ròng, số dư ví và dư nợ khớp tuyệt đối với công thức nghiệp vụ.

### 3.2. Kỹ thuật thiết kế kiểm thử

### 3.2.1. Kiểm thử hộp đen

| Kỹ thuật | Áp dụng |
| --- | --- |
| Phân vùng tương đương | Phân nhóm đầu vào đăng ký/đăng nhập (hợp lệ, sai định dạng email, trùng email `409`, sai mật khẩu `401`) và biểu mẫu tài sản. |
| Giá trị biên | Kiểm tra mật khẩu ở ngưỡng `7`, `8`, `72`, `73` byte UTF-8; số tiền giao dịch ở mức `< 0`, `0`, `1 ₫`, bằng đúng số dư ví và vượt số dư ví `1 ₫`. |
| Bảng quyết định | Kết hợp trạng thái `Access Token`, `credential digest`, quyền sở hữu `@userId` và `baseRevision` khi cho phép đọc/ghi API bảo vệ. |
| Chuyển trạng thái và bất biến | Kiểm tra vòng đời phiên (`Đăng nhập` → `Làm mới` → `Thu hồi khi đổi mật khẩu/đăng xuất`) và bất biến tổng thanh khoản khi chuyển tiền nội bộ. |

### 3.2.2. Kiểm thử hộp trắng

Nhóm phân tích đồ thị dòng điều khiển (CFG) cho các hàm giao dịch tài chính trọng yếu. Hình dưới minh họa đồ thị dòng điều khiển của nghiệp vụ chuyển tiền nội bộ giữa hai ví với độ phức tạp Cyclomatic `V(G) = 4`; cả bốn nhánh đường đi độc lập (trùng tài khoản nguồn/đích, số tiền không dương, vượt số dư khả dụng và ghi sổ nguyên tử bảo toàn tổng thanh khoản) đều được bao phủ trong [test/business_and_ui_exceptions_test.dart](test/business_and_ui_exceptions_test.dart).

![Đồ thị dòng điều khiển của nghiệp vụ chuyển tiền nội bộ](docs/images/do-thi-dong-dieu-khien.png)

### 3.3. Phương pháp thiết kế kiểm thử

### 3.3.1. Kiểm thử thủ công

Nhóm thực hiện kiểm thử khám phá và kiểm thử theo kịch bản trên máy ảo Android (`Pixel 9 Pro XL`) kết nối trực tiếp với máy chủ Express và SQL Server Express cục bộ. Mỗi ca kiểm thử ghi nhận rõ dữ liệu đầu vào, kết quả dự kiến, số liệu thực tế trước/sau thao tác và ảnh chụp minh chứng màn hình trong [docs/testing/MANUAL_TEST_CASES.md](docs/testing/MANUAL_TEST_CASES.md).

### 3.3.2. Kiểm thử tự động

| Mục đích | Vị trí chạy | Lệnh |
| --- | --- | --- |
| Kiểm tra định dạng và phân tích tĩnh Dart (90 tệp) | Thư mục gốc | `dart analyze --fatal-infos lib test integration_test` |
| Unit test số học VND, sổ cái và Widget Flutter (76 ca) | Thư mục gốc | `flutter test --reporter expanded` |
| Unit, bảo mật và hợp đồng REST API Backend (80 ca) | `backend/` | `npm test` |
| Kiểm thử thăm dò máy chủ Live HTTP thực tế (8 ca) | Thư mục gốc | `node docs/testing/scripts/live_api_probe.mjs` |
| Kiểm thử lược đồ và cô lập tài khoản SQL Server (4 ca) | `backend/` | `powershell -ExecutionPolicy Bypass -File scripts/test-sqlserver.ps1` |
| Kiểm thử tích hợp toàn luồng trên Android Emulator | Thư mục gốc | `flutter test integration_test/app_flow_test.dart` |

**Pipeline trên GitHub Actions**

- [AssetOne CI/CD](.github/workflows/ci.yml) tự động kích hoạt trên mỗi lượt `push` và `pull_request` vào nhánh `main` với 4 Job: phân tích tĩnh và chạy 76 ca Flutter test, chạy 80 ca Backend test kèm 8 ca Live HTTP Probe, biên dịch xác minh gói cài đặt Android APK và xuất báo cáo tổng kết kèm tạo tác kiểm thử.

![Pipeline GitHub Actions 4 Job chạy thành công trên nhánh main](docs/images/ci-github-actions.png)

## 4. Báo cáo kiểm thử

### 4.1. Báo cáo trường hợp kiểm thử

### 4.1.1. Giới thiệu

Hệ thống kiểm định ghi nhận tổng cộng **202 trường hợp kiểm thử** trên toàn bộ các tầng cùng **90 tệp mã nguồn Dart** được kiểm tra phân tích tĩnh. Toàn bộ **202/202 trường hợp đã thực thi và đạt 100%** sau khi hoàn tất kiểm thử hồi quy. Xem bảng tổng hợp dữ liệu tại [docs/testing/TEST_RESULTS_SUMMARY.csv](docs/testing/TEST_RESULTS_SUMMARY.csv) và danh mục kịch bản tại [docs/testing/MANUAL_TEST_CASES.md](docs/testing/MANUAL_TEST_CASES.md).

| Hạng mục | Đã thiết kế | Đạt |
| --- | ---: | ---: |
| Kiểm thử đơn vị và giao diện Widget Flutter (14 tệp) | 76 | 76 |
| Kiểm thử đơn vị, bảo mật và REST API Backend (17 tệp) | 80 | 80 |
| Kiểm thử máy chủ Live HTTP Endpoint Probe | 8 | 8 |
| Kiểm thử tích hợp lược đồ và cô lập dữ liệu SQL Server | 4 | 4 |
| Kịch bản nghiệp vụ chính và đối chiếu số liệu (`TC-FN-01..24`) | 24 | 24 |
| Kịch bản xử lý ngoại lệ trên giao diện thực tế (`TC-EX-11..20`) | 10 | 10 |
| **Tổng cộng** | **202** | **202** |

### 4.1.2. Đối chiếu số liệu trước và sau giao dịch

Đối với ứng dụng tài chính cá nhân, mỗi thao tác đều được đối chiếu số học chi tiết trước và sau giao dịch. Bảng dưới minh họa kết quả thực thi ca kiểm thử `TC-FN-07` khi chuyển nội bộ `20.000 ₫` từ **Ví cá nhân** sang **Tài khoản thanh toán**:

| Chỉ tiêu | Trước giao dịch | Sau giao dịch dự kiến | Kết quả thực tế |
| --- | ---: | ---: | ---: |
| Ví cá nhân (Tiền mặt) | `5.000.000 ₫` | `4.980.000 ₫` | `4.980.000 ₫` (Đạt) |
| Tài khoản thanh toán (Vietcombank) | `47.550.000 ₫` | `47.570.000 ₫` | `47.570.000 ₫` (Đạt) |
| Tổng số dư thanh khoản | `52.550.000 ₫` | `52.550.000 ₫` | `52.550.000 ₫` (Đạt) |
| Chi tiêu ngân sách phát sinh | `0 ₫` | `0 ₫` | `0 ₫` (Đạt) |

![Đối chiếu số liệu thực tế trước và sau giao dịch chuyển tiền nội bộ 20.000 đồng](docs/images/doi-chieu-chuyen-tien.png)

### 4.1.3. Thống kê kết quả thực thi

Ảnh chụp kết quả thực thi tự động ghi nhận **90 tệp Dart** chuẩn định dạng và không có cảnh báo phân tích tĩnh, **76/76 test Flutter** đạt và **80/80 test Backend** đạt, không phát sinh ca thất bại.

![Kết quả thực thi phân tích tĩnh, Flutter Test và Backend Test trên Terminal](docs/images/ket-qua-kiem-thu.png)

Lượt chạy pipeline tự động trên nhánh `main` của GitHub Actions đã hoàn tất cả 4 Job và xuất bản thành công gói cài đặt APK kiểm định. Xem trực tiếp tại [GitHub Actions CI Run](https://github.com/Odinthemthitcho/AssetOne/actions/runs/49272297649) · [Bản phát hành v0.3.0](https://github.com/Odinthemthitcho/AssetOne/releases/tag/v0.3.0).

### 4.2. Báo cáo lỗi

### 4.2.1. Phân loại lỗi theo mức độ nghiêm trọng

| Mã | Mức độ | Lỗi ghi nhận trong quá trình phát triển | Hướng xử lý và kiểm chứng |
| --- | --- | --- | --- |
| `BUG-01` | High | Ứng dụng trên Android Emulator không kết nối được máy chủ API do lệch cấu hình cổng cục bộ. | Đồng bộ `API_BASE_URL` sang `http://10.0.2.2:3001` trong [config/development.json](config/development.json); xác minh đăng nhập và đồng bộ thành công trên Emulator. |
| `BUG-02` | High | Backend không thiết lập được kết nối tới SQL Server Express cục bộ do chứng chỉ TLS tự ký. | Cấu hình tách biệt `DB_TRUST_SERVER_CERTIFICATE=true` cho môi trường phát triển cục bộ và bắt buộc xác thực chứng chỉ trên môi trường sản xuất; kiểm chứng `/api/readiness` đạt `200 OK`. |
| `BUG-03` | Medium | Màn hình Sổ Giao dịch hiển thị ký tự ô vuông ở cột số tiền do tham chiếu phông chữ `Outfit` chưa nhúng trong `pubspec.yaml`. | Chuẩn hóa kiểu chữ sang hệ thống `Theme` mặc định hỗ trợ đầy đủ ký tự tiếng Việt và dấu `₫`; bổ sung Widget test hồi quy kiểm tra hiển thị giao dịch. |
| `BUG-04` | Low | Các dịch vụ báo giá và định giá bên ngoài thiếu khả năng chạy kiểm thử lặp lại khi chưa cấu hình khóa API thương mại. | Bổ sung bộ kiểm thử giả lập phản hồi tất định kết hợp cơ chế **Fail-Closed** trả về thông báo rõ ràng khi thiếu khóa hoặc hết hạn báo giá. |

### 4.2.2. Thống kê lỗi

Báo cáo ghi nhận bốn lỗi phát hiện trong giai đoạn tích hợp hệ thống, gồm hai lỗi mức High, một lỗi mức Medium và một lỗi mức Low. Cả bốn lỗi đều đã được khắc phục triệt để và xác nhận qua bộ kiểm thử hồi quy tự động.

![Thống kê lỗi theo mức độ nghiêm trọng và trạng thái khắc phục](docs/images/thong-ke-loi.png)

![Đối chiếu giao diện Sổ Giao dịch trước và sau khi khắc phục lỗi phông chữ BUG-03](docs/images/sua-loi-bug03.png)

## 5. Hoàn thiện và mở rộng giải pháp

### 5.1. So sánh các phương án cải tiến

| Tiêu chí đánh giá | Phương án 1: Sao lưu đám mây mã hóa xác thực `AES-256-GCM` và kiểm soát đồng thời (Ưu tiên triển khai) | Phương án 2: Đồng bộ tự động biến động số dư ngân hàng thời gian thực qua Webhook |
| --- | --- | --- |
| Lợi ích nghiệp vụ | Bảo vệ an toàn toàn bộ danh mục 14 loại tài sản, giao dịch và ngân sách khi người dùng đổi hoặc mất thiết bị; chống ghi đè mất dữ liệu khi đăng nhập đa thiết bị. | Tự động hóa việc ghi nhận giao dịch tiền vào/ra tài khoản ngân hàng mà không cần nhập tay. |
| Độ phức tạp kỹ thuật | Trung bình — đòi hỏi thiết kế chuẩn mật mã xác thực có gắn dữ liệu bổ sung (`AAD`), quản lý vector khởi tạo `IV` ngẫu nhiên và khóa đồng thời lạc quan trên SQL Server. | Cao — phụ thuộc hạ tầng tên miền công khai cố định nhận Webhook, đối soát trùng lặp giao dịch liên ngân hàng và quy định cấp phép Open Banking. |
| Tính khả thi | Rất cao — chủ động hoàn toàn trên kiến trúc Flutter, Node.js `node:crypto` và bảng `portfolio_backup` của SQL Server hiện có. | Hạn chế trong phạm vi môi trường học thuật do yêu cầu tài khoản doanh nghiệp đối tác thanh toán và kênh kết nối ngân hàng thực. |

### 5.2. Sao lưu đám mây mã hóa xác thực AES-256-GCM

Nhóm đã lựa chọn và triển khai hoàn chỉnh **Phương án 1** ngay trong phiên bản hiện hành ([backend/src/routes/portfolio.routes.js](backend/src/routes/portfolio.routes.js)):

- **Mã hóa xác thực có gắn ngữ cảnh (`AEAD`):** Toàn bộ bản chụp danh mục được tuần tự hóa chuẩn, mã hóa bằng thuật toán `AES-256-GCM` với khóa 256-bit, vector `IV` 96-bit sinh ngẫu nhiên mật mã cho từng phiên bản và thẻ xác thực `AuthTag` 128-bit. Trường dữ liệu xác thực bổ sung `AAD` gắn chặt `userId` và số thứ tự `revision`, ngăn chặn mọi hành vi hoán đổi bản sao lưu giữa các tài khoản hoặc hạ cấp phiên bản cũ.
- **Kiểm soát đồng thời lạc quan (`Optimistic Concurrency Control`):** Câu lệnh `MERGE dbo.portfolio_backup WITH (HOLDLOCK)` trên SQL Server đối chiếu `baseRevision` do thiết bị gửi lên với `revision` hiện hành; nếu phát hiện xung đột ghi đồng thời từ thiết bị khác, API từ chối ghi đè với mã `HTTP 409 Conflict` để bảo toàn dữ liệu người dùng.
- **Kiểm chứng tự động:** Tính năng đã được kiểm thử toàn diện qua bộ test tự động tại [backend/test/portfolio-api.test.js](backend/test/portfolio-api.test.js) và luồng giao diện thực tế `TC-FN-23`, `TC-FN-24` trên Android Emulator.

![Giao diện sao lưu và khôi phục danh mục đám mây mã hóa AES-256-GCM trên Android](docs/images/ui-cloud-aes256.png)

---

Tài liệu bổ trợ trong kho mã nguồn: [Hướng dẫn đóng góp](CONTRIBUTING.md) · [Quy tắc ứng xử](CODE_OF_CONDUCT.md) · [Kiểm toán bảo mật](SECURITY_AUDIT.md) · [Tổng hợp kết quả kiểm thử](docs/testing/TEST_RESULTS_SUMMARY.csv) · Giấy phép [Apache-2.0](LICENSE).
