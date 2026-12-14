import test from 'node:test';
import assert from 'node:assert/strict';
import { readCafeFSecuritiesHistory, cafeFSecuritiesSource, cafeFSecuritiesQuote } from '../src/services/cafef-securities-history.js';
import { marketHistory } from '../src/services/market-history.js';

const now = Date.parse('2026-12-11T10:00:00Z');
const trade = (day, price, other = {}) => ({
  Symbol: 'FPT',
  Ngay: day,
  GiaDongCua: price,
  GiaDieuChinh: price / 2,
  KhoiLuongKhopLenh: 10_000,
  ...other,
});
const page = (total, rows) => new Response(JSON.stringify({
  Success: true,
  Data: { TotalCount: total, Data: rows },
}), { headers: { 'Content-Type': 'text/plain; charset=utf-8' } });

test('public history paginates, uses only the exact symbol and converts unadjusted prices to VND', async () => {
  const pages = [];
  const result = await readCafeFSecuritiesHistory('FPT', {
    now,
    request: async url => {
      const params = url.searchParams;
      assert.equal(url.origin, 'https://cafef.vn');
      assert.equal(params.get('Symbol'), 'FPT');
      assert.equal(params.get('StartDate'), '09/13/2026');
      assert.equal(params.get('EndDate'), '12/11/2026');
      const index = params.get('PageIndex');
      pages.push(index);
      return index === '1'
        ? page(3, [trade('10/12/2026', 48.3), trade('09/12/2026', 75, { Symbol: 'VNM' })])
        : page(3, [trade('26/11/2026', 44.5, { GiaDieuChinh: 43.5 })]);
    },
  });
  assert.deepEqual(pages, ['1', '2']);
  assert.deepEqual(result, [
    { observedAt: '2026-11-26', unitPrice: 44500 },
    { observedAt: '2026-12-10', unitPrice: 48300 },
  ]);
});

test('an unfinished session, invalid dates and rows without matched volume are excluded', async () => {
  const result = await readCafeFSecuritiesHistory('FPT', {
    now: Date.parse('2026-12-11T04:30:00Z'),
    request: async url => {
      assert.equal(url.searchParams.get('EndDate'), '12/10/2026');
      return page(4, [
        trade('11/12/2026', 47.6),
        trade('10/12/2026', 48.3),
        trade('09/12/2026', 47.4, { KhoiLuongKhopLenh: 0 }),
        trade('31/11/2026', 45),
      ]);
    },
  });
  assert.deepEqual(result, [{ observedAt: '2026-12-10', unitPrice: 48300 }]);
});

test('overlapping or incomplete pages cannot be displayed as a complete series', async () => {
  const sample = trade('10/12/2026', 48.3);
  for (const secondPage of [page(3, []), page(3, [sample])]) {
    await assert.rejects(readCafeFSecuritiesHistory('FPT', {
      now,
      request: async url => url.searchParams.get('PageIndex') === '1'
        ? page(3, [sample, trade('09/12/2026', 47.4)])
        : secondPage,
    }), { status: 502 });
  }
});

test('the chart uses public closing prices for requested ranges when the licensed feed is unconfigured', async () => {
  const points = [
    { observedAt: '2026-09-14', unitPrice: 64000 },
    { observedAt: '2026-11-26', unitPrice: 44500 },
    { observedAt: '2026-12-10', unitPrice: 48300 },
  ];
  for (const [days, prices] of [[7, [48300]], [30, [44500, 48300]], [90, [64000, 44500, 48300]]]) {
    const history = await marketHistory('stock', 'FPT', days, {
      now,
      env: {},
      securitiesHistory: async symbol => {
        assert.equal(symbol, 'FPT');
        return points;
      },
    });
    assert.equal(history.source, cafeFSecuritiesSource);
    assert.equal(history.coveredDays, days);
    assert.deepEqual(history.points.map(point => point.unitPrice), prices);
  }
});

test('the valuation uses the newest actual closing trade and refuses a stale price', async () => {
  const older = { observedAt: '2026-11-26', unitPrice: 44500 };
  const latest = { observedAt: '2026-12-10', unitPrice: 48300 };
  const quote = await cafeFSecuritiesQuote('FPT', {
    now,
    history: async symbol => {
      assert.equal(symbol, 'FPT');
      return [older, latest];
    },
  });
  assert.deepEqual(quote, { ...latest, currency: 'VND', source: cafeFSecuritiesSource });
  await assert.rejects(cafeFSecuritiesQuote('FPT', { now, history: async () => [older] }), { status: 502 });
});
