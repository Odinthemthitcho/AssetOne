const funds = Object.freeze({
  'VCBF-BCF': 'quy-dau-tu-co-phieu-hang-dau-vcbf',
  'VCBF-TBF': 'quy-dau-tu-can-bang-chien-luoc-vcbf',
  'VCBF-FIF': 'quy-dau-tu-trai-phieu-vcbf',
});
const seriesCache = new Map();
const dayMs = 86_400_000;
const source = 'VCBF · NAV/CCQ công bố';

export const supportsVcbfNav = symbol => Object.hasOwn(funds, symbol);

function fundPage(symbol) {
  if (!supportsVcbfNav(symbol)) throw unavailable();
  return 'https://www.vcbf.com/quy-mo/cac-quy-mo/' + funds[symbol] + '/';
}

function unavailable(cause) {
  return Object.assign(new Error('Không đọc được NAV/CCQ công bố của VCBF.', { cause }), { status: 502 });
}

const isoDate = at => new Date(at).toISOString().slice(0, 10);
const vietnamDay = at => isoDate(at + 7 * 3_600_000);

/** Read the numeric NAV series used by VCBF's public NAV-per-unit graph. */
export function parseVcbfNavSeries(html) {
  if (typeof html !== 'string' || html.length > 1_000_000 ||
      !html.includes('NAV/ 1CCQ (NAV per Unit)')) throw unavailable();
  const series = [...html.matchAll(/\bvar\s+json_parse\s*=\s*JSON\.parse\('(\[[^']+\])'\)/g)];
  if (series.length !== 1) throw unavailable();

  const byDate = new Map();
  let rows;
  try {
    rows = JSON.parse(series[0][1]);
  } catch (cause) {
    throw unavailable(cause);
  }
  if (!Array.isArray(rows)) throw unavailable();
  for (const row of rows) {
    if (!row || !/^\d{4}$/.test(row.Y) || !/^\d{2}$/.test(row.m) ||
        !/^\d{2}$/.test(row.d) || typeof row.price !== 'number' ||
        !Number.isFinite(row.price) || row.price <= 0 || row.price > 1e9) continue;
    const observedAt = [row.Y, row.m, row.d].join('-');
    const at = Date.parse(observedAt);
    if (!Number.isFinite(at) || isoDate(at) !== observedAt) continue;
    if (byDate.has(observedAt) && byDate.get(observedAt) !== row.price) {
      byDate.set(observedAt, null);
    } else {
      byDate.set(observedAt, row.price);
    }
  }
  const valid = [...byDate].filter(([, price]) => price !== null);
  if (valid.length === 0) throw unavailable();
  return valid.sort(([left], [right]) => left.localeCompare(right))
    .map(([observedAt, unitPrice]) => ({ observedAt, unitPrice }));
}

async function fetchSeries(url) {
  try {
    const reply = await fetch(url, {
      signal: AbortSignal.timeout(8000),
      redirect: 'error',
      headers: { Accept: 'text/html' },
    });
    if (!reply.ok || !reply.headers.get('content-type')?.includes('text/html')) throw unavailable();
    return parseVcbfNavSeries(await reply.text());
  } catch (cause) {
    throw unavailable(cause);
  }
}

function cachedSeries(symbol) {
  const url = fundPage(symbol);
  const hit = seriesCache.get(symbol);
  if (hit && Date.now() - hit.at < 5 * 60_000) return hit.task;

  const entry = { at: Date.now(), task: fetchSeries(url).catch(error => {
    if (seriesCache.get(symbol) === entry) seriesCache.delete(symbol);
    throw error;
  }) };
  seriesCache.set(symbol, entry);
  return entry.task;
}

export async function vcbfNavQuote(symbol, { series = cachedSeries, now = Date.now() } = {}) {
  const sourceUrl = fundPage(symbol);
  const through = vietnamDay(now);
  const from = vietnamDay(now - 6 * dayMs);
  const latest = (await series(symbol)).findLast(point => point.observedAt <= through);
  if (!latest || latest.observedAt < from) throw unavailable();
  return { ...latest, value: latest.unitPrice, currency: 'VND', source, sourceUrl };
}

export async function vcbfNavHistory(symbol, days, { series = cachedSeries, now = Date.now() } = {}) {
  const from = vietnamDay(now - (days - 1) * dayMs);
  const through = vietnamDay(now);
  const points = (await series(symbol))
    .filter(point => point.observedAt >= from && point.observedAt <= through);
  return { source, coveredDays: days, points };
}
