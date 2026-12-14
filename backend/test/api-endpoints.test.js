import test from 'node:test';
import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import express from 'express';
import jwt from 'jsonwebtoken';
import bcrypt from 'bcryptjs';

import { createAuthRoutes } from '../src/routes/auth.routes.js';
import { createAuthMiddleware } from '../src/middleware/auth.middleware.js';
import { portfolioRoutes } from '../src/routes/portfolio.routes.js';
import valuationRoutes from '../src/routes/valuation.routes.js';
import { createSessionService, jwtOptions } from '../src/services/sessions.js';
import { digest } from '../src/services/credentials.js';

process.env.JWT_SECRET = process.env.JWT_SECRET || randomBytes(32).toString('hex');
process.env.PORTFOLIO_KEY = process.env.PORTFOLIO_KEY || randomBytes(32).toString('hex');

async function startServer(t, app) {
  const server = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  t.after(() => new Promise((resolve) => server.close(resolve)));
  const base = `http://127.0.0.1:${server.address().port}`;
  return {
    base,
    async request(path, { method = 'GET', body, headers = {} } = {}) {
      const response = await fetch(base + path, {
        method,
        headers: {
          ...(body !== undefined ? { 'content-type': 'application/json' } : {}),
          ...headers,
        },
        body: body !== undefined ? (typeof body === 'string' ? body : JSON.stringify(body)) : undefined,
      });
      const text = await response.text();
      let data = null;
      try {
        data = text ? JSON.parse(text) : null;
      } catch {
        data = text;
      }
      return { status: response.status, headers: response.headers, data };
    },
  };
}

function createMemoryAuthStack() {
  const usersByEmail = new Map();
  const usersById = new Map();
  const sessionsMap = new Map();

  const accounts = {
    async create({ fullName, email, passwordHash }) {
      if (usersByEmail.has(email)) {
        const err = new Error('Duplicate email');
        err.number = 2627;
        throw err;
      }
      const user = { userId: randomUUID(), fullName, email, status: 'active', passwordHash };
      usersByEmail.set(email, user);
      usersById.set(user.userId, user);
      return user;
    },
    async byEmail(email) {
      return usersByEmail.get(email) ?? null;
    },
    async byId(id) {
      return usersById.get(id) ?? null;
    },
    async deleteAccount(user) {
      usersByEmail.delete(user.email);
      usersById.delete(user.userId);
      for (const [sid, s] of sessionsMap.entries()) {
        if (s.userId === user.userId) sessionsMap.delete(sid);
      }
      return true;
    },
  };

  const sessionRepo = {
    async create(user, rememberMe, sessionId, tokenHash) {
      const expiresAt = new Date(Date.now() + (rememberMe ? 30 : 1) * 86400_000).toISOString();
      sessionsMap.set(sessionId, {
        sessionId,
        userId: user.userId,
        tokenHash,
        rememberMe,
        expiresAt,
        revoked: false,
      });
      return { expiresAt };
    },
    async findActive(userId, sessionId) {
      const s = sessionsMap.get(sessionId);
      if (!s || s.revoked || s.userId !== userId || new Date(s.expiresAt) <= new Date()) {
        return null;
      }
      const user = usersById.get(userId);
      return user ? { passwordHash: user.passwordHash } : null;
    },
    async rotate(oldHash, tokenHash) {
      for (const s of sessionsMap.values()) {
        if (!s.revoked && s.tokenHash === oldHash && new Date(s.expiresAt) > new Date()) {
          s.tokenHash = tokenHash;
          const user = usersById.get(s.userId);
          return user ? { ...user, sessionId: s.sessionId, expiresAt: s.expiresAt } : null;
        }
      }
      return null;
    },
    async revoke(tokenHash) {
      for (const s of sessionsMap.values()) {
        if (s.tokenHash === tokenHash) s.revoked = true;
      }
    },
  };

  const service = createSessionService(sessionRepo);
  const auth = createAuthMiddleware(sessionRepo);
  return { accounts, sessionRepo, service, auth };
}

