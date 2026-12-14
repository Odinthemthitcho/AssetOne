import { Router } from 'express';
import { cachedHistory } from '../services/market-history.js';
import { requireAuth } from '../middleware/auth.middleware.js';
import { cachedQuote } from '../services/reference-quote.js';
import { readWalletBalance } from '../services/wallet-balance.js';
import { stockCatalog } from '../services/stock-catalog.js';
import { MarketSourceNotConfigured } from '../services/market-source-error.js';
import { BondQuoteNotFound } from '../services/hnx-bond-trades.js';

function readError(error, fallback, statuses = [400, 502, 503]) {
  if (error instanceof MarketSourceNotConfigured) return error;
  if (statuses.includes(error?.status)) return error;
  return Object.assign(new Error(fallback), { status: 502 });
}

const router = Router();
router.use(requireAuth);
router.get('/stocks', async (req,res,next) => {
  try { res.json(await stockCatalog()); }
  catch (error) { next(readError(error, 'Không tải được danh mục SSI. Kiểm tra quyền truy cập API.', [503])); }
});
router.get('/quote', async (req,res,next) => {
  try { res.json(await cachedQuote(req.query.kind,req.query.symbol)); }
  catch (error) {
    if (error instanceof BondQuoteNotFound) {
      return res.status(error.status).json({ code: error.code, message: error.message });
    }
    next(readError(error, 'Không lấy được giá từ nguồn bên ngoài.'));
  }
});
router.get('/history', async (req,res,next) => {
  try { res.json({data:await cachedHistory(req.query.kind,req.query.symbol,Number(req.query.days))}); }
  catch (error) { next(readError(error, 'Không lấy được lịch sử giá.')); }
});
router.post('/wallet-balance', async (req,res,next) => {
  try { res.json({data:await readWalletBalance(req.body?.symbol,req.body?.address)}); }
  catch(e) { next(Object.assign(new Error([400,502,503].includes(e.status)?e.message:'Không đọc được số dư ví.'),{status:[400,502,503].includes(e.status)?e.status:502})); }
});
export default router;
