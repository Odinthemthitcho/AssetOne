# Bảo mật và dữ liệu cá nhân

| Khu vực | Kiểm soát đã triển khai | Còn cần kiểm tra |
| --- | --- | --- |
| Phiên | JWT HS256 có issuer, audience, ID phiên và thời hạn 15 phút. Refresh lưu hash, dùng một lần, hạn tối đa 30 ngày khi ghi nhớ. Flutter dùng secure storage. | Hạn chế lưu lượng đa máy chủ và kịch bản đổi khóa trên môi trường đích. |
| Xác thực | Bcrypt cost 12, kiểm tra chiều dài theo UTF-8, giới hạn tần suất, OTP qua email. Đổi mật khẩu thu hồi các phiên hiện có. | Dịch vụ email và chính sách xác nhận email khi đăng ký. |
| SQL và sở hữu | Tham số SQL; route danh mục lọc theo user; backend xác định user từ JWT. Xóa tài khoản chạy trong transaction. | Cần thêm ràng buộc sở hữu chéo cho các bảng nghiệp vụ chuẩn hóa trước khi mở API ghi trực tiếp. |
| Giao thông | Release Flutter chỉ dùng HTTPS. Node production lắng nghe loopback sau TLS proxy và yêu cầu SQL TLS xác thực chứng thư. | Kiểm tra cấu hình proxy, chứng thư, CORS theo tên miền và giới hạn tần suất triển khai thực tế. |
| Dữ liệu | Cloud backup AES-256-GCM gắn user và revision. Tệp ứng dụng nằm trong vùng dữ liệu ứng dụng Android, backup hệ thống đã tắt. | Mã hóa sổ local độc lập, lưu giữ/xóa snapshot vận hành và tệp do bộ lưu trữ bên ngoài quản lý. |
| Nhật ký | Mã yêu cầu, loại lỗi và trạng thái. Các API nguồn giữ khóa trên máy chủ. | Kiểm tra proxy và công cụ theo dõi sản xuất để bảo vệ URL callback và dữ liệu cần giữ kín. |
| Nhà cung cấp | Vucar nhận cấu hình xe và số km. bds.chat nhận khu vực, loại và đối chiếu diện tích tại máy chủ. SSI nhận mã và quyền Market Data. | Duyệt phạm vi sử dụng và phân phối từng nguồn khi phát hành. |

Xóa tài khoản từ web có hiệu lực với dữ liệu trên máy chủ. Sổ trên các thiết bị khác nằm trong vùng dữ liệu cục bộ của từng thiết bị. Đăng xuất lúc mất kết nối xóa phiên cục bộ và báo người dùng khi máy chủ chưa xác nhận thu hồi.