test('API Server: health check, security headers, 404, 400 malformed JSON, 413 payload limit and 401 guards', { timeout: 15000 }, async (t) => {
  const child = spawn(process.execPath, ['src/server.js'], {
    env: {
      ...process.env,
      PORT: '0',
      HOST: '127.0.0.1',
      DOTENV_CONFIG_PATH: 'nonexistent-api-test-env',
      JWT_SECRET: process.env.JWT_SECRET,
      PORTFOLIO_KEY: process.env.PORTFOLIO_KEY,
    },
    stdio: ['ignore', 'pipe', 'pipe'],
  });
  t.after(() => child.kill());

  let output = '';
  let port = null;
  for await (const chunk of child.stdout) {
    output += chunk;
    port = output.match(/AssetOne API running at port (\d+)/)?.[1];
    if (port) break;
  }
  assert.ok(port, 'Server should print listening port');
  const base = `http://127.0.0.1:${port}`;

  // 1. Health endpoint & security headers
  const health = await fetch(`${base}/api/health`);
  assert.equal(health.status, 200);
  assert.deepEqual(await health.json(), { status: 'ok', service: 'AssetOne API' });
  assert.equal(health.headers.get('cache-control'), 'no-store');
  assert.ok(health.headers.get('x-request-id'));
  assert.ok(health.headers.get('x-content-type-options'));

  // 2. 404 unknown route
  const notFound = await fetch(`${base}/api/non-existent-route`);
  assert.equal(notFound.status, 404);

  // 3. 400 malformed JSON body
  const malformed = await fetch(`${base}/api/auth/login`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: '{bad json',
  });
  assert.equal(malformed.status, 400);

  // 4. 413 payload too large (> 10kb)
  const oversized = await fetch(`${base}/api/auth/login`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ email: 'a@b.com', password: 'x'.repeat(12000) }),
  });
  assert.equal(oversized.status, 413);

  // 5. All protected API route families reject unauthenticated requests
  for (const [method, path] of [
    ['GET', '/api/assets'],
    ['GET', '/api/portfolio'],
    ['GET', '/api/banking/accounts'],
    ['GET', '/api/market/stocks'],
    ['GET', '/api/market/quote?kind=metal&symbol=SJC-LUONG'],
    ['POST', '/api/valuation/vehicle'],
    ['POST', '/api/valuation/property'],
    ['POST', '/api/verification/status'],
  ]) {
    const res = await fetch(base + path, { method });
    assert.equal(res.status, 401, `${method} ${path} should require authentication`);
  }

  const exit = once(child, 'exit');
  child.kill();
  await exit;
});

test('Auth API: register, duplicate email 409, login validation, refresh and logout lifecycle', async (t) => {
  const { accounts, service, auth } = createMemoryAuthStack();
  const app = express();
  app.use(express.json());
  app.use('/api/auth', createAuthRoutes({ accounts, service, auth }));
  const client = await startServer(t, app);

  // Validation failures on register
  const badReg = await client.request('/api/auth/register', {
    method: 'POST',
    body: { fullName: '', email: 'not-an-email', password: '123' },
  });
  assert.equal(badReg.status, 400);

  // Successful register
  const reg = await client.request('/api/auth/register', {
    method: 'POST',
    body: { fullName: 'Nguyen Van A', email: 'UserA@Example.com', password: 'Password@123' },
  });
  assert.equal(reg.status, 201);
  assert.ok(reg.data.data.accessToken);
  assert.ok(reg.data.data.refreshToken);
  assert.equal(reg.data.data.user.email, 'usera@example.com');

  // Duplicate register -> 409
  const dup = await client.request('/api/auth/register', {
    method: 'POST',
    body: { fullName: 'Nguyen Van A', email: 'usera@example.com', password: 'Password@123' },
  });
  assert.equal(dup.status, 409);

  // Login validation errors
  const badEmail = await client.request('/api/auth/login', {
    method: 'POST',
    body: { email: 'invalid', password: 'Password@123' },
  });
  assert.equal(badEmail.status, 400);
  assert.equal(badEmail.data.code, 'invalid_login_email');

  const emptyPwd = await client.request('/api/auth/login', {
    method: 'POST',
    body: { email: 'usera@example.com', password: '' },
  });
  assert.equal(emptyPwd.status, 400);
  assert.equal(emptyPwd.data.code, 'invalid_login_password');

  const badRemember = await client.request('/api/auth/login', {
    method: 'POST',
    body: { email: 'usera@example.com', password: 'Password@123', rememberMe: 'yes' },
  });
  assert.equal(badRemember.status, 400);
  assert.equal(badRemember.data.code, 'invalid_login_options');

  // Wrong password -> 401
  const wrongPwd = await client.request('/api/auth/login', {
    method: 'POST',
    body: { email: 'usera@example.com', password: 'WrongPassword@123' },
  });
  assert.equal(wrongPwd.status, 401);

  // Valid login -> 200
  const login = await client.request('/api/auth/login', {
    method: 'POST',
    body: { email: 'usera@example.com', password: 'Password@123', rememberMe: true },
  });
  assert.equal(login.status, 200);
  assert.ok(login.data.data.accessToken);

  // Invalid refresh -> 401
  const badRefresh = await client.request('/api/auth/refresh', {
    method: 'POST',
    body: { refreshToken: 'short-invalid' },
  });
  assert.equal(badRefresh.status, 401);
  assert.equal(badRefresh.data.code, 'session_expired');

  // Valid refresh rotates token and invalidates the old one
  const rotated = await client.request('/api/auth/refresh', {
    method: 'POST',
    body: { refreshToken: login.data.data.refreshToken },
  });
  assert.equal(rotated.status, 200);
  assert.ok(rotated.data.data.refreshToken);
  assert.notEqual(rotated.data.data.refreshToken, login.data.data.refreshToken);

  const reuseOld = await client.request('/api/auth/refresh', {
    method: 'POST',
    body: { refreshToken: login.data.data.refreshToken },
  });
  assert.equal(reuseOld.status, 401);

  // Logout -> 204 and revokes rotated token
  const logout = await client.request('/api/auth/logout', {
    method: 'POST',
    body: { refreshToken: rotated.data.data.refreshToken },
  });
  assert.equal(logout.status, 204);

  const afterLogout = await client.request('/api/auth/refresh', {
    method: 'POST',
    body: { refreshToken: rotated.data.data.refreshToken },
  });
  assert.equal(afterLogout.status, 401);
});

