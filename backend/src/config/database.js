import { readFileSync } from 'node:fs';

import sql from 'mssql';

const caFile = process.env.DB_TLS_CA_FILE?.trim();
const serverName = process.env.DB_TLS_SERVER_NAME?.trim();

const dbConfig = {
  server: process.env.DB_HOST,
  port: Number(process.env.DB_PORT || 1433),
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  database: process.env.DB_NAME,

  options: {
    encrypt: process.env.DB_ENCRYPT !== 'false',
    trustServerCertificate:
      process.env.DB_TRUST_SERVER_CERTIFICATE === 'true',
    ...(caFile && {
      cryptoCredentialsDetails: { ca: readFileSync(caFile) },
    }),
    ...(serverName && { serverName }),
  },

  pool: {
    max: 10,
    min: 0,
    idleTimeoutMillis: 30000,
  },

  connectionTimeout: 15000,
  requestTimeout: 15000,
};

let poolPromise;

export async function getPool() {
  if (!poolPromise) {
    const pool = new sql.ConnectionPool(dbConfig);
    pool.on('error', () => console.error('SQL Server pool error'));
    poolPromise = pool.connect()
      .catch((error) => {
        poolPromise = null;
        throw error;
      });
  }

  return poolPromise;
}

export { sql };
