import { Router } from 'express';
import { requireAuth } from '../middleware/auth.middleware.js';
import { liveSymbol, SsiLiveFeed } from '../services/ssi-live.js';
import { throttle } from '../services/credentials.js';

export function liveMarketRoutes(feed = new SsiLiveFeed(), auth = requireAuth) {
  const router = Router();
  let openStreams = 0;
  const users = new Map();
  router.get('/live', throttle(30), auth, (req, res) => {
    const symbol = liveSymbol(req.query.symbol);
    if (!symbol) return res.status(400).json({ message: 'Mã cổ phiếu hoặc ETF không hợp lệ.' });
    const user = req.auth.userId;
    const userStreams = users.get(user) ?? 0;
    if (openStreams >= 120 || userStreams >= 3) {
      return res.status(503).json({ message: 'Đã đạt số luồng báo giá đồng thời.' });
    }
    const watch = feed.watch(symbol);
    openStreams++;
    users.set(user, userStreams + 1);
    res.set({
      'Content-Type': 'text/event-stream; charset=utf-8',
      'Cache-Control': 'no-store',
      'X-Accel-Buffering': 'no',
    });
    res.flushHeaders();

    let lastData;
    let lastSent = 0;
    const publish = () => {
      const state = watch.read();
      const data = JSON.stringify(state);
      if (data !== lastData) {
        lastData = data;
        lastSent = Date.now();
        if (!res.write(`data: ${data}\n\n`)) res.end();
      } else if (Date.now() - lastSent > 12_000) {
        lastSent = Date.now();
        if (!res.write(': heartbeat\n\n')) res.end();
      }
    };
    const updates = setInterval(publish, 1000);
    const expiration = setTimeout(() => res.end(), 120_000);
    res.once('close', () => {
      clearInterval(updates);
      clearTimeout(expiration);
      watch.close();
      openStreams--;
      const count = users.get(user) - 1;
      if (count === 0) users.delete(user);
      else users.set(user, count);
    });
    publish();
  });
  return router;
}
