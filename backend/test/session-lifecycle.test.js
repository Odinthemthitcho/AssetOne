import test from 'node:test';
import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';
import express from 'express';
import bcrypt from 'bcryptjs';
import { createAuthRoutes } from '../src/routes/auth.routes.js';
import { accountDeletionRoutes } from '../src/routes/account-deletion.routes.js';
import { createAuthMiddleware } from '../src/middleware/auth.middleware.js';
import { createSessionService } from '../src/services/sessions.js';

test('HTTP session lifecycle rotates, revokes and deletes only the authenticated account', async (t) => {
  process.env.JWT_SECRET = randomBytes(32).toString('hex');
  const profiles = new Map();
  const records = new Map();
  const password = 'assetone-test-password';
  const accounts = {
    async create(fields) {
      const user = { ...fields, userId: randomUUID(), status: 'active' };
      profiles.set(user.userId, user);
      return user;
    },
    async byEmail(email) { return [...profiles.values()].find((item) => item.email === email); },
    async byId(id) { return profiles.get(id); },
    async deleteAccount(user) { return profiles.delete(user.userId); },
  };
  const repository = {
    async create(user, _remember, sessionId, tokenHash) {
      const record = { ...user, sessionId, tokenHash, expiresAt: new Date(Date.now() + 60_000) };
      records.set(sessionId, record);
      return record;
    },
    async rotate(tokenHash, nextHash) {
      const record = [...records.values()].find((item) => item.tokenHash === tokenHash && profiles.has(item.userId));
      if (record) record.tokenHash = nextHash;
      return record;
    },
    async revoke(tokenHash) {
      for (const record of records.values()) if (record.tokenHash === tokenHash) records.delete(record.sessionId);
    },
    async findActive(userId, sessionId) {
      return records.get(sessionId)?.userId === userId ? profiles.get(userId) : undefined;
    },
  };
  const auth = createAuthMiddleware(repository);
  const app = express();
  app.use(express.json());
  app.use('/auth', createAuthRoutes({ accounts, service: createSessionService(repository), auth }));
  app.use('/account/delete', accountDeletionRoutes(accounts));
  app.get('/profile', auth, (req, res) => res.json({ id: req.auth.userId }));
  const server = app.listen(0, '127.0.0.1');
  t.after(() => server.close());
  await new Promise((resolve) => server.once('listening', resolve));
  const base = 'http://127.0.0.1:' + server.address().port;
  const call = (path, body, token) => fetch(base + path, {
    method: body ? 'POST' : 'GET',
    headers: { ...(body ? {'Content-Type': 'application/json'} : {}),
      ...(token ? {Authorization: 'Bearer ' + token} : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  const register = await call('/auth/register', { fullName: 'Test One', email: 'one@example.invalid', password });
  assert.equal(register.status, 201);
  const first = (await register.json()).data;
  assert.equal(first.user.passwordHash, undefined);
  assert.equal([...records.values()][0].tokenHash === first.refreshToken, false);
  assert.equal((await call('/profile', null, first.accessToken)).status, 200);
  const refresh = await call('/auth/refresh', { refreshToken: first.refreshToken });
  const next = (await refresh.json()).data;
  assert.notEqual(next.refreshToken, first.refreshToken);
  assert.equal((await call('/auth/refresh', { refreshToken: first.refreshToken })).status, 401);
  assert.equal((await call('/auth/logout', { refreshToken: next.refreshToken })).status, 204);
  assert.equal((await call('/profile', null, next.accessToken)).status, 401);

  const pastedEmail = '\u2066' + first.user.email.replace('@', '\u200b@') + '\u2069';
  const loginResponse = await call('/auth/login', { email: pastedEmail, password });
  assert.equal(loginResponse.status, 200);
  const login = (await loginResponse.json()).data;
  const second = await accounts.create({
    fullName: 'Test Two', email: 'two@example.invalid', passwordHash: await bcrypt.hash(password, 4),
  });
  assert.equal((await call('/auth/account/delete', { password, confirm: false }, login.accessToken)).status, 400);
  assert.equal((await call('/auth/account/delete', { password, confirm: true, userId: second.userId }, login.accessToken)).status, 204);
  assert.equal(await accounts.byId(first.user.userId), undefined);
  assert.equal((await accounts.byId(second.userId)).email, 'two@example.invalid');
  assert.equal((await call('/profile', null, login.accessToken)).status, 401);
  const webForm = await call('/account/delete');
  assert.match(await webForm.text(), /Xóa tài khoản AssetOne/);
});
