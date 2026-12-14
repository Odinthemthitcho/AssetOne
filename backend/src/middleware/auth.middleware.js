import jwt from 'jsonwebtoken';
import { digest } from '../services/credentials.js';
import { jwtOptions, sessions, uuid } from '../services/sessions.js';

const unauthorized = (res) => res.status(401).json({
  code: 'session_expired',
  message: 'Phiên đăng nhập không hợp lệ hoặc đã hết hạn.',
});

export function createAuthMiddleware(repo = sessions) {
  return async (req, res, next) => {
    const token = /^Bearer (\S+)$/i.exec(req.get('Authorization') ?? '')?.[1];
    if (!token) return unauthorized(res);
    if (!process.env.JWT_SECRET) {
      return res.status(503).json({ message: 'Máy chủ chưa cấu hình đăng nhập.' });
    }

    let payload;
    try {
      payload = jwt.verify(token, process.env.JWT_SECRET,
        { ...jwtOptions, algorithms: ['HS256'] });
    } catch {
      return unauthorized(res);
    }
    if (!payload || typeof payload !== 'object' ||
        typeof payload.sub !== 'string' || !uuid.test(payload.sub) ||
        typeof payload.sid !== 'string' || !uuid.test(payload.sid) ||
        !Number.isInteger(payload.exp)) return unauthorized(res);

    let user;
    try {
      user = await repo.findActive(payload.sub, payload.sid);
    } catch {
      return res.status(503).json({ message: 'Không thể kiểm tra phiên. Hãy thử lại.' });
    }
    if (!user?.passwordHash || payload.credential !== digest('session', user.passwordHash)) {
      return unauthorized(res);
    }
    req.auth = { userId: payload.sub, sessionId: payload.sid };
    return next();
  };
}

export const requireAuth = createAuthMiddleware();
