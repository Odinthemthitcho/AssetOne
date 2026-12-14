import { spawn } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';

const scriptDir = dirname(fileURLToPath(import.meta.url));
const backendDir = resolve(scriptDir, '../../../backend');

const child = spawn(process.execPath, ['src/server.js'], {
  cwd: backendDir,
  env: {
    ...process.env,
    PORT: '0',
    HOST: '127.0.0.1',
    DOTENV_CONFIG_PATH: 'probe-env',
    JWT_SECRET: randomBytes(32).toString('hex'),
    PORTFOLIO_KEY: randomBytes(32).toString('hex'),
  },
  stdio: ['ignore', 'pipe', 'pipe'],
});

let out = '';
let port = null;
for await (const chunk of child.stdout) {
  out += chunk;
  port = out.match(/port (\d+)/)?.[1];
  if (port) break;
}

const base = `http://127.0.0.1:${port}`;
console.log('=== AssetOne Pro Live HTTP API Probe ===');
console.log(`Server: ${base} | Timestamp: ${new Date().toISOString()}`);
console.log('');

const checks = [
  ['GET', '/api/health', null, 200],
  ['GET', '/api/assets', null, 401],
  ['GET', '/api/portfolio', null, 401],
  ['GET', '/api/banking/accounts', null, 401],
  ['GET', '/api/market/stocks', null, 401],
  ['POST', '/api/auth/login', { email: 'invalid-email', password: '123' }, 400],
  ['POST', '/api/valuation/vehicle', { brand: 'Toyota' }, 401],
  ['GET', '/api/does-not-exist', null, 404],
];

let passed = 0;
for (const [method, path, body, expected] of checks) {
  const res = await fetch(base + path, {
    method,
    headers: body ? { 'content-type': 'application/json' } : {},
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  const ok = res.status === expected ? 'PASS' : 'FAIL';
  if (ok === 'PASS') passed++;
  console.log(`[${ok}] [HTTP ${res.status} / exp ${expected}] ${method} ${path}`);
  console.log(`       Body: ${text}`);
  if (path === '/api/health') {
    console.log(
      `       Headers: Cache-Control=${res.headers.get('cache-control')}, ` +
      `X-Content-Type-Options=${res.headers.get('x-content-type-options')}, ` +
      `X-Request-Id=${res.headers.get('x-request-id')}`,
    );
  }
}

console.log('');
console.log(`Summary: ${passed}/${checks.length} live HTTP API checks PASSED.`);
child.kill();
process.exit(passed === checks.length ? 0 : 1);
