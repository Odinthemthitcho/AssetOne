const statisticsUrl = 'https://cbonds.hnx.vn/thong-ke-thi-truong';
const dayMs = 86_400_000;
const vietnamOffsetMs = 7 * 3_600_000;
const quoteDays = 7;
const maxCacheAgeMs = 5 * 60_000;
const cache = new Map();
const pending = new Map();

export const hnxBondSource = 'HNX · Giá giao dịch cuối ngày (TPDN riêng lẻ)';
export const hnxBondHistoryDays = 15;

export class BondQuoteNotFound extends Error {
  constructor() {
    super('HNX chưa công bố giao dịch cho mã này trong 7 ngày gần nhất.');
    this.status = 404;
    this.code = 'bond_quote_no_trades';
  }
}

function vietnamDate(at) {
  return new Date(at + vietnamOffsetMs).toISOString().slice(0, 10);
}

function formDate(isoDate) {
  return isoDate.split('-').reverse().join('/');
}

function tradeDay(value) {
  if (!/^\d{2}\/\d{2}\/\d{4}$/.test(value)) return null;
  const day = value.split('/').reverse().join('-');
  const at = Date.parse(day + 'T00:00:00+07:00');
  return Number.isFinite(at) && vietnamDate(at) === day ? day : null;
}

function positiveInteger(value) {
  if (!/^(?:\d+|\d{1,3}(?:,\d{3})+)$/.test(value)) return null;
  const number = Number(value.replaceAll(',', ''));
  return Number.isSafeInteger(number) && number > 0 ? number : null;
}

function parseTrades(html, symbol, from, to) {
  const table = /<table\b[^>]*\bid="tbOrgDepositBond"[^>]*>([\s\S]*?)<\/table>/i.exec(html)?.[1];
  const body = table && /<tbody\b[^>]*>([\s\S]*?)<\/tbody>/i.exec(table)?.[1];
  if (body == null || !/data-sort="MATCH_PRICE"/i.test(table)) {
    throw new Error('HNX returned an unexpected trading table.');
  }

  const byDay = new Map();
  const conflicts = new Set();
  for (const [, row] of body.matchAll(/<tr\b[^>]*>([\s\S]*?)<\/tr>/gi)) {
    const cells = [...row.matchAll(/<td\b[^>]*>([\s\S]*?)<\/td>/gi)]
      .map(([, content]) => content.trim());
    if (cells.length !== 6 || cells[2] !== symbol) continue;
    const day = tradeDay(cells[1]);
    const quantity = positiveInteger(cells[3]);
    const unitPrice = positiveInteger(cells[5]);
    if (!day || day < from || day > to || quantity == null || unitPrice == null) continue;

    if (byDay.has(day) && byDay.get(day) !== unitPrice) conflicts.add(day);
    byDay.set(day, unitPrice);
  }

  return [...byDay]
    .filter(([day]) => !conflicts.has(day))
    .sort(([left], [right]) => left.localeCompare(right))
    .map(([day, unitPrice]) => ({ observedAt: day + 'T00:00:00+07:00', unitPrice }));
}

async function readHtml(response) {
  if (!response.ok || !/^text\/html\b/i.test(response.headers.get('content-type'))) {
    throw new Error('HNX did not return a public HTML response.');
  }
  const html = await response.text();
  if (html.length > 500_000) throw new Error('HNX trading page is too large.');
  return html;
}

function searchForm(symbol, from, to) {
  const lastDay = formDate(to);
  const body = new URLSearchParams({
    keySearch: [
      lastDay, lastDay, symbol, '', '', '',
      lastDay, lastDay, formDate(from), lastDay,
    ].join('|'),
  });
  for (const size of ['10', '10', '100']) {
    body.append('arrCurrentPage[]', '1');
    body.append('arrNumberRecord[]', size);
  }
  return body;
}

/** Read the anonymous, date-filtered statistics form used by the HNX portal. */
export async function readHnxBondTrades(symbol, { request = fetch, now = Date.now() } = {}) {
  if (!/^[A-Z0-9][A-Z0-9-]{1,29}$/.test(symbol)) {
    throw Object.assign(new Error('Mã trái phiếu không hợp lệ.'), { status: 400 });
  }
  const from = vietnamDate(now - (hnxBondHistoryDays - 1) * dayMs);
  const to = vietnamDate(now);
  const options = { redirect: 'error', signal: AbortSignal.timeout(12_000) };
  try {
    const page = await request(statisticsUrl, options);
    const html = await readHtml(page);
    const token = /<meta\s+name="__RequestVerificationToken"\s+content="([A-Za-z0-9_-]+)"/i.exec(html)?.[1];
    const cookie = page.headers.getSetCookie().find(value => value.startsWith('CP-TOKEN-COOKIE='))?.split(';', 1)[0];
    if (!token || !cookie) throw new Error('HNX statistics form is unavailable.');

    const response = await request(statisticsUrl + '/danh-sach', {
      ...options,
      method: 'POST',
      headers: {
        'CP-TOKEN': token,
        Cookie: cookie,
        Origin: 'https://cbonds.hnx.vn',
        Referer: statisticsUrl,
        'X-Requested-With': 'XMLHttpRequest',
      },
      body: searchForm(symbol, from, to),
    });
    return parseTrades(await readHtml(response), symbol, from, to);
  } catch (cause) {
    throw Object.assign(new Error('Chưa đọc được dữ liệu giao dịch trái phiếu HNX.', { cause }), { status: 502 });
  }
}

/** Share one public lookup between the latest quote and history panels. */
export function cachedHnxBondTrades(symbol) {
  const now = Date.now();
  const hit = cache.get(symbol);
  if (hit && now - hit.at < maxCacheAgeMs && vietnamDate(now) === vietnamDate(hit.at)) {
    return Promise.resolve(hit.trades);
  }
  if (pending.has(symbol)) return pending.get(symbol);
  if (pending.size >= 6) {
    return Promise.reject(Object.assign(new Error('Nguồn HNX đang bận. Hãy thử lại.'), { status: 503 }));
  }

  const task = readHnxBondTrades(symbol, { now }).then(trades => {
    if (cache.size >= 256) cache.delete(cache.keys().next().value);
    cache.set(symbol, { at: now, trades });
    return trades;
  }).finally(() => pending.delete(symbol));
  pending.set(symbol, task);
  return task;
}

/** Return the most recent daily trade from the last seven Vietnamese calendar days. */
export async function hnxBondQuote(symbol, { trades = cachedHnxBondTrades, now = Date.now() } = {}) {
  const from = vietnamDate(now - (quoteDays - 1) * dayMs);
  const latest = (await trades(symbol)).at(-1);
  if (!latest || latest.observedAt.slice(0, 10) < from) throw new BondQuoteNotFound();
  return { ...latest, value: latest.unitPrice, currency: 'VND', source: hnxBondSource };
}
