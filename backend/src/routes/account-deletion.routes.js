import { Router, urlencoded } from 'express';
import { users } from '../repositories/users.repository.js';
import {
  isPasswordInput, matchesPassword, normalizedEmail, throttle,
} from '../services/credentials.js';

function page(content) {
  return `<!doctype html>
<html lang="vi">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Xóa tài khoản AssetOne</title>
  <style>
    :root { color-scheme: light dark }
    body { font: 1rem / 1.6 system-ui, sans-serif; margin: 2rem auto; padding: 0 1rem; max-width: 34rem }
    form { display: grid; gap: .8rem }
    input, button { font: inherit; padding: .65rem; min-height: 2rem }
    label:has(+ input) { font-weight: 600 }
    #confirm { min-height: auto }
  </style>
</head>
<body>
  <main>
    <h1>Xóa tài khoản AssetOne</h1>
    ${content}
  </main>
</body>
</html>`;
}

const form = `
    <p>Thao tác này xóa tài khoản, dữ liệu trên máy chủ AssetOne và mọi phiên đăng nhập. Hãy xuất dữ liệu bạn cần giữ trước khi xác nhận.</p>
    <p>Để xóa sổ trên thiết bị đang dùng, hãy thực hiện trong mục Cá nhân của ứng dụng. Với các thiết bị khác, bạn có thể xóa dữ liệu ứng dụng trong cài đặt của thiết bị.</p>
    <form method="post" action="/account/delete">
      <label for="email">Email tài khoản</label>
      <input type="email" id="email" name="email" required maxlength="320" autocomplete="username">
      <label for="password">Mật khẩu hiện tại</label>
      <input type="password" id="password" name="password" required autocomplete="current-password">
      <label><input type="checkbox" id="confirm" name="confirm" value="yes" required> Tôi xác nhận xóa vĩnh viễn.</label>
      <button type="submit">Xóa tài khoản</button>
    </form>`;

export function accountDeletionRoutes(accounts = users) {
  const router = Router();
  router.get('/', (_req, res) => res.type('html').send(page(form)));
  router.post('/', throttle(8), urlencoded({ extended: false, limit: '4kb' }), async (req, res) => {
    if (req.get('Sec-Fetch-Site') === 'cross-site') {
      return res.status(403).type('html').send(page('<p>Mở trang AssetOne để xác nhận.</p>'));
    }
    const address = normalizedEmail(req.body?.email);
    const password = req.body?.password;
    if (!address || !isPasswordInput(password) || req.body?.confirm !== 'yes') {
      return res.status(400).type('html').send(page('<p role="alert">Vui lòng nhập đủ thông tin.</p>' + form));
    }
    try {
      const user = await accounts.byEmail(address);
      if (!await matchesPassword(password, user) || !await accounts.deleteAccount(user)) {
        return res.status(403).type('html').send(page('<p role="alert">Email hoặc mật khẩu không đúng.</p>' + form));
      }
    } catch {
      console.error('Account deletion failed');
      return res.status(503).type('html').send(page('<p role="alert">Chưa thể hoàn tất yêu cầu. Vui lòng thử lại.</p>' + form));
    }
    return res.type('html').send(page('<p>Đã xóa tài khoản và dữ liệu trên máy chủ AssetOne.</p>'));
  });
  return router;
}
