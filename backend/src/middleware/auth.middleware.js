
import jwt from 'jsonwebtoken';

const JWT_ISSUER = 'assetone-api';
const JWT_AUDIENCE = 'assetone-mobile';

const UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function requireAuth(req, res, next) {
  const authorization = req.headers.authorization;

  if (
    typeof authorization !== 'string' ||
    !authorization.startsWith('Bearer ')
  ) {
    return res.status(401).json({
      status: 'error',
      message: 'Bạn chưa đăng nhập.',
    });
  }

  const token = authorization.slice(7).trim();

  if (!token) {
    return res.status(401).json({
      status: 'error',
      message: 'Access token không hợp lệ.',
    });
  }

  if (!process.env.JWT_SECRET) {
    console.error('JWT_SECRET is not configured.');

    return res.status(500).json({
      status: 'error',
      message: 'Authentication is not configured.',
    });
  }

  try {
    const payload = jwt.verify(token, process.env.JWT_SECRET, {
      algorithms: ['HS256'],
      issuer: JWT_ISSUER,
      audience: JWT_AUDIENCE,
    });

    if (
      !payload ||
      typeof payload !== 'object' ||
      typeof payload.sub !== 'string' ||
      !UUID_PATTERN.test(payload.sub)
    ) {
      return res.status(401).json({
        status: 'error',
        message: 'Thông tin đăng nhập không hợp lệ.',
      });
    }

    req.auth = {
      userId: payload.sub,
      email:
        typeof payload.email === 'string'
          ? payload.email
          : null,
    };

    return next();

  } catch (error) {
    return res.status(401).json({
      status: 'error',
      message: 'Phiên đăng nhập không hợp lệ hoặc đã hết hạn.',
    });
  }
}
