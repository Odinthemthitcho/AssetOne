
import { MarketSourceNotConfigured } from './market-source-error.js';
import { supportedQuote } from './reference-quote.js';
import { cachedHnxBondTrades, hnxBondHistoryDays, hnxBondSource } from './hnx-bond-trades.js';
import { publishedFundNavHistory, usePublicFundNav } from './public-fund-nav.js';
import { cachedCafeFSecuritiesHistory, cafeFSecuritiesSource } from './cafef-securities-history.js';

const day = 86400000;

const coins = {
  BTC: 'bitcoin',
  ETH: 'ethereum',
  SOL: 'solana',
  BNB: 'binancecoin',
  XRP: 'ripple',
  USDT: 'tether',
  USDC: 'usd-coin',
  ADA: 'cardano',
  DOGE: 'dogecoin'
};

const fail = (message, status = 502) =>
  Object.assign(new Error(message), { status });

const date = t =>
  new Date(t).toISOString().slice(0, 10);

const vnDate = t =>
  date(t + 7 * 3600000);

// ==================================================
// HTTP CLIENT
// ==================================================

async function get(url, options = {}) {
  const r = await fetch(url, {
    ...options,
    signal: AbortSignal.timeout(10000),
    redirect: 'error'
  });

  if (!r.ok) {
    throw fail('Nguồn lịch sử giá chưa khả dụng.');
  }

  return r.json();
}

// ==================================================
// DATA VALIDATION
// ==================================================

function validPrice(v) {
  return (
    typeof v === 'number' &&
    Number.isFinite(v) &&
    v > 0 &&
    v <= Number.MAX_SAFE_INTEGER
  );
}

function parsePrice(v) {
  return typeof v === 'string' &&
    /^\d+(?:\.\d+)?$/.test(v)
    ? Number(v)
    : v;
}

function time(v) {
  if (typeof v !== 'string') {
    return NaN;
  }

  const t = Date.parse(v);

  if (!Number.isFinite(t)) {
    return NaN;
  }

  if (
    /^\d{4}-\d{2}-\d{2}$/.test(v) &&
    date(t) !== v
  ) {
    return NaN;
  }

  return t;
}

// ==================================================
// NORMALIZE MARKET HISTORY
// ==================================================

function normalize(rows, now, days) {
  const byTime = new Map();
  const conflict = new Set();

  for (const [at, price] of rows) {
    if (
      !Number.isFinite(at) ||
      at < now - days * day - day ||
      at > now + 300000 ||
      !validPrice(price)
    ) {
      continue;
    }

    if (
      byTime.has(at) &&
      byTime.get(at) !== price
    ) {
      conflict.add(at);
    } else {
      byTime.set(at, price);
    }
  }

  const sorted = [...byTime]
    .filter(([at]) => !conflict.has(at))
    .sort((a, b) => a[0] - b[0]);

  const daily = new Map();

  for (const point of sorted) {
    daily.set(date(point[0]), point);
  }

  return [...daily.values()].map(
    ([at, unitPrice]) => ({
      observedAt: new Date(at).toISOString(),
      unitPrice
    })
  );
}

// ==================================================
// MARKET HISTORY SERVICE
// ==================================================

