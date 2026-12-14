# Phạm vi API AssetOne

| Nhóm | API | Nơi dùng |
| --- | --- | --- |
| Hạ tầng | GET `/api/health`, GET `/api/readiness` | Health tiến trình và xác nhận schema SQL Server đã sẵn sàng. |
| Auth | POST `/api/auth/register`, `/login`, `/refresh`, `/logout` | Xác thực Flutter, `FlutterSecureStorage` và xoay vòng phiên. |
| Khôi phục mật khẩu | POST `/api/auth/reset/request`, `/verify`, `/confirm` | Biểu mẫu email, mã xác minh OTP dùng một lần và đặt mật khẩu mới. |
| Xóa tài khoản | POST `/api/auth/account/delete`, GET/POST `/account/delete` | Xác nhận xóa tài khoản và dữ liệu máy chủ trong giao dịch SQL. |
| Danh mục máy chủ | GET `/api/assets` | Đọc danh sách tài sản SQL cô lập theo chủ sở hữu `@userId`. |
| Sao lưu đám mây | GET/POST `/api/portfolio` | Đọc/ghi bản sao lưu mã hóa `AES-256-GCM` kiểm soát xung đột `HTTP 409`. |
| Dữ liệu thị trường | GET `/api/market/stocks`, `/quote`, `/history`, POST `/wallet-balance` | Tra cứu mã chứng khoán, báo giá, lịch sử giá và số dư ví On-chain công khai. |
| Giá trực tiếp | GET `/api/market/live?symbol=SSI` | Luồng `SSE` bảo vệ bằng JWT từ nguồn WebSocket chứng khoán. |
| Định giá ô tô | POST `/api/valuation/vehicle/variants`, `/vehicle` | Danh mục phiên bản và khoảng giá tham khảo VND từ Vucar. |
| Định giá nhà/đất | POST `/api/valuation/property` | Đối chiếu tin rao cùng khu vực, loại hình và biên độ ±25% diện tích. |
| Xác minh & ngân hàng | `/api/verification/*`, `/api/banking/*` | Đối chiếu nguồn tham khảo, lưu mã băm chứng từ `SHA-256` và đọc tài khoản qua SePay OAuth. |
