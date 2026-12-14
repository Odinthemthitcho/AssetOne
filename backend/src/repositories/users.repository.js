import { getPool, sql } from '../config/database.js';

const userColumns = `
  user_id AS userId, email, full_name AS fullName, password_hash AS passwordHash, status
`;

export const users = {
  async create({ fullName, email, passwordHash }) {
    const result = await (await getPool()).request()
      .input('email', sql.VarChar(320), email)
      .input('fullName', sql.NVarChar(200), fullName)
      .input('passwordHash', sql.NVarChar(sql.MAX), passwordHash)
      .query(`
        INSERT INTO assetone.app_user (email, full_name, password_hash)
        OUTPUT INSERTED.user_id AS userId, INSERTED.email,
          INSERTED.full_name AS fullName, INSERTED.password_hash AS passwordHash, INSERTED.status
        VALUES (@email, @fullName, @passwordHash);
      `);
    return result.recordset[0];
  },

  async byEmail(email) {
    const result = await (await getPool()).request().input('email', sql.VarChar(320), email)
      .query(`SELECT ${userColumns} FROM assetone.app_user WHERE email = @email;`);
    return result.recordset[0];
  },

  async byId(id) {
    const result = await (await getPool()).request().input('id', sql.UniqueIdentifier, id)
      .query(`SELECT ${userColumns} FROM assetone.app_user WHERE user_id = @id;`);
    return result.recordset[0];
  },

  async deleteAccount(user) {
    const result = await (await getPool()).request()
      .input('userId', sql.UniqueIdentifier, user.userId)
      .input('passwordHash', sql.NVarChar(sql.MAX), user.passwordHash)
      .execute('assetone.delete_account');
    return result.recordset[0]?.deleted === true;
  },
};
