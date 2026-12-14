# Triển khai AssetOne trên Docker

Kho mã nguồn cung cấp hai chế độ chạy bằng Docker Compose:

1. **Chế độ cục bộ tự động trọn gói ([docker-compose.yml](docker-compose.yml)):** Khởi chạy đồng bộ bốn container `sqlserver` (SQL Server 2022), `db-init` (tự động tạo cơ sở dữ liệu `AssetOne`, nạp lược đồ `assetone_sqlserver_fixed.sql` và chạy ba migration `001`–`003`), `api` (Node.js / Express) và `caddy` (Reverse Proxy) chỉ bằng một lệnh `docker compose up -d --build` ngay sau khi clone.
2. **Chế độ triển khai máy chủ HTTPS ([compose.production.yaml](compose.production.yaml)):** Điện thoại kết nối tới API qua tên miền HTTPS (hoặc qua mạng riêng [compose.tailscale.yaml](compose.tailscale.yaml), [compose.windows.yaml](compose.windows.yaml), [compose.cloudflare.yaml](compose.cloudflare.yaml)). Docker Compose chạy API Node.js ở chế độ `NODE_ENV=production` sau Caddy Reverse Proxy và kết nối SQL Server qua TLS xác thực chứng chỉ.

---

## A. Chạy nhanh cục bộ trọn gói bằng Docker

```bash
docker compose up -d --build
docker compose ps
```

- **Caddy Reverse Proxy:** `http://localhost:8088`
- **Backend API:** `http://localhost:3001` (ánh xạ `http://10.0.2.2:3001` cho Android Emulator)
- **Kiểm tra sẵn sàng:** `curl -fsS http://localhost:8088/api/readiness` trả về `{"status":"success"}`
- **SQL Server 2022:** `localhost:14333` (tài khoản `sa`, mật khẩu mặc định cục bộ `AssetOne@2026!Local`)

---

## B. Triển khai máy chủ HTTPS với tên miền riêng

### 1. Chuẩn bị máy chủ và cơ sở dữ liệu

- Dùng VPS hoặc máy chủ chạy Docker Engine với Docker Compose. Điện thoại vẫn vào được ứng dụng khi máy cá nhân tắt nếu API và cơ sở dữ liệu đều chạy trên máy chủ.
- Trỏ bản ghi DNS của tên miền API, ví dụ `api.tenmiencuaban.vn`, tới máy chủ. Mở cổng TCP 80 và 443 trên máy chủ. Caddy dùng tên miền này để cấp và gia hạn chứng chỉ HTTPS.
- Với cơ sở dữ liệu mới trên SQL Server 2019 trở lên, chạy `backend/schema/assetone_sqlserver_fixed.sql` rồi áp dụng ba tệp trong `backend/migrations` theo thứ tự `001`, `002`, `003`. `DB_HOST` phải là tên DNS mà container phân giải được và khớp với chứng chỉ TLS của SQL Server.

### 2. Điền thông tin triển khai

Tạo tệp cấu hình riêng từ mẫu [.env.docker.example](.env.docker.example):

```bash
cp .env.docker.example .env.docker
chmod 600 .env.docker
```

Với PowerShell, dùng `Copy-Item .env.docker.example .env.docker`.

1. Đặt `ASSETONE_DOMAIN` bằng tên miền API, ví dụ `api.tenmiencuaban.vn`.
2. Điền `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER` và `DB_PASSWORD` theo SQL Server đích.
3. Điền `JWT_SECRET`, `PORTFOLIO_KEY` và `INTEGRATION_KEY` (mỗi khóa 32 byte ngẫu nhiên dạng hex 64 ký tự sinh bằng `node -e "console.log(require('node:crypto').randomBytes(32).toString('hex'))"`).
4. Điền tùy chọn Gmail, SePay hoặc nguồn giá nếu tài khoản dịch vụ đã được cấp.

Nếu SQL Server dùng CA riêng, gắn chứng chỉ CA dạng PEM qua `DB_TLS_CA_FILE` và `DB_TLS_SERVER_NAME` (xem mẫu trong [compose.windows.yaml](compose.windows.yaml)).

### 3. Build và chạy API HTTPS

```bash
docker compose -f compose.production.yaml --env-file .env.docker config --quiet
docker compose -f compose.production.yaml --env-file .env.docker up --build -d --wait
docker compose -f compose.production.yaml --env-file .env.docker ps
```

Kiểm tra trạng thái máy chủ và cơ sở dữ liệu:

```bash
curl -fsS https://api.tenmiencuaban.vn/api/health
curl -fsS https://api.tenmiencuaban.vn/api/readiness
```

### 4. Build Android trỏ tới API HTTPS

Khi `/api/readiness` trả về `{"status":"success"}`, chạy script PowerShell tại thư mục gốc để biên dịch APK kết nối tới tên miền HTTPS:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\build-android-https.ps1 -ApiDomain api.tenmiencuaban.vn
```
