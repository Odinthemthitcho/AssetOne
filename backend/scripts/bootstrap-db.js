import 'dotenv/config';
import { readFile } from 'node:fs/promises';
import sql from 'mssql';

const host = process.env.DB_HOST || 'sqlserver';
const port = Number(process.env.DB_PORT || 1433);
const user = process.env.DB_USER || 'sa';
const password = process.env.DB_PASSWORD;
const dbName = process.env.DB_NAME || 'AssetOne';

function makeConfig(database) {
  return {
    server: host,
    port,
    user,
    password,
    database,
    options: {
      encrypt: process.env.DB_ENCRYPT !== 'false',
      trustServerCertificate: process.env.DB_TRUST_SERVER_CERTIFICATE === 'true',
    },
    connectionTimeout: 15000,
    requestTimeout: 60000,
  };
}

async function ensureDatabaseExists(attempts = 45) {
  if (!/^[A-Za-z0-9_]+$/.test(dbName)) {
    throw new Error('DB_NAME must contain only alphanumeric characters and underscores.');
  }
  for (let i = 1; i <= attempts; i += 1) {
    // 1. Try connecting directly to target database if it already exists
    try {
      const directPool = new sql.ConnectionPool(makeConfig(dbName));
      await directPool.connect();
      return directPool;
    } catch {
      // Target DB may not exist yet or SQL Server is still starting up
    }

    // 2. Connect to master and create target database if missing
    let masterPool;
    try {
      masterPool = new sql.ConnectionPool(makeConfig('master'));
      await masterPool.connect();
      await masterPool.request().query(`
        IF DB_ID(N'${dbName}') IS NULL
          CREATE DATABASE [${dbName}];
      `);
      await masterPool.close();
      masterPool = null;

      const appPool = new sql.ConnectionPool(makeConfig(dbName));
      await appPool.connect();
      return appPool;
    } catch (error) {
      await masterPool?.close();
      if (i === attempts) throw error;
      console.log(`Waiting for SQL Server (${i}/${attempts})...`);
      await new Promise((resolve) => setTimeout(resolve, 2000));
    }
  }
  throw new Error('Could not connect to SQL Server.');
}

function splitSqlBatches(content) {
  return content
    .replace(/^\uFEFF/, '')
    .split(/^\s*GO\s*$/gim)
    .map((batch) => batch.trim())
    .filter(Boolean);
}

let appPool;
try {
  appPool = await ensureDatabaseExists();
  const schemaText = await readFile(
    new URL('../schema/assetone_sqlserver_fixed.sql', import.meta.url),
    'utf8',
  );
  for (const batch of splitSqlBatches(schemaText)) {
    const stripped = batch
      .replace(/\/\*[\s\S]*?\*\//g, '')
      .replace(/--.*$/gm, '')
      .trim();
    if (!stripped || /^(IF\s+DB_ID|USE\s+\[)/i.test(stripped)) continue;
    await appPool.request().batch(batch);
  }
  console.log('Base schema ready: assetone_sqlserver_fixed.sql');

  for (const file of [
    '001_integrations.sql',
    '002_portfolio.sql',
    '003_account_deletion.sql',
  ]) {
    const body = await readFile(
      new URL(`../migrations/${file}`, import.meta.url),
      'utf8',
    );
    for (const batch of splitSqlBatches(body)) {
      await appPool.request().batch(batch);
    }
    console.log('Migration ready:', file);
  }
  console.log(`Database [${dbName}] initialized successfully.`);
} catch (error) {
  console.error('Database bootstrap failed:', error.message);
  process.exitCode = 1;
} finally {
  await appPool?.close();
}
