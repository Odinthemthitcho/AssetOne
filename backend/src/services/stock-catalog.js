import { MarketSourceNotConfigured } from './market-source-error.js';

const base = 'https://api.ssi.com.vn/api/v3';
const boards = ['HOSE', 'HNX', 'UPCOM'];
let cache, pending;
export function normalizeStocks(rows, board) {
  if (!Array.isArray(rows)) throw new Error('Invalid SSI securities response');
  return rows.filter(r => typeof r?.symbol === 'string' && /^[A-Z]{3}$/.test(r.symbol) && !r.cwUnderlyingSymbol && !r.maturityDate && (r.board || board).toUpperCase() === board)
    .map(r => ({symbol:r.symbol, name:String(r.symbolNameVi || r.symboNameVi || r.symbolNameEn || r.symbol), exchange:board === 'UPCOM' ? 'UPCoM' : board}));
}
async function request(path, options = {}) {
  const res = await fetch(base + path, {...options, signal:AbortSignal.timeout(8000), redirect:'error'});
  if (!res.ok) throw new Error('SSI HTTP ' + res.status);
  return res.json();
}
export async function fetchStocks(call = request, credentials = {apiKey:process.env.SSI_API_KEY,apiSecret:process.env.SSI_API_SECRET}) {
  if (!credentials.apiKey?.trim() || !credentials.apiSecret?.trim()) {
    throw new MarketSourceNotConfigured('SSI');
  }
  // Obtain market-data-only token; no OTP or trading API.
  const auth = await call('/auth/token', {method:'POST', headers:{'Content-Type':'application/json'}, body:JSON.stringify(credentials)});
  if (typeof auth.accessToken !== 'string' || !auth.accessToken) throw new Error('Invalid SSI token');
  const headers = {'Content-Type':'application/json', Authorization:'Bearer '+auth.accessToken};
  const results = await Promise.all(boards.map(async board => normalizeStocks(await call('/data/securitiesByBoard?board='+board,{headers}),board)));
  const stocks = [...new Map(results.flat().map(row=>[row.symbol,row])).values()].sort((a,b)=>a.symbol.localeCompare(b.symbol));
  if (!stocks.length) throw new Error('Empty SSI catalog');
  return {data:stocks,source:'SSI FastConnect Market Data',observedAt:new Date().toISOString()};
}
export async function stockCatalog() {
  if (cache && Date.now()-cache.time<600000) return cache.result;
  if (!pending) pending = fetchStocks().then(result=>{cache={time:Date.now(),result};return result;}).finally(()=>{pending=null;});
  return pending;
}
