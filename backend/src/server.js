import 'dotenv/config';

import { randomUUID } from 'node:crypto';
import { isIPv4 } from 'node:net';
import express from 'express';
import cors from 'cors';
import helmet from 'helmet';

import { getPool } from './config/database.js';
import { accountDeletionRoutes } from './routes/account-deletion.routes.js';
import authRoutes from './routes/auth.routes.js';
import assetsRoutes from './routes/assets.routes.js';
import bankingRoutes from './routes/banking.routes.js';
import { liveMarketRoutes } from './routes/live-market.routes.js';
import marketRoutes from './routes/market.routes.js';
import valuationRoutes from './routes/valuation.routes.js';
import { portfolioRoutes } from './routes/portfolio.routes.js';
import verificationRoutes from './routes/verification.routes.js';
import { throttle } from './services/credentials.js';
import { MarketSourceNotConfigured } from './services/market-source-error.js';

const app = express();
const production = process.env.NODE_ENV === 'production';
const trustedProxyIp = process.env.TRUSTED_PROXY_IP?.trim();
if (production) {
  const required = ['DB_HOST', 'DB_USER', 'DB_PASSWORD', 'DB_NAME'];
  if (required.some((name) => !process.env[name]) ||
      !/^[a-f0-9]{64}$/i.test(process.env.JWT_SECRET ?? '') ||
      !/^[a-f0-9]{64}$/i.test(process.env.PORTFOLIO_KEY ?? '') ||
      process.env.DB_ENCRYPT === 'false' ||
      process.env.DB_TRUST_SERVER_CERTIFICATE === 'true') {
    throw new Error('Production requires SQL TLS, a JWT key and a portfolio key.');
  }
  if (trustedProxyIp && !isIPv4(trustedProxyIp)) {
    throw new Error('TRUSTED_PROXY_IP must be the deployment proxy IPv4 address.');
  }
  app.set('trust proxy', trustedProxyIp || 'loopback');
}

app.use(helmet());
app.use(cors({ origin: process.env.WEB_ORIGIN || false }));
app.use((req, res, next) => {
  res.set('Cache-Control', 'no-store');
  res.set('X-Request-Id', randomUUID());
  if (production && !req.secure && req.path !== '/api/health') {
    return res.status(426).json({ message: 'Hãy kết nối với AssetOne qua HTTPS.' });
  }
  next();
});
app.use('/api/portfolio', portfolioRoutes());
app.use(express.json({ limit: '10kb' }));
app.use('/api/auth', authRoutes);
app.use('/api/assets', assetsRoutes);
app.use('/api/verification', verificationRoutes);
app.use('/api/banking', bankingRoutes);
app.use('/api/market', liveMarketRoutes(), marketRoutes);
app.use('/api/valuation', valuationRoutes);
app.use('/account/delete', accountDeletionRoutes());

app.get('/api/health', (_req, res) => {
  res.json({ status: 'ok', service: 'AssetOne API' });
});

app.get(['/api/test-db', '/api/readiness'], throttle(20), async (_req, res) => {
  try {
    const pool = await getPool();
    const result = await pool.request().query(`
      SELECT CASE WHEN OBJECT_ID('assetone.login_session', 'U') IS NOT NULL
        AND OBJECT_ID('assetone.portfolio_backup', 'U') IS NOT NULL
        AND OBJECT_ID('assetone.delete_account', 'P') IS NOT NULL
        THEN 1 ELSE 0 END AS ready;
    `);
    if (result.recordset[0]?.ready === 1) return res.json({ status: 'success' });
  } catch {
    console.error('SQL Server readiness check failed');
  }
  res.status(503).json({ status: 'unavailable', message: 'Dịch vụ dữ liệu chưa sẵn sàng.' });
});

app.use((_req, res) => res.status(404).json({ message: 'Đường dẫn không tồn tại.' }));
app.use((error, _req, res, next) => {
  if (res.headersSent) return next(error);
  if (error.type === 'entity.parse.failed') return res.status(400).json({ message: 'JSON không hợp lệ.' });
  if (error.status === 413) return res.status(413).json({ message: 'Dữ liệu gửi lên quá lớn.' });
  const status = [400, 502, 503].includes(error.status) ? error.status : 500;
  if (status === 500) {
    console.error('Unhandled API error', { requestId: res.get('X-Request-Id') });
  }
  res.status(status).json({
    ...(error instanceof MarketSourceNotConfigured ? { code: error.code } : {}),
    message: status === 500 ? 'Không thể xử lý yêu cầu. Hãy thử lại.' : error.message,
  });
});

const port = Number(process.env.PORT || 3001);
let host = process.env.HOST || '127.0.0.1';
if (production) host = trustedProxyIp ? '0.0.0.0' : '127.0.0.1';
const server = app.listen(port, host, () => {
  console.log(`AssetOne API running at port ${server.address().port}`);
});
server.headersTimeout = 15000;
server.requestTimeout = 30000;
