import { Router } from 'express';
import bcrypt from 'bcryptjs';
import { requireAuth } from '../middleware/auth.middleware.js';
import { users } from '../repositories/users.repository.js';
import {
  isPasswordInput, matchesPassword, normalizedEmail, throttle, validPassword,
} from '../services/credentials.js';
import { createSessionService, isRefreshToken } from '../services/sessions.js';
import { recoveryRoutes } from './recovery.routes.js';

const invalidSession = (res) => res.status(401).json({
  code: 'session_expired',
  message: 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
});
const failedCredentials = (res) => res.status(401).json({
  message: 'Email hoặc mật khẩu không đúng.',
});

export function createAuthRoutes({
  accounts = users, service = createSessionService(), auth = requireAuth,
} = {}) {
  const router = Router();
  router.use('/reset', recoveryRoutes());
  router.use(throttle(60));
  const credentialsLimit = throttle(12);

  router.post('/register', credentialsLimit, async (req, res) => {
    const { fullName, email, password } = req.body ?? {};
    const name = typeof fullName === 'string' ? fullName.trim() : '';
    const address = normalizedEmail(email);
    if (!name || name.length > 200 || !address || !validPassword(password)) {
      return res.status(400).json({
        message: 'Kiểm tra họ tên, email và mật khẩu từ 8 ký tự, tối đa 72 byte UTF-8.',
      });
    }
    const passwordHash = await bcrypt.hash(password, 12);
    try {
      const user = await accounts.create({ fullName: name, email: address, passwordHash });
      const data = await service.issue(user, true);
      return data ? res.status(201).json({ data }) : invalidSession(res);
    } catch (error) {
      const number = error.number ?? error.originalError?.info?.number;
      if (number === 2601 || number === 2627) {
        return res.status(409).json({ message: 'Email đã được đăng ký.' });
      }
      throw error;
    }
  });

  router.post('/login', credentialsLimit, async (req, res) => {
    const { email, password, rememberMe } = req.body ?? {};
    const address = normalizedEmail(email);
    if (!address) {
      return res.status(400).json({ code: 'invalid_login_email', message: 'Nhập email hợp lệ.' });
    }
    if (!isPasswordInput(password)) {
      return res.status(400).json({
        code: 'invalid_login_password',
        message: typeof password === 'string' && password.length > 0
          ? 'Mật khẩu vượt quá 72 byte UTF-8. Hãy nhập lại mật khẩu đã đăng ký.'
          : 'Nhập mật khẩu.',
      });
    }
    if (rememberMe !== undefined && typeof rememberMe !== 'boolean') {
      return res.status(400).json({
        code: 'invalid_login_options',
        message: 'Tùy chọn Ghi nhớ không hợp lệ. Hãy thử đổi tùy chọn rồi đăng nhập lại.',
      });
    }
    const user = await accounts.byEmail(address);
    if (!await matchesPassword(password, user)) return failedCredentials(res);
    const data = await service.issue(user, rememberMe === true);
    return data ? res.json({ data }) : invalidSession(res);
  });

  router.post('/refresh', async (req, res) => {
    const token = req.body?.refreshToken;
    if (!isRefreshToken(token)) return invalidSession(res);
    const data = await service.refresh(token);
    return data ? res.json({ data }) : invalidSession(res);
  });

  router.post('/logout', async (req, res) => {
    const token = req.body?.refreshToken;
    if (isRefreshToken(token)) await service.revoke(token);
    res.status(204).end();
  });

  router.post('/account/delete', auth, credentialsLimit, async (req, res) => {
    const { password, confirm } = req.body ?? {};
    if (confirm !== true || !isPasswordInput(password)) {
      return res.status(400).json({ message: 'Nhập mật khẩu và xác nhận xóa tài khoản.' });
    }
    const user = await accounts.byId(req.auth.userId);
    if (!await matchesPassword(password, user)) {
      return res.status(403).json({ message: 'Mật khẩu hiện tại không đúng.' });
    }
    if (!await accounts.deleteAccount(user)) return invalidSession(res);
    res.status(204).end();
  });
  return router;
}

export default createAuthRoutes();