export async function marketHistory(
  kind,
  symbol,
  days,
  {
    request = get,
    now = Date.now(),
    env = process.env,
    bondTrades = cachedHnxBondTrades,
    fundHistory = publishedFundNavHistory,
    securitiesHistory = cachedCafeFSecuritiesHistory
  } = {}
) {
  if (
    !supportedQuote(kind, symbol) ||
    ![7, 30, 90].includes(days)
  ) {
    throw fail(
      'Mã hoặc khoảng thời gian không hợp lệ.',
      400
    );
  }

  let rows = [];
  let source = '';
  let actualDays = days;
  const useHnxBonds = kind === 'bond' && !env.WIFEED_API_KEY?.trim();
  const usePublishedNav = kind === 'fund' && usePublicFundNav(symbol, env);
  const isListedSecurity = kind === 'stock' || kind === 'etf';
  const useSsi = env.MARKET_SECURITIES_PROVIDER !== 'wifeed';
  const licensedHistoryReady = useSsi
    ? env.SSI_API_KEY?.trim() && env.SSI_API_SECRET?.trim() &&
      ['1', '1000'].includes(env.SSI_PRICE_MULTIPLIER)
    : env.WIFEED_API_KEY?.trim();

  try {

    // ==============================================
    // 1. CRYPTO - COINGECKO
    // ==============================================

    if (
      kind === 'crypto' &&
      Object.hasOwn(coins, symbol)
    ) {
      const headers = env.COINGECKO_API_KEY
        ? {
            'x-cg-demo-api-key':
              env.COINGECKO_API_KEY
          }
        : {};

      const r = await request(
        `https://api.coingecko.com/api/v3/coins/${coins[symbol]}/market_chart?vs_currency=vnd&days=${days}`,
        { headers }
      );

      if (!Array.isArray(r?.prices)) {
        throw Error();
      }

      rows = r.prices.filter(
        x => Array.isArray(x) && x.length >= 2
      );

      source = 'CoinGecko';

    // ==============================================
    // 2. FOREIGN CURRENCY - FRANKFURTER
    // ==============================================

    } else if (
      kind === 'foreignCurrency' &&
      symbol !== 'VND'
    ) {
      const q = new URLSearchParams({
        base: symbol,
        quotes: 'VND',
        from: date(now - days * day),
        to: date(now)
      });

      const r = await request(
        'https://api.frankfurter.dev/v2/rates?' + q
      );

      if (!Array.isArray(r)) {
        throw Error();
      }

      rows = r
        .filter(
          x =>
            x?.base === symbol &&
            x.quote === 'VND'
        )
        .map(
          x => [time(x.date), x.rate]
        );

      source = 'Frankfurter';

    // ==============================================
    // 3. GOLD HISTORY - FIXED VANG.TODAY
    // ==============================================

    } else if (kind === 'metal') {

      actualDays = Math.min(days, 30);

      const [product, unit] = symbol.split('-');

      const productCodes = {
        SJC: 'SJL1L10',
        SJCRING: 'SJ9999'
      };

      const code = productCodes[product];

      const divisor = {
        LUONG: 1,
        CHI: 10,
        GRAM: 37.5
      }[unit];

      if (!code || !divisor) {
        throw fail(
          'Loại vàng hoặc đơn vị không hợp lệ.',
          400
        );
      }

      const url =
        `https://www.vang.today/api/prices?type=${code}&days=${actualDays}`;

      const r = await request(url);

      if (r?.success !== true) {
        throw Error('Gold history request failed');
      }

      if (r.type && r.type !== code) {
        throw Error('Invalid gold product');
      }

      const items = Array.isArray(r.history)
        ? r.history
        : Array.isArray(r.data)
          ? r.data
          : [];

      rows = items
        .map(item => {

          if (!item) {
            return null;
          }

          // Actual API structure:
          // item.prices.SJL1L10.buy

          let priceData;

          if (item.prices != null) {
            priceData = item.prices[code];
          } else if (
            (item.type_code ??
              item.type ??
              r.type) === code
          ) {
            // Support legacy response structure
            priceData = item;
          }

          if (!priceData) {
            return null;
          }

          const buy = parsePrice(priceData.buy);

          if (!validPrice(buy)) {
            return null;
          }

          const timestamp =
            item.update_time ??
            item.timestamp;

          const observedAt =
            Number.isSafeInteger(timestamp)
              ? timestamp * 1000
              : time(item.date);

          if (!Number.isFinite(observedAt)) {
            return null;
          }

          // Convert VND per tael to selected unit

          const unitPrice = Number(
            (buy / divisor).toFixed(6)
          );

          return [
            observedAt,
            unitPrice
          ];

        })
        .filter(row => row !== null)
        .sort((a, b) => a[0] - b[0]);

      source = 'vang.today · giá mua vào';

      if (rows.length === 0) {
        throw Error('No valid gold history');
      }

    // ==============================================
    // 4. STOCK AND ETF - SSI
    // ==============================================

    } else if (isListedSecurity && !licensedHistoryReady) {
      const from = vnDate(now - (days - 1) * day);
      rows = (await securitiesHistory(symbol))
        .filter(point => point.observedAt >= from)
        .map(point => [time(point.observedAt), point.unitPrice]);
      source = cafeFSecuritiesSource;
    } else if (isListedSecurity && useSsi) {

      const base =
        'https://api.ssi.com.vn/api/v3';

      const token = await request(
        base + '/auth/token',
        {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json'
          },
          body: JSON.stringify({
            apiKey: env.SSI_API_KEY,
            apiSecret: env.SSI_API_SECRET
          })
        }
      );

      if (
        typeof token?.accessToken !== 'string' ||
        !token.accessToken
      ) {
        throw Error();
      }

      const q = new URLSearchParams({
        symbol,
        from: vnDate(now - days * day)
          .replaceAll('-', '/'),
        to: vnDate(now)
          .replaceAll('-', '/'),
        pageIndex: '1',
        pageSize: '100'
      });

      const r = await request(
        base + '/data/securitiesSummary?' + q,
        {
          headers: {
            Authorization:
              'Bearer ' + token.accessToken,
            'Content-Type': 'application/json'
          }
        }
      );

      const items = Array.isArray(r)
        ? r
        : r?.data;

      if (
        !Array.isArray(items) ||
        Number(r?.totalPages ?? 1) > 1
      ) {
        throw Error();
      }

      rows = items
        .filter(
          x =>
            x?.symbol === symbol &&
            validPrice(parsePrice(x.close))
        )
        .map(x => [
          time(x.tradingDate),
          parsePrice(x.close) *
            Number(env.SSI_PRICE_MULTIPLIER)
        ]);

      source = 'SSI · giá đóng cửa';

    // ==============================================
    // 5. STOCK, ETF, BOND AND FUND - WIFEED
    // ==============================================

    } else if (useHnxBonds) {
      actualDays = Math.min(days, hnxBondHistoryDays);
      const from = vnDate(now - (actualDays - 1) * day);
      rows = (await bondTrades(symbol))
        .filter(point => point.observedAt.slice(0, 10) >= from)
        .map(point => [time(point.observedAt), point.unitPrice]);
      source = hnxBondSource;
    } else if (usePublishedNav) {
      const history = await fundHistory(symbol, days, { now });
      source = history.source;
      actualDays = history.coveredDays;
      rows = history.points.map(point => [time(point.observedAt), point.unitPrice]);
    } else if (
      ['stock', 'etf', 'bond', 'fund']
        .includes(kind)
    ) {
      if (!env.WIFEED_API_KEY?.trim()) {
        throw new MarketSourceNotConfigured('WiFeed');
      }

      const fund = kind === 'fund';

      const group = {
        stock: 7,
        etf: 2,
        bond: 1
      }[kind];

      const q = new URLSearchParams({
        apikey: env.WIFEED_API_KEY,
        'from-date': vnDate(now - days * day),
        'to-date': vnDate(now)
      });

      if (fund) {
        q.set('maquy', symbol);
      } else {
        q.set('symbol', symbol);
        q.set(
          'security_group_id',
          String(group)
        );
        q.set('page', '1');
        q.set('limit', '100');
      }

      const endpoint = fund
        ? 'quy-dau-tu/nav'
        : 'du-lieu-gia-eod/root-put';

      const r = await request(
        'https://wifeed.vn/api/' +
          endpoint +
          '?' +
          q
      );

      if (
        !Array.isArray(r?.data) ||
        Number(r?.meta?.total_page ?? 1) > 1
      ) {
        throw Error();
      }

      rows = r.data
        .filter(
          x =>
            x &&
            (fund ? x.maquy : x.symbol) === symbol
        )
        .filter(
          x =>
            fund ||
            (
              Number(x.security_group_id) === group &&
              (
                kind === 'bond'
                  ? Number(x.market_id) === 4
                  : [6, 7, 8].includes(
                      Number(x.market_id)
                    )
              ) &&
              (
                Number(x.volume_match) > 0 ||
                Number(x.volume_put) > 0
              )
            )
        )
        .map(x => [
          time(
            fund ? x.ngay : x.trading_date
          ),
          parsePrice(
            fund ? x.giatri_taisan_ccq : x.close
          )
        ]);

      source = fund
        ? 'WiFeed · NAV/CCQ'
        : 'WiFeed · giá đóng cửa';

    } else {
      throw fail(
        'Chưa hỗ trợ lịch sử giá bên ngoài cho mã này.',
        503
      );
    }

    // ==============================================
    // 6. NORMALIZE AND RETURN RESPONSE
    // ==============================================

    const points = normalize(
      rows,
      now,
      actualDays
    );

    if (!points.length && !useHnxBonds && !usePublishedNav) {
      throw Error('No valid history points');
    }

    if (kind === 'metal') {
      console.log('[GOLD HISTORY]', {
        symbol,
        requestedDays: days,
        coveredDays: actualDays,
        points: points.length
      });
    }

    return {
      kind,
      symbol,
      currency: 'VND',
      source,
      requestedDays: days,
      coveredDays: actualDays,
      points
    };

  } catch (e) {

    if ([400, 503].includes(e?.status)) {
      throw e;
    }

    // Do not log provider URLs or credentials.
    console.warn('[MARKET HISTORY ERROR]', {
      kind,
      symbol,
      days
    });

    throw fail(
      'Không lấy được lịch sử giá hợp lệ từ nguồn bên ngoài.'
    );
  }
}

