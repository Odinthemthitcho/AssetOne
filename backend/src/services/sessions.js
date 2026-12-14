import { randomBytes, randomUUID } from 'node:crypto';
import jwt from 'jsonwebtoken';
import { getPool, sql } from '../config/database.js';
import { digest } from './credentials.js';

export const jwtOptions = Object.freeze({
  issuer: 'assetone-api',
  audience: 'assetone-mobile',
});
export const uuid = /^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i;
export const isRefreshToken = (token) =>
  typeof token === 'string' && /^[0-9a-f]{64}$/.test(token);

const newToken = () => randomBytes(32).toString('hex');
const refreshHash = (token) => digest('refresh', token);

export const sessions = {
  async create(user, rememberMe, sessionId, tokenHash) {
    const request = (await getPool()).request()
      .input('userId', sql.UniqueIdentifier, user.userId)
      .input('sessionId', sql.UniqueIdentifier, sessionId)
      .input('passwordHash', sql.NVarChar(sql.MAX), user.passwordHash)
      .input('tokenHash', sql.NVarChar(255), tokenHash)
      .input('rememberMe', sql.Bit, rememberMe)
      .input('days', sql.Int, rememberMe ? 30 : 1);
    const result = await request.query(`
      INSERT INTO assetone.login_session
        (session_id, user_id, refresh_token_hash, remember_me, expires_at)
      OUTPUT INSERTED.expires_at AS expiresAt
      SELECT @sessionId, user_id, @tokenHash, @rememberMe,
        DATEADD(day, @days, SYSDATETIMEOFFSET())
      FROM assetone.app_user WITH (UPDLOCK, HOLDLOCK)
      WHERE user_id = @userId AND status = 'active' AND password_hash = @passwordHash;
    `);
    return result.recordset[0];
  },

  async rotate(oldHash, tokenHash) {
    const result = await (await getPool()).request()
      .input('oldHash', sql.NVarChar(255), oldHash)
      .input('tokenHash', sql.NVarChar(255), tokenHash)
      .query(`
        UPDATE s SET refresh_token_hash = @tokenHash, last_seen_at = SYSDATETIMEOFFSET()
        OUTPUT INSERTED.session_id AS sessionId, INSERTED.expires_at AS expiresAt,
          u.user_id AS userId, u.email, u.full_name AS fullName, u.status,
          u.password_hash AS passwordHash
        FROM assetone.login_session s
        JOIN assetone.app_user u ON u.user_id = s.user_id
        WHERE s.refresh_token_hash = @oldHash AND s.revoked_at IS NULL
          AND s.expires_at > SYSDATETIMEOFFSET() AND u.status = 'active';
      `);
    return result.recordset[0];
  },

  async findActive(userId, sessionId) {
    const result = await (await getPool()).request()
      .input('userId', sql.UniqueIdentifier, userId)
      .input('sessionId', sql.UniqueIdentifier, sessionId)
      .query(`
        SELECT u.password_hash AS passwordHash
        FROM assetone.login_session s
        JOIN assetone.app_user u ON u.user_id = s.user_id
        WHERE s.session_id = @sessionId AND s.user_id = @userId AND u.status = 'active'
          AND s.expires_at > SYSDATETIMEOFFSET() AND s.revoked_at IS NULL;
      `);
    return result.recordset[0];
  },

  async revoke(tokenHash) {
    await (await getPool()).request()
      .input('tokenHash', sql.NVarChar(255), tokenHash)
      .query(`
        UPDATE assetone.login_session SET revoked_at = SYSDATETIMEOFFSET()
        WHERE refresh_token_hash = @tokenHash AND revoked_at IS NULL;
      `);
  },
};

export function createSessionService(repo = sessions) {
  function tokens(user, sessionId, expiresAt, refreshToken) {
    const { userId, email, fullName, status, passwordHash } = user;
    const accessToken = jwt.sign(
      { sub: userId, sid: sessionId, email, credential: digest('session', passwordHash) },
      process.env.JWT_SECRET,
      { ...jwtOptions, algorithm: 'HS256', expiresIn: '15m' },
    );
    return { user: { userId, email, fullName, status }, accessToken, refreshToken,
      refreshExpiresAt: expiresAt };
  }

  return {
    async issue(user, rememberMe) {
      const sessionId = randomUUID();
      const token = newToken();
      const saved = await repo.create(user, rememberMe, sessionId, refreshHash(token));
      return saved && tokens(user, sessionId, saved.expiresAt, token);
    },
    async refresh(token) {
      const next = newToken();
      const saved = await repo.rotate(refreshHash(token), refreshHash(next));
      return saved && tokens(saved, saved.sessionId, saved.expiresAt, next);
    },
    async revoke(token) {
      await repo.revoke(refreshHash(token));
    },
  };
}
