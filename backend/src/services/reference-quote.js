import {publishedFundNavQuote,usePublicFundNav} from './public-fund-nav.js';
import {checkAsset} from './verification.js';
import {goldQuote,supportedGold} from './gold-quote.js';
import {wifeedQuote} from './wifeed-quote.js';
import {ssiQuote} from './ssi-quote.js';
import {hnxBondQuote} from './hnx-bond-trades.js';
import {cafeFSecuritiesQuote} from './cafef-securities-history.js';
import {MarketSourceNotConfigured} from './market-source-error.js';
const cache = new Map(), pending = new Map();
const fail=(message,status=502)=>Object.assign(new Error(message),{status});
export function supportedQuote(kind,symbol) {
 return typeof symbol==='string' && (kind==='metal'?supportedGold(symbol):['fund','bond'].includes(kind)?/^[A-Z0-9][A-Z0-9-]{1,29}$/.test(symbol):kind==='stock'?/^[A-Z]{3}$/.test(symbol):kind==='etf'?/^[A-Z0-9]{3,12}$/.test(symbol):kind==='foreignCurrency'?/^[A-Z]{3}$/.test(symbol):kind==='crypto'&&/^[A-Z0-9]{2,12}$/.test(symbol));
}
export async function referenceQuote(kind, symbol, check = checkAsset, stock = ssiQuote, gold = goldQuote, wi = wifeedQuote, nav = publishedFundNavQuote, bond = hnxBondQuote) {
  if (!supportedQuote(kind,symbol)) throw fail('Mã hoặc loại tài sản không hợp lệ.',400);
  let quote;
  if (kind==='metal') quote=await gold(symbol);
  else if (kind==='fund' && usePublicFundNav(symbol)) quote=await nav(symbol);
  else if (kind==='bond' && !process.env.WIFEED_API_KEY?.trim()) quote=await bond(symbol);
  else if (kind==='fund'||kind==='bond') quote=await wi(kind,symbol);
  else if (kind==='stock'||kind==='etf') {
    try {
      quote = process.env.MARKET_SECURITIES_PROVIDER === 'wifeed'
        ? await wi(kind, symbol)
        : await stock(symbol);
    } catch (error) {
      if (!(error instanceof MarketSourceNotConfigured)) throw error;
      quote = await cafeFSecuritiesQuote(symbol);
    }
  }
  else {
    const result=await check({kind,symbol,quantity:'1'});
    if(result.valuation==='reference_quote') quote=result.quote;
  }
  if (!quote || typeof quote.unitPrice !== 'number' || !Number.isFinite(quote.unitPrice) || quote.unitPrice <= 0 || quote.unitPrice>Number.MAX_SAFE_INTEGER || quote.currency !== 'VND' || typeof quote.source!=='string') throw fail('Chưa có báo giá tham khảo cho tài sản này.');
  return {data:{...quote,kind,symbol,fetchedAt:new Date().toISOString()}};
}
export function cachedQuote(kind,symbol) {
  if(!supportedQuote(kind,symbol)) return Promise.reject(fail('Mã hoặc loại tài sản không hợp lệ.',400));
  const key=kind+':'+symbol, hit=cache.get(key);
  if(hit && Date.now()-hit.time<60000) return Promise.resolve(hit.result);
  if(pending.has(key)) return pending.get(key);
  if(pending.size>=12) return Promise.reject(fail('Nguồn giá đang bận. Vui lòng thử lại.',503));
  const task=referenceQuote(kind,symbol).then(result=>{
    if(cache.size>=512) cache.delete(cache.keys().next().value);
    cache.set(key,{time:Date.now(),result}); return result;
  }).finally(()=>pending.delete(key));
  pending.set(key,task); return task;
}
