import { supportsVcbfNav, vcbfNavQuote, vcbfNavHistory } from './vcbf-fund-nav.js';

export const dragonNavUrl = 'https://dautu.dragoncapital.com.vn/bang-gia-chung-chi-quy';
const dragonSource = 'Dragon Capital · NAV/CCQ công bố';
const dragonFunds = new Set(['DCDS', 'DCDE', 'DCBA', 'DCBF', 'DCIP']);
const dayMs = 86_400_000;
const maxHtmlSize = 5_000_000;
let dragonCache;
let dragonRequest;

export const supportsDragonNav = symbol => dragonFunds.has(symbol);

export function usePublicFundNav(symbol, env = process.env) {
  return (supportsDragonNav(symbol) || supportsVcbfNav(symbol)) &&
    (env.PUBLIC_FUND_NAV === 'true' ||
      (env.PUBLIC_FUND_NAV !== 'false' && !env.WIFEED_API_KEY?.trim()));
}

function unavailable(cause) {
  return Object.assign(new Error('Không đọc được NAV/CCQ công bố của Dragon Capital.', { cause }), { status: 502 });
}

function clean(html) {
  return html.replace(/<[^>]*>/g, ' ')
    .replace(/&nbsp;|&#160;|&#xA0;/gi, ' ')
    .replace(/&#8363;|&#x20ab;|&dong;/gi, '₫')
    .replace(/\s+/g, ' ')
    .trim();
}

function tables(html) {
  return [...html.matchAll(/<table\b[^>]*>([\s\S]*?)<\/table>/gi)]
    .map(([, table]) => [...table.matchAll(/<tr\b[^>]*>([\s\S]*?)<\/tr>/gi)]
      .map(([, row]) => [...row.matchAll(/<t[dh]\b[^>]*>([\s\S]*?)<\/t[dh]>/gi)]
        .map(([, cell]) => clean(cell))));
}

function readNav(dateText, priceText) {
  if (!/^\d{2}\/\d{2}\/\d{4}$/.test(dateText) ||
      !/^\d{1,3}(?:\.\d{3})*,\d{2}\s*₫$/.test(priceText)) {
    throw unavailable();
  }
  const observedAt = dateText.split('/').reverse().join('-');
  const at = Date.parse(observedAt + 'T00:00:00Z');
  const unitPrice = Number(priceText.replace(/\./g, '').replace(',', '.').replace(/\s*₫$/, ''));
  if (!Number.isFinite(at) || isoDate(at) !== observedAt || !Number.isFinite(unitPrice) ||
      unitPrice <= 0 || unitPrice > 1e9) throw unavailable();
  return { observedAt, unitPrice };
}

const isoDate = at => new Date(at).toISOString().slice(0, 10);
const vietnamDay = at => isoDate(at + 7 * 3_600_000);

function checkPage(html, symbol) {
  if (!supportsDragonNav(symbol) || typeof html !== 'string' || html.length > maxHtmlSize) {
    throw unavailable();
  }
}

/** Read the exact fund from the issuer's latest published NAV/CCQ table. */
export function parseDragonNav(html, symbol, now = Date.now()) {
  checkPage(html, symbol);
  const from = vietnamDay(now - 6 * dayMs);
  const to = vietnamDay(now);
  const matches = [];
  for (const rows of tables(html)) {
    const header = rows.findIndex(row => row.length === 5 &&
      row[0] === 'Quỹ' && row[1] === 'Loại quỹ' &&
      row[2] === 'NAV/CCQ mới nhất' && row[4] === 'Ngày định giá');
    if (header < 0) continue;
    for (const row of rows.slice(header + 1)) {
      if (row.length !== 5 || row[0].split(' ', 1)[0] !== symbol ||
          !/^Quỹ (cổ phiếu|cân bằng|trái phiếu)$/.test(row[1])) continue;
      const point = readNav(row[4], row[2]);
      if (point.observedAt < from || point.observedAt > to) throw unavailable();
      matches.push(point);
    }
  }
  if (matches.length !== 1) throw unavailable();
  const point = matches[0];
  return {
    ...point,
    value: point.unitPrice,
    currency: 'VND',
    source: dragonSource,
    sourceUrl: dragonNavUrl,
  };
}

/** Read the NAV history table belonging to the exact fund panel. */
export function parseDragonNavHistory(html, symbol, days, now = Date.now()) {
  checkPage(html, symbol);
  const headings = [...html.matchAll(/<p\b[^>]*class="dcNavB-pTitle"[^>]*>\s*<b>([A-Z0-9]+)<\/b>[^]*?<\/p>/g)];
  const indices = headings.map((heading, index) => heading[1] === symbol ? index : -1)
    .filter(index => index !== -1);
  if (indices.length !== 1) throw unavailable();
  const index = indices[0];
  const panel = html.slice(headings[index].index, headings[index + 1]?.index);
  const series = tables(panel).filter(rows =>
    rows[0]?.join('|') === 'Ngày|Giá NAV|Thay đổi');
  if (series.length !== 1 || series[0].length < 2) throw unavailable();

  const to = vietnamDay(now);
  const from = vietnamDay(now - (days - 1) * dayMs);
  const byDay = new Map();
  for (const row of series[0].slice(1)) {
    if (row.length !== 3) throw unavailable();
    const { observedAt, unitPrice } = readNav(row[0], row[1]);
    if (observedAt > to ||
        (byDay.has(observedAt) && byDay.get(observedAt) !== unitPrice)) throw unavailable();
    byDay.set(observedAt, unitPrice);
  }
  const sorted = [...byDay].sort(([left], [right]) => left.localeCompare(right));
  const points = sorted.filter(([date]) => date >= from).map(([observedAt, unitPrice]) => ({
    observedAt, unitPrice,
  }));
  const availableDays = 1 + (Date.parse(to) - Date.parse(sorted[0][0])) / dayMs;
  return { source: dragonSource, points, coveredDays: Math.min(days, availableDays) };
}

async function getHtml() {
  const response = await fetch(dragonNavUrl, {
    signal: AbortSignal.timeout(8000),
    redirect: 'error',
    headers: { Accept: 'text/html' },
  });
  if (!response.ok || !response.headers.get('content-type')?.includes('text/html')) throw unavailable();
  const html = await response.text();
  if (html.length > maxHtmlSize) throw unavailable();
  return html;
}

function cachedDragonPage() {
  if (dragonCache && Date.now() - dragonCache.at < 5 * 60_000) {
    return Promise.resolve(dragonCache.html);
  }
  if (!dragonRequest) {
    dragonRequest = getHtml().then(html => {
      dragonCache = { html, at: Date.now() };
      return html;
    }).finally(() => { dragonRequest = undefined; });
  }
  return dragonRequest;
}

export async function dragonNavQuote(symbol, { get = cachedDragonPage, now = Date.now() } = {}) {
  checkPage('', symbol);
  try {
    return parseDragonNav(await get(), symbol, now);
  } catch (cause) {
    throw unavailable(cause);
  }
}

export async function dragonNavHistory(symbol, days, { get = cachedDragonPage, now = Date.now() } = {}) {
  checkPage('', symbol);
  try {
    return parseDragonNavHistory(await get(), symbol, days, now);
  } catch (cause) {
    throw unavailable(cause);
  }
}
export function publishedFundNavQuote(symbol) {
  return supportsVcbfNav(symbol) ? vcbfNavQuote(symbol) : dragonNavQuote(symbol);
}

export function publishedFundNavHistory(symbol, days, options) {
  return supportsVcbfNav(symbol)
    ? vcbfNavHistory(symbol, days, options)
    : dragonNavHistory(symbol, days, options);
}