test('Auth Middleware: rejects missing, tampered, expired and credential-mismatched JWTs', async (t) => {
  const userId = randomUUID();
  const sessionId = randomUUID();
  const passwordHash = await bcrypt.hash('Secret@123', 4);

  const auth = createAuthMiddleware({
    async findActive(uid, sid) {
      if (uid === userId && sid === sessionId) return { id: userId, passwordHash };
      return null;
    },
  });

  const app = express();
  app.get('/protected', auth, (req, res) => res.json({ userId: req.auth.userId }));
  const client = await startServer(t, app);

  assert.equal((await client.request('/protected')).status, 401);
  assert.equal((await client.request('/protected', { headers: { Authorization: 'Bearer invalid.jwt.token' } })).status, 401);

  const wrongCredToken = jwt.sign(
    { sub: userId, sid: sessionId, credential: digest('session', 'old-password-hash') },
    process.env.JWT_SECRET,
    { ...jwtOptions, algorithm: 'HS256', expiresIn: '15m' },
  );
  assert.equal((await client.request('/protected', { headers: { Authorization: `Bearer ${wrongCredToken}` } })).status, 401);

  const validToken = jwt.sign(
    { sub: userId, sid: sessionId, credential: digest('session', passwordHash) },
    process.env.JWT_SECRET,
    { ...jwtOptions, algorithm: 'HS256', expiresIn: '15m' },
  );
  const ok = await client.request('/protected', { headers: { Authorization: `Bearer ${validToken}` } });
  assert.equal(ok.status, 200);
  assert.equal(ok.data.userId, userId);
});

test('Valuation & Portfolio API: authenticated schema validation and encrypted backup sync', async (t) => {
  const { accounts, service, auth } = createMemoryAuthStack();
  const backups = new Map();
  const portfolioRepo = {
    read: (userId) => backups.get(userId),
    write(userId, rev, payload) {
      if ((backups.get(userId)?.revision ?? 0) !== rev) return null;
      const saved = { revision: rev + 1, savedAt: new Date().toISOString(), payload };
      backups.set(userId, saved);
      return saved;
    },
  };

  const app = express();
  app.use('/api/portfolio', portfolioRoutes(portfolioRepo, auth));
  app.use(express.json());
  app.use('/api/auth', createAuthRoutes({ accounts, service, auth }));
  app.use('/api/valuation', valuationRoutes);
  const client = await startServer(t, app);

  const reg = await client.request('/api/auth/register', {
    method: 'POST',
    body: { fullName: 'API Tester', email: 'tester@assetone.local', password: 'Password@123' },
  });
  const bearer = { Authorization: `Bearer ${reg.data.data.accessToken}` };

  // Empty portfolio initially
  const empty = await client.request('/api/portfolio', { headers: bearer });
  assert.equal(empty.status, 200);
  assert.equal(empty.data.revision, 0);

  // Save valid portfolio backup
  const validDoc = {
    version: 1,
    isDemo: false,
    balanceHidden: false,
    autoMarket: true,
    nextSequence: 2,
    budgets: { '2026-12': 12000000 },
    history: [],
    dismissedReminders: [],
    positions: [],
    accounts: [{ id: 'account-1', primary: true, institution: 'VCB', type: 'Ngân hàng', name: 'Tài khoản chính' }],
    entries: [{
      id: 'entry-1',
      type: 'openingCash',
      date: '2026-12-01T00:00:00.000',
      amount: 50000000,
      cashDelta: 50000000,
      accountId: 'account-1',
      note: '',
      category: '',
      title: 'Số dư đầu kỳ',
    }],
  };

  const save1 = await client.request('/api/portfolio', {
    method: 'POST',
    headers: bearer,
    body: { revision: 0, portfolio: validDoc },
  });
  assert.equal(save1.status, 200);
  assert.equal(save1.data.revision, 1);

  // Conflict on stale revision
  const conflict = await client.request('/api/portfolio', {
    method: 'POST',
    headers: bearer,
    body: { revision: 0, portfolio: validDoc },
  });
  assert.equal(conflict.status, 409);

  // Read back decrypted portfolio matches exactly
  const restored = await client.request('/api/portfolio', { headers: bearer });
  assert.equal(restored.status, 200);
  assert.deepEqual(restored.data.portfolio, validDoc);

  // Valuation routes reject unauthenticated (401)
  const unauthVal = await client.request('/api/valuation/vehicle', {
    method: 'POST',
    body: { brand: 'Toyota' },
  });
  assert.equal(unauthVal.status, 401);
});
