import test from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import { createVucarReader, estimateVehicle, vehicleVariants } from '../src/services/vehicle-valuation.js';
import { estimateFromListings } from '../src/services/property-valuation.js';
import { liveSymbol, readSsiTrade } from '../src/services/ssi-live.js';
import { liveMarketRoutes } from '../src/routes/live-market.routes.js';

const car = { brand: 'Toyota', model: 'Vios', year: 2022 };
const request = { ...car, variant: 'G 1.5 CVT', mileage: 50000 };
const time = new Date('2026-12-11T02:30:00Z');
const result = {
  estimate_available: true, currency: 'VND',
  vehicle: { ...request, brand: 'toyota', model: 'vios', mileage_km: request.mileage },
  estimated_price_range_vnd: { low: 400_000_000, high: 500_000_000 },
};

test('Vucar uses a read-only catalog and the matching price interval', async () => {
  const catalog = await vehicleVariants(car, async (tool, args) => {
    assert.equal(tool, 'vucar_car_catalog');
    assert.deepEqual(args, car);
    return { ...car, matched: true, level: 'variants', items: [request.variant] };
  });
  assert.deepEqual(catalog.items, [request.variant]);
  const quote = await estimateVehicle(request, async (tool, args) => {
    assert.equal(tool, 'vucar_estimate_price');
    assert.deepEqual(args, request);
    return result;
  }, time);
  assert.equal(quote.estimate, '450000000');
  assert.equal(quote.identity.mileage, 50000);
  assert.equal(quote.sourceUrl, 'https://vucar.vn/ai');
  await assert.rejects(estimateVehicle(request, async () => ({
    ...result, vehicle: { ...result.vehicle, year: 2020 },
  })), { status: 502 });
});

test('Vucar reader negotiates the protocol and validates the tool response', async () => {
  const methods = [];
  const read = createVucarReader(async (url, { body, headers }) => {
    assert.equal(url, 'https://vucar.vn/api/mcp');
    const { id, method } = JSON.parse(body);
    methods.push(method);
    if (method === 'initialize') {
      return Response.json({ id, result: { protocolVersion: '2025-03-26' } },
        { headers: { 'Mcp-Session-Id': 'test-session' } });
    }
    assert.equal(headers.get('MCP-Protocol-Version'), '2025-03-26');
    assert.equal(headers.get('Mcp-Session-Id'), 'test-session');
    if (method === 'notifications/initialized') return new Response(null, { status: 202 });
    return new Response(`data: ${JSON.stringify({ id, result: { content: [
      { type: 'text', text: JSON.stringify(result) },
    ] } })}\n\n`);
  });
  assert.equal((await estimateVehicle(request, read, time)).estimate, '450000000');
  assert.deepEqual(methods, ['initialize', 'notifications/initialized', 'tools/call']);
});

test('reject a model year entered as a variant before sending it to Vucar', async () => {
  await assert.rejects(
    estimateVehicle({ ...request, variant: '2019' }, async () => assert.fail('unexpected request')),
    { status: 400, message: /năm sản xuất/ },
  );
});

test('property comparables scale asking prices, exclude mismatches and preserve sources', () => {
  const input = { listingType: 'dat', district: 'Bình Tân', ward: 'Tân Tạo', areaM2: '100.25' };
  const row = (id, area, price, custom = {}) => ({
    city: 'Hồ Chí Minh', district: 'Binh Tan', ward: 'Tân Tạo', listing_type: 'dat',
    posted_date: '2026-12-04', id, url: 'https://example.invalid/' + id,
    area_m2: area, price_vnd: price, ...custom,
  });
  const rows = [
    row('a', 100, 2000000000), row('b', 110, 3300000000), row('c', 120, 4800000000),
    row('duplicate', 100, 2000000000), row('outside', 100, 3000000000, { ward: 'An Lạc' }),
    row('old', 100, 3000000000, { posted_date: '2024-01-01' }),
  ];
  const quote = estimateFromListings(input, rows, time);
  assert.equal(quote.sampleCount, 3);
  assert.deepEqual([quote.low, quote.estimate, quote.high], ['2005000000', '3007500000', '4010000000']);
  assert.deepEqual(quote.samples.map((item) => item.url), ['a', 'b', 'c'].map((id) => 'https://example.invalid/' + id));
  assert.throws(() => estimateFromListings(input, rows.slice(4), time), { status: 400 });
});

test('SSI live accepts only actual matched prices and converts exchange time', () => {
  const row = { s: 'SSI', t: '2026/12/11 09:29:59', p: '45500', q: '100', v: '554321' };
  const tick = readSsiTrade({ topic: 'trade.SSI', data: row }, time.getTime());
  assert.equal(tick.price, '45500');
  assert.equal(tick.observedAt, '2026-12-11T02:29:59.000Z');
  assert.equal(readSsiTrade({ ...row, p: '0' }, time.getTime()), null);
  assert.equal(readSsiTrade({ ...row, t: '2026/11/31 09:14:00' }, time.getTime()), null);
  assert.equal(readSsiTrade({ topic: 'quote.SSI', data: row }, time.getTime()), null);
  assert.equal(liveSymbol('*'), null);
  assert.equal(liveSymbol('FUEVFVND'), 'FUEVFVND');
});

test('live HTTP stream sends a newer tick and closes its subscription', async (t) => {
  let price = '45500';
  let markClosed;
  const closed = new Promise((resolve) => { markClosed = resolve; });
  const feed = {
    watch(symbol) {
      assert.equal(symbol, 'SSI');
      return { read: () => ({ state: 'connected', tick: { symbol, price } }), close: markClosed };
    },
  };
  const app = express();
  app.use(liveMarketRoutes(feed, (req, _res, next) => {
    req.auth = { userId: 'test-reader' };
    next();
  }));
  const server = app.listen(0, '127.0.0.1');
  const abort = new AbortController();
  t.after(() => {
    abort.abort();
    server.close();
  });
  await new Promise((resolve) => server.once('listening', resolve));
  const response = await fetch('http://127.0.0.1:' + server.address().port + '/live?symbol=SSI', {
    signal: AbortSignal.any([abort.signal, AbortSignal.timeout(7000)]),
  });
  assert.match(response.headers.get('content-type'), /^text\/event-stream/);
  const reader = response.body.getReader();
  assert.match(new TextDecoder().decode((await reader.read()).value), /45500/);
  price = '45600';
  assert.match(new TextDecoder().decode((await reader.read()).value), /45600/);
  await reader.cancel();
  await closed;
});