// ==================================================
// CACHE AND CONCURRENT REQUEST CONTROL
// ==================================================

const cache = new Map();
const pending = new Map();

export function cachedHistory(
  kind,
  symbol,
  days
) {
  if (
    !supportedQuote(kind, symbol) ||
    ![7, 30, 90].includes(days)
  ) {
    return Promise.reject(
      fail(
        'Mã hoặc khoảng thời gian không hợp lệ.',
        400
      )
    );
  }

  const key = `${kind}:${symbol}:${days}`;

  const hit = cache.get(key);

  // Cache for 5 minutes

  if (
    hit &&
    Date.now() - hit.at < 300000
  ) {
    return Promise.resolve(hit.data);
  }

  if (pending.has(key)) {
    return pending.get(key);
  }

  if (pending.size >= 8) {
    return Promise.reject(
      fail(
        'Nguồn lịch sử giá đang bận.',
        503
      )
    );
  }

  const task = marketHistory(
    kind,
    symbol,
    days
  )
    .then(data => {

      if (cache.size >= 128) {
        cache.delete(
          cache.keys().next().value
        );
      }

      cache.set(key, {
        at: Date.now(),
        data
      });

      return data;

    })
    .finally(() => {
      pending.delete(key);
    });

  pending.set(key, task);

  return task;
}

