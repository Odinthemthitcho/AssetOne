import { z } from 'zod';

const endpoint = 'https://vucar.vn/api/mcp';
const protocol = '2025-03-26';
const provider = 'Vucar';
const sourceUrl = 'https://vucar.vn/ai';
const string = (max) => z.string().trim().min(1).max(max);
export const vehicleIdentity = z.object({
  brand: string(60),
  model: string(60),
  year: z.number().int().min(1990).max(2100),
}).strict();
export const vehicleRequest = vehicleIdentity.extend({
  variant: string(120).optional(),
  mileage: z.number().int().min(0).max(1_000_000),
}).strict();

const sourceError = () => Object.assign(
  new Error('Chưa lấy được dữ liệu định giá hợp lệ từ Vucar. Hãy thử lại.'), { status: 502 },
);
const unavailable = () => Object.assign(
  new Error('Vucar chưa có giá cho cấu hình xe này. Hãy kiểm tra đời xe, phiên bản và số km.'), { status: 400 },
);
const price = z.number().int().positive().max(Number.MAX_SAFE_INTEGER);
const estimateResult = z.object({
  estimate_available: z.literal(true),
  vehicle: vehicleIdentity.extend({
    variant: z.string().nullable(),
    mileage_km: z.number().int(),
  }).strip(),
  currency: z.literal('VND'),
  estimated_price_range_vnd: z.object({ low: price, high: price }),
});
const catalogResult = vehicleIdentity.extend({
  level: z.literal('variants'),
  matched: z.literal(true),
  items: z.array(string(120)).max(100),
}).strip();

function sameVehicle(input, source) {
  const sameText = (a, b) => a.trim().toLocaleLowerCase('vi') === b.trim().toLocaleLowerCase('vi');
  return sameText(input.brand, source.brand) && sameText(input.model, source.model) &&
    input.year === source.year;
}

export function createVucarReader(fetcher = fetch) {
  return async (tool, args) => {
    const headers = new Headers({ 'Content-Type': 'application/json',
      Accept: 'application/json, text/event-stream' });
    const signal = AbortSignal.timeout(9000);
    async function call(method, params, id) {
      const response = await fetcher(endpoint, {
        method: 'POST', redirect: 'error', headers, signal,
        body: JSON.stringify({ jsonrpc: '2.0', id, method, params }),
      });
      if (!response.ok) throw sourceError();
      const session = response.headers.get('Mcp-Session-Id');
      if (session) headers.set('Mcp-Session-Id', session);
      if (id === undefined) return;
      const body = await response.text();
      const envelope = body.split(/\r?\n/).find((line) => line.startsWith('data: '))?.slice(6) ?? body;
      const decoded = JSON.parse(envelope);
      if (decoded.id !== id || !decoded.result) throw sourceError();
      return decoded.result;
    }
    try {
      const initial = await call('initialize', {
        protocolVersion: protocol, capabilities: {},
        clientInfo: { name: 'AssetOne', version: '1.0' },
      }, 1);
      if (initial.protocolVersion !== protocol) throw sourceError();
      headers.set('MCP-Protocol-Version', protocol);
      await call('notifications/initialized');
      const result = await call('tools/call', { name: tool, arguments: args }, 2);
      if (result.isError || result.content?.[0]?.type !== 'text') throw sourceError();
      const parsed = JSON.parse(result.content[0].text);
      if (!parsed || typeof parsed !== 'object') throw sourceError();
      return parsed;
    } catch {
      throw sourceError();
    }
  };
}

const readVucar = createVucarReader();

export async function vehicleVariants(input, read = readVucar) {
  const raw = await read('vucar_car_catalog', input);
  if (raw.matched === false) throw unavailable();
  const result = catalogResult.safeParse(raw);
  if (!result.success || !sameVehicle(input, result.data)) throw sourceError();
  return { source: provider, sourceUrl, items: [...new Set(result.data.items)] };
}

export async function estimateVehicle(input, read = readVucar, now = new Date()) {
  if (/^(?:19\d{2}|20\d{2}|2100)$/.test(input.variant ?? '')) {
    throw Object.assign(new Error(
      'Mục phiên bản đang chứa năm sản xuất. Hãy chọn phiên bản trong danh mục Vucar hoặc tra tất cả phiên bản.',
    ), { status: 400 });
  }
  const raw = await read('vucar_estimate_price', input);
  if (raw.estimate_available === false) throw unavailable();
  const result = estimateResult.safeParse(raw);
  if (!result.success) throw sourceError();
  const { vehicle, estimated_price_range_vnd: range } = result.data;
  if (!sameVehicle(input, vehicle) || vehicle.mileage_km !== input.mileage ||
      (input.variant ?? null) !== vehicle.variant || range.low > range.high) throw sourceError();
  const midpoint = (BigInt(range.low) + BigInt(range.high) + 1n) / 2n;
  return {
    kind: 'vehicle', currency: 'VND', basis: 'provider_estimate',
    source: provider, sourceUrl, fetchedAt: now.toISOString(),
    identity: { brand: vehicle.brand, model: vehicle.model, year: vehicle.year,
      variant: vehicle.variant, mileage: vehicle.mileage_km },
    low: String(range.low), high: String(range.high), estimate: String(midpoint),
  };
}
