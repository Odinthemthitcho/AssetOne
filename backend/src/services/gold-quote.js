const fail = () => Object.assign(
  new Error('Khong lay duoc gia vang hop le tu nguon ben ngoai.'),
  { status: 502 }
);

const types = {
  SJC: 'SJL1L10',
  SJCRING: 'SJ9999'
};

const divisors = {
  LUONG: 1,
  CHI: 10,
  GRAM: 37.5
};

export function supportedGold(symbol) {
  return typeof symbol === 'string' &&
    /^(SJC|SJCRING)-(LUONG|CHI|GRAM)$/.test(symbol);
}

async function json(url) {
  const response = await fetch(url, {
    signal: AbortSignal.timeout(8000),
    redirect: 'error'
  });

  if (!response.ok) {
    throw fail();
  }

  return response.json();
}

function validTime(at, now) {
  return Number.isFinite(at) &&
    at <= now + 300000 &&
    at >= now - 7 * 86400000;
}

function makeQuote(buy, unit, source, at, now) {
  if (
    !Number.isSafeInteger(buy) ||
    buy <= 0 ||
    !validTime(at, now)
  ) {
    throw fail();
  }

  const price = Number(
    (buy / divisors[unit]).toFixed(6)
  );

  return {
    unitPrice: price,
    currency: 'VND',
    value: price,
    source: source,
    observedAt: new Date(at).toISOString()
  };
}

export async function goldQuote(
  symbol,
  get = json,
  now = Date.now()
) {
  if (!supportedGold(symbol)) {
    throw Object.assign(
      new Error('Loai hoac don vi vang chua ho tro.'),
      { status: 400 }
    );
  }

  const [product, unit] = symbol.split('-');
  const code = types[product];

  // Primary provider: vang.today
  try {
    const r = await get(
      'https://www.vang.today/api/prices?type=' + code
    );

    if (r?.success !== true) {
      throw fail();
    }

    // Current response structure
    if (
      r.type === code &&
      Number.isSafeInteger(r.timestamp)
    ) {
      return makeQuote(
        r.buy,
        unit,
        'vang.today - SJC buy (' + unit + ')',
        r.timestamp * 1000,
        now
      );
    }

    // Legacy response structure
    const row = Array.isArray(r.data)
      ? r.data.find(x => x?.type_code === code)
      : null;

    if (
      row &&
      Number.isSafeInteger(row.update_time)
    ) {
      return makeQuote(
        row.buy,
        unit,
        'vang.today - SJC buy (' + unit + ')',
        row.update_time * 1000,
        now
      );
    }

    throw fail();

  } catch {
    // Continue to fallback provider
  }

  // Fallback provider: iGold
  // Only for the supported SJC gold bar product
  if (product === 'SJC') {
    try {
      const id = 'sjc-gold-bar-1l-hcm';

      const r = await get(
        'https://api.igoldvn.com/api/v1/public/prices/latest?products=' + id
      );

      if (r?.success !== true) {
        throw fail();
      }

      const row = r.data?.prices?.find(
        x => x.id === id &&
          x.currency === 'VND' &&
          x.unit === 'luong'
      );

      if (!row) {
        throw fail();
      }

      return makeQuote(
        row.buy,
        unit,
        'iGold - SJC HCM buy (' + unit + ')',
        Date.parse(row.publishedAt),
        now
      );

    } catch {
      throw fail();
    }
  }

  throw fail();
}
