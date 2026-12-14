const endpoint = 'https://cafef.vn/du-lieu/ajax/pagenew/datahistory/pricehistory.ashx';
const dayMs = 86_400_000;
const vietnamOffsetMs = 7 * 3_600_000;
const historyDays = 90;
const cache = new Map();

export const cafeFSecuritiesSource = 'CafeF · Giá đóng cửa chưa điều chỉnh';

function unavailable(cause) {
  return Object.assign(new Error('Chưa tải được lịch sử giá đóng cửa từ CafeF.', { cause }), {
    status: 502,
  });
}

function requireSymbol(symbol) {
  if (typeof symbol !== 'string' || !/^[A-Z0-9]{3,12}$/.test(symbol)) {
    throw Object.assign(new Error('Mã chứng khoán không hợp lệ.'), { status: 400 });
  }
}

const isoDay = milliseconds => new Date(milliseconds).toISOString().slice(0, 10);

function lastPublishableDay(now) {
  const vietnamClock = new Date(now + vietnamOffsetMs);
  // Leave the current session out of the daily series until after trading hours.
  return isoDay(vietnamClock.getTime() - (vietnamClock.getUTCHours() < 16 ? dayMs : 0));
}

function cafeFDate(iso) {
  const [year, month, day] = iso.split('-');
  return [month, day, year].join('/');
}

function normalizeTrade(row, symbol, from, through) {
  if (row?.Symbol !== symbol || typeof row.Ngay !== 'string' ||
      !/^\d{2}\/\d{2}\/\d{4}$/.test(row.Ngay) ||
      !Number.isSafeInteger(row.KhoiLuongKhopLenh) ||
      row.KhoiLuongKhopLenh <= 0 || typeof row.GiaDongCua !== 'number') return null;
  const observedAt = row.Ngay.split('/').reverse().join('-');
  const parsed = Date.parse(observedAt);
  if (!Number.isFinite(parsed) || isoDay(parsed) !== observedAt ||
      observedAt < from || observedAt > through) return null;

  // CafeF publishes the unadjusted close in thousands of Vietnamese đồng.
  const priceVnd = row.GiaDongCua * 1000;
  const unitPrice = Math.round(priceVnd);
  if (!Number.isSafeInteger(unitPrice) || unitPrice <= 0 ||
      Math.abs(unitPrice - priceVnd) > 0.000001) return null;
  return { observedAt, unitPrice };
}

async function readPage(symbol, from, through, page, request, signal) {
  const url = new URL(endpoint);
  url.search = new URLSearchParams({
    Symbol: symbol,
    StartDate: cafeFDate(from),
    EndDate: cafeFDate(through),
    PageIndex: String(page),
    PageSize: '100',
  });
  const response = await request(url, {
    redirect: 'error',
    signal,
    headers: { Accept: 'application/json' },
  });
  if (!response.ok) throw unavailable();
  // The public endpoint currently serves JSON under a text/plain media type.
  const result = await response.json();
  const total = result?.Data?.TotalCount;
  const rows = result?.Data?.Data;
  if (result?.Success !== true || !Array.isArray(rows) ||
      !Number.isSafeInteger(total) || total < rows.length || total > historyDays) throw unavailable();
  return { total, rows };
}

/** Read daily closing trades for the preceding ninety calendar days. */
export async function readCafeFSecuritiesHistory(symbol, { request = fetch, now = Date.now() } = {}) {
  requireSymbol(symbol);
  const through = lastPublishableDay(now);
  const from = isoDay(Date.parse(through) - (historyDays - 1) * dayMs);
  const signal = AbortSignal.timeout(11_000);
  try {
    const first = await readPage(symbol, from, through, 1, request, signal);
    if (first.total === 0) return [];
    const pageSize = first.rows.length;
    if (pageSize === 0) throw unavailable();
    const pageCount = Math.ceil(first.total / pageSize);
    if (pageCount > 5) throw unavailable();
    const rest = await Promise.all(Array.from({ length: pageCount - 1 }, (_, index) =>
      readPage(symbol, from, through, index + 2, request, signal)));
    const byDate = new Map();
    for (const [index, page] of [first, ...rest].entries()) {
      const expected = Math.min(pageSize, first.total - index * pageSize);
      if (page.total !== first.total || page.rows.length !== expected) throw unavailable();
      for (const row of page.rows) {
        const trade = normalizeTrade(row, symbol, from, through);
        if (!trade) continue;
        if (byDate.has(trade.observedAt)) throw unavailable();
        byDate.set(trade.observedAt, trade);
      }
    }
    return [...byDate.values()].sort((left, right) => left.observedAt.localeCompare(right.observedAt));
  } catch (cause) {
    throw unavailable(cause);
  }
}

/** Share the same dated history between the chart's range selections. */
export function cachedCafeFSecuritiesHistory(symbol) {
  requireSymbol(symbol);
  const now = Date.now();
  const through = lastPublishableDay(now);
  const hit = cache.get(symbol);
  if (hit && hit.through === through && now - hit.at < 5 * 60_000) return hit.task;
  const entry = { at: now, through, task: readCafeFSecuritiesHistory(symbol, { now }).catch(error => {
    if (cache.get(symbol) === entry) cache.delete(symbol);
    throw error;
  }) };
  if (cache.size >= 256) cache.delete(cache.keys().next().value);
  cache.set(symbol, entry);
  return entry.task;
}

/** Use the latest published close as a VND valuation for one listed unit. */
export async function cafeFSecuritiesQuote(
  symbol,
  { history = cachedCafeFSecuritiesHistory, now = Date.now() } = {},
) {
  requireSymbol(symbol);
  const latest = (await history(symbol)).at(-1);
  const oldest = isoDay(now + vietnamOffsetMs - 6 * dayMs);
  if (!latest || latest.observedAt < oldest || latest.observedAt > lastPublishableDay(now)) {
    throw unavailable();
  }
  return {
    ...latest,
    currency: 'VND',
    source: cafeFSecuritiesSource,
  };
}
