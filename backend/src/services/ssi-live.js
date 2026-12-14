import { MarketSourceNotConfigured } from './market-source-error.js';

const symbolPattern = /^(?:[A-Z]{3}|[EF][A-Z0-9]{4,11})$/;
const stockIndices = new Set(['HNX']);
const source = 'SSI FastConnect · giá khớp lệnh';
const providerError = () => Object.assign(
  new Error('Chưa kết nối được luồng dữ liệu thị trường SSI.'), { status: 503 },
);

export function liveSymbol(value) {
  return typeof value === 'string' && symbolPattern.test(value) && !stockIndices.has(value)
    ? value : null;
}

export function readSsiTrade(frame, now = Date.now()) {
  const row = frame?.data ?? frame;
  const symbol = liveSymbol(row?.s);
  const timestamp = typeof row?.t === 'string' &&
    /^\d{4}\/\d{2}\/\d{2} \d{2}:\d{2}:\d{2}$/.test(row.t)
    ? row.t.replaceAll('/', '-').replace(' ', 'T') : null;
  const p = typeof row?.p === 'string' ? /^(\d{1,12})(?:\.0+)?$/.exec(row.p)?.[1] : null;
  if (!symbol || !timestamp || !p || Number(p) <= 0 ||
      typeof row.q !== 'string' || !/^[1-9]\d{0,17}$/.test(row.q) ||
      typeof row.v !== 'string' || !/^[1-9]\d{0,17}$/.test(row.v)) return null;
  if (frame?.topic && !String(frame.topic).startsWith('trade.')) return null;

  const ms = Date.parse(timestamp + '+07:00');
  if (!Number.isFinite(ms) || ms > now + 30_000 || ms < now - 86_400_000 ||
      new Date(ms + 7 * 3_600_000).toISOString().slice(0, 19) !== timestamp) return null;
  return { symbol, price: String(Number(p)), volume: row.v,
    observedAt: new Date(ms).toISOString(), currency: 'VND', source };
}

async function connectSSI() {
  const apiKey = process.env.SSI_API_KEY;
  const apiSecret = process.env.SSI_API_SECRET;
  const response = await fetch('https://api.ssi.com.vn/api/v3/auth/token', {
    method: 'POST', redirect: 'error', signal: AbortSignal.timeout(6000),
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ apiKey, apiSecret }),
  });
  if (!response.ok) throw providerError();
  const { accessToken } = await response.json();
  if (typeof accessToken !== 'string' || !accessToken) throw providerError();
  return new WebSocket('wss://stream.ssi.com.vn/ws/v3', {
    headers: { Authorization: `Bearer ${accessToken}` },
  });
}

/// One upstream connection shares live subscriptions between mobile viewers.
export class SsiLiveFeed {
  #symbols = new Map();
  #socket = null;
  #opening = false;
  #reconnect = null;
  #state = 'waiting';
  #delay = 2000;
  #connect;
  #enabled;

  constructor({
    connect = connectSSI,
    enabled = () => process.env.SSI_LIVE_ENABLED === 'true' &&
      Boolean(process.env.SSI_API_KEY?.trim() && process.env.SSI_API_SECRET?.trim()),
  } = {}) {
    this.#connect = connect;
    this.#enabled = enabled;
  }

  watch(symbol) {
    if (!this.#enabled()) {
      throw new MarketSourceNotConfigured('giá trực tiếp SSI');
    }
    if (this.#symbols.size >= 40 && !this.#symbols.has(symbol)) throw providerError();
    const watched = this.#symbols.get(symbol) ?? { count: 0, tick: null };
    this.#symbols.set(symbol, watched);
    if (++watched.count === 1) this.#send('subscribe', [symbol]);
    void this.#ensureConnection();
    let closed = false;
    return {
      read: () => ({ state: this.#state, tick: watched.tick }),
      close: () => {
        if (closed) return;
        closed = true;
        if (--watched.count === 0) {
          this.#symbols.delete(symbol);
          this.#send('unsubscribe', [symbol]);
        }
        if (this.#symbols.size === 0) {
          clearTimeout(this.#reconnect);
          this.#reconnect = null;
          this.#socket?.close();
          this.#state = 'waiting';
        }
      },
    };
  }

  #send(method, symbols) {
    if (this.#socket?.readyState !== WebSocket.OPEN || symbols.length === 0) return;
    this.#socket.send(JSON.stringify({
      method, channel: 'DATA', topics: symbols.map((symbol) => `trade.${symbol}`),
    }));
  }

  #retry() {
    if (this.#symbols.size === 0 || this.#reconnect) return;
    this.#state = 'reconnecting';
    this.#reconnect = setTimeout(() => {
      this.#reconnect = null;
      void this.#ensureConnection();
    }, this.#delay);
    this.#delay = Math.min(this.#delay * 2, 30_000);
  }

  async #ensureConnection() {
    if (this.#socket || this.#opening || this.#reconnect || this.#symbols.size === 0) return;
    this.#opening = true;
    try {
      const socket = await this.#connect();
      this.#socket = socket;
      this.#bind(socket);
      if (this.#symbols.size === 0) socket.close();
    } catch {
      this.#retry();
    } finally {
      this.#opening = false;
    }
  }

  #bind(socket) {
    let lastFrame = Date.now();
    const deadline = setTimeout(() => socket.close(), 10_000);
    const heartbeats = setInterval(() => {
      if (socket.readyState !== WebSocket.OPEN) return;
      if (Date.now() - lastFrame > 45_000) return socket.close();
      socket.send(JSON.stringify({ method: 'ping_pong', channel: 'HEARTBEAT' }));
    }, 15_000);
    socket.addEventListener('open', () => {
      clearTimeout(deadline);
      this.#send('subscribe', [...this.#symbols.keys()]);
      this.#state = 'connected';
    });
    socket.addEventListener('message', (event) => {
      if (typeof event.data !== 'string' || event.data.length > 64_000) return;
      let frame;
      try { frame = JSON.parse(event.data); } catch { return; }
      lastFrame = Date.now();
      if (frame?.method === 'PING' || frame?.method === 'ping') {
        socket.send(JSON.stringify({ method: 'PONG', channel: 'HEARTBEAT' }));
      }
      const trade = readSsiTrade(frame);
      const watched = trade && this.#symbols.get(trade.symbol);
      if (!watched) return;
      const previous = watched.tick;
      if (previous && (trade.observedAt < previous.observedAt ||
          (trade.observedAt === previous.observedAt && BigInt(trade.volume) <= BigInt(previous.volume)))) return;
      watched.tick = trade;
      this.#delay = 2000;
    });
    socket.addEventListener('error', () => socket.close());
    socket.addEventListener('close', () => {
      clearInterval(heartbeats);
      clearTimeout(deadline);
      this.#socket = null;
      this.#retry();
    }, { once: true });
  }
}
