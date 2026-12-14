import { z } from 'zod';

const monthsInDays = 120;
const provider = 'bds.chat';
const sourceUrl = 'https://bds.chat/vi/developers';
const label = z.string().trim().min(1).max(80);
const areaPattern = /^\d{1,7}(?:\.\d{1,3})?$/;
export const propertyRequest = z.object({
  listingType: z.enum(['dat', 'nha', 'can_ho']),
  district: label,
  ward: label,
  street: label.optional(),
  areaM2: z.string().regex(areaPattern).refine((area) => Number(area) > 0),
}).strict();

const fold = (s) => typeof s === 'string'
  ? s.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '').replaceAll('đ', 'd')
    .replace(/[^a-z0-9 ]/g, ' ').trim().replace(/\s+/g, ' ')
  : '';
const divide = (amount, units) => (amount + units / 2n) / units;
const scaledArea = (value) => {
  const [whole, fraction = ''] = String(value).split('.');
  return BigInt(whole + fraction.padEnd(3, '0'));
};
const unavailable = (message, status = 502) => Object.assign(new Error(message), { status });

export function estimateFromListings(input, rows, now) {
  if (!Array.isArray(rows)) throw unavailable('Nguồn bất động sản trả dữ liệu không hợp lệ.');
  const { district, ward, street, listingType, areaM2 } = input;
  const targetArea = scaledArea(areaM2);
  const comparable = [];
  const seen = new Set();
  for (const row of rows.slice(0, 100)) {
    if (!row || typeof row !== 'object') continue;
    const age = now.getTime() - Date.parse(row.posted_date ?? '');
    const areaText = String(row.area_m2);
    const city = fold(row.city);
    const sourceId = row.source_listing_id || row.id;
    const url = typeof row.url === 'string' ? URL.parse(row.url) : null;
    if (
      !['ho chi minh', 'tp ho chi minh', 'tphcm'].includes(city) ||
      fold(row.district) !== fold(district) || fold(row.ward) !== fold(ward) ||
      (street && fold(row.street) !== fold(street)) || row.listing_type !== listingType ||
      !Number.isFinite(age) || age < 0 || age > monthsInDays * 86_400_000 ||
      !Number.isSafeInteger(row.price_vnd) || row.price_vnd <= 0 ||
      !areaPattern.test(areaText) || typeof row.id !== 'string' || !sourceId ||
      url?.protocol !== 'https:' || url.username || url.password ||
      /synthetic|mock|sample|demo/.test(String(row.data_class ?? '').toLowerCase())
    ) continue;
    const area = scaledArea(areaText);
    if (area === 0n || area * 4n < targetArea * 3n || area * 4n > targetArea * 5n) continue;
    const key = `${row.price_vnd}:${area}:${fold(row.street)}`;
    const listing = `${row.source}:${sourceId}`;
    if (seen.has(url.href) || seen.has(key) || seen.has(listing)) continue;
    seen.add(url.href);
    seen.add(key);
    seen.add(listing);
    const adjusted = divide(BigInt(row.price_vnd) * targetArea, area);
    if (adjusted < 1n || adjusted > BigInt(Number.MAX_SAFE_INTEGER)) continue;
    comparable.push({
      amount: adjusted, price: String(row.price_vnd), areaM2: areaText,
      observedAt: new Date(now.getTime() - age).toISOString(), url: url.href,
    });
  }
  if (comparable.length < 3) {
    throw unavailable('Chưa đủ 3 tin rao phù hợp trong 120 ngày ở khu vực đã chọn.', 400);
  }
  comparable.sort((a, b) => a.amount < b.amount ? -1 : a.amount > b.amount ? 1 : 0);
  const middle = Math.floor(comparable.length / 2);
  const estimate = comparable.length % 2 === 0
    ? divide(comparable[middle - 1].amount + comparable[middle].amount, 2n)
    : comparable[middle].amount;
  const excerpts = [...new Set([comparable[0], comparable[middle], comparable.at(-1)])]
    .map(({ amount, ...fields }) => fields);
  return {
    kind: 'realEstate', currency: 'VND', basis: 'asking_price_comparables',
    source: provider, sourceUrl, fetchedAt: now.toISOString(),
    identity: { city: 'TP.HCM', ...input }, sampleCount: comparable.length,
    low: String(comparable[0].amount), high: String(comparable.at(-1).amount),
    estimate: String(estimate), samples: excerpts,
  };
}

export async function estimateProperty(input, { fetcher = fetch, key = process.env.BDS_CHAT_API_KEY,
  now = new Date() } = {}) {
  if (!key) throw unavailable('Chưa cấu hình nguồn tin rao bất động sản bds.chat.', 503);
  const url = new URL('/listings', 'https://api.bds.chat');
  url.search = new URLSearchParams({
    district: input.district, ward: input.ward, listing_type: input.listingType, limit: '50',
  }).toString();
  let body;
  try {
    const response = await fetcher(url, {
      headers: { Authorization: `Bearer ${key}`, Accept: 'application/json' },
      redirect: 'error', signal: AbortSignal.timeout(8000),
    });
    if (!response.ok) throw Error('Property data unavailable');
    body = await response.json();
  } catch {
    throw unavailable('Chưa lấy được tin rao từ bds.chat. Hãy thử lại sau.');
  }
  return estimateFromListings(input, body.listings, now);
}
