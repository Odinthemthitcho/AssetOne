import test from 'node:test';
import assert from 'node:assert/strict';
import {
  BondQuoteNotFound, hnxBondQuote, hnxBondSource, readHnxBondTrades,
} from '../src/services/hnx-bond-trades.js';
import { marketHistory } from '../src/services/market-history.js';
import { referenceQuote } from '../src/services/reference-quote.js';

const now = Date.parse('2026-12-11T08:30:00Z');
const symbol = 'TEST12601';
const table = rows => '<table id="tbOrgDepositBond">' +
  '<thead><tr><th data-sort="MATCH_PRICE">Giá giao dịch cuối cùng của ngày</th></tr></thead>' +
  '<tbody>' + rows.join('') + '</tbody></table>';
const trade = (day, code, quantity, price) =>
  '<tr>' + ['1', day, code, quantity, '6,000,000,000', price]
    .map(cell => '<td>' + cell + '</td>').join('') + '</tr>';
const html = (body, headers) => new Response(body, {
  headers: { 'Content-Type': 'text/html; charset=utf-8', ...headers },
});

function publicFormResponse(result) {
  return async (uri, options) => {
    const url = new URL(uri);
    assert.equal(url.hostname, 'cbonds.hnx.vn');
    if (url.pathname === '/thong-ke-thi-truong') {
      return html('<meta name="__RequestVerificationToken" content="PUBLIC_TOKEN">', {
        'Set-Cookie': 'CP-TOKEN-COOKIE=anon; Path=/',
      });
    }
    assert.equal(url.pathname, '/thong-ke-thi-truong/danh-sach');
    assert.equal(options.method, 'POST');
    assert.equal(options.headers['CP-TOKEN'], 'PUBLIC_TOKEN');
    assert.equal(options.headers.Cookie, 'CP-TOKEN-COOKIE=anon');
    const filters = options.body.get('keySearch').split('|');
    assert.equal(filters[2], symbol);
    assert.deepEqual(filters.slice(-2), ['27/11/2026', '11/12/2026']);
    assert.deepEqual(options.body.getAll('arrNumberRecord[]'), ['10', '10', '100']);
    return html(result);
  };
}

test('HNX returns exact-symbol daily trades in date order at their published VND price', async () => {
  const request = publicFormResponse(table([
    trade('10/12/2026', symbol, '31', '103,456,789'),
    trade('04/12/2026', symbol, '30', '100,510,000'),
    trade('11/12/2026', symbol, '0', '105,000,000'),
    trade('11/12/2026', symbol + 'A', '10', '200,000,000'),
    trade('12/12/2026', symbol, '18', '105,000,000'),
    trade('31/11/2026', symbol, '1', '105,000,000'),
    trade('09/12/2026', symbol, '1', '102,000,000'),
    trade('09/12/2026', symbol, '1', '102,500,000'),
  ]));
  const trades = await readHnxBondTrades(symbol, { now, request });
  assert.deepEqual(trades, [
    { observedAt: '2026-12-04T00:00:00+07:00', unitPrice: 100510000 },
    { observedAt: '2026-12-10T00:00:00+07:00', unitPrice: 103456789 },
  ]);
  const lookup = () => hnxBondQuote(symbol, { now, trades: async () => trades });
  const quote = await lookup();
  assert.equal(quote.unitPrice, 103456789);
  assert.equal(quote.currency, 'VND');
  assert.equal(quote.source, hnxBondSource);
  const previousKey = process.env.WIFEED_API_KEY;
  delete process.env.WIFEED_API_KEY;
  try {
    const response = await referenceQuote('bond', symbol, undefined, undefined, undefined,
      undefined, undefined, lookup);
    assert.equal(response.data.symbol, symbol);
    assert.equal(response.data.unitPrice, quote.unitPrice);
  } finally {
    if (previousKey !== undefined) process.env.WIFEED_API_KEY = previousKey;
  }
});

test('HNX empty or old trades have no current quote', async () => {
  const request = publicFormResponse(table([
    '<tr><td colspan="6"><div class="notfound-data">Không tìm thấy dữ liệu tìm kiếm</div></td></tr>',
  ]));
  assert.deepEqual(await readHnxBondTrades(symbol, { now, request }), []);
  const oldTrade = { observedAt: '2026-12-04T00:00:00+07:00', unitPrice: 100510000 };
  await assert.rejects(hnxBondQuote(symbol, { now, trades: async () => [oldTrade] }), BondQuoteNotFound);
  await assert.rejects(readHnxBondTrades('BAD|SYMBOL', { now, request: () => assert.fail() }), { status: 400 });
});

test('HNX rejects unrecognized price markup instead of returning a quote', async () => {
  const request = publicFormResponse('<table id="tbOrgDepositBond"><tbody></tbody></table>');
  await assert.rejects(readHnxBondTrades(symbol, { now, request }), { status: 502 });
});

test('bond history reports HNX coverage and only includes actual points in the selected period', async () => {
  const trades = [
    { observedAt: '2026-12-02T00:00:00+07:00', unitPrice: 100000000 },
    { observedAt: '2026-12-10T00:00:00+07:00', unitPrice: 104000000 },
  ];
  const options = { now, env: {}, bondTrades: async code => {
    assert.equal(code, symbol);
    return trades;
  }};
  const month = await marketHistory('bond', symbol, 30, options);
  assert.equal(month.coveredDays, 15);
  assert.equal(month.source, hnxBondSource);
  assert.deepEqual(month.points.map(point => point.unitPrice), [100000000, 104000000]);
  const week = await marketHistory('bond', symbol, 7, options);
  assert.deepEqual(week.points.map(point => point.unitPrice), [104000000]);
  const empty = await marketHistory('bond', symbol, 7, { ...options, bondTrades: async () => [] });
  assert.deepEqual(empty.points, []);
});
