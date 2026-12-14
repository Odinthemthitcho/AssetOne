import { MarketSourceNotConfigured } from './market-source-error.js';

const base = 'https://api.ssi.com.vn/api/v3';
const fail = (message,status=502) => Object.assign(new Error(message),{status});
async function request(path, options={}) {
  const response = await fetch(base+path,{...options,signal:AbortSignal.timeout(6000),redirect:'error'});
  if (!response.ok) throw fail('SSI chưa trả dữ liệu giá. Kiểm tra quyền Market Data.');
  return response.json();
}
const day = d => new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Ho_Chi_Minh',year:'numeric',month:'2-digit',day:'2-digit'}).format(d);
export function normalizeClose(response,symbol,today,multiplier) {
  const rows = Array.isArray(response) ? response : response?.data;
  if (!Array.isArray(rows)) throw fail('SSI trả báo giá không hợp lệ.');
  const valid = rows.filter(r=>r?.symbol===symbol && typeof r.tradingDate==='string' && /^\d{4}-\d{2}-\d{2}$/.test(r.tradingDate) && Number.isFinite(Date.parse(r.tradingDate)) && new Date(r.tradingDate).toISOString().slice(0,10)===r.tradingDate && r.tradingDate<=today && /^(?:\d+)(?:\.\d+)?$/.test(String(r.close)) && Number(r.close)>0).sort((a,b)=>b.tradingDate.localeCompare(a.tradingDate));
  const row=valid[0];
  const unitPrice=row ? Number(row.close)*multiplier : NaN;
  if(!Number.isFinite(unitPrice)||unitPrice<=0||unitPrice>Number.MAX_SAFE_INTEGER) throw fail('Không có giá đóng cửa SSI hợp lệ cho mã này.');
  return {unitPrice,currency:'VND',source:'SSI FastConnect – giá đóng cửa phiên',observedAt:row.tradingDate};
}
export async function ssiQuote(symbol,call=request,config={apiKey:process.env.SSI_API_KEY,apiSecret:process.env.SSI_API_SECRET,multiplier:process.env.SSI_PRICE_MULTIPLIER},now=new Date()) {
  if (!config.apiKey?.trim() || !config.apiSecret?.trim()) {
    throw new MarketSourceNotConfigured('SSI');
  }
  // SSI examples use thousand VND. Require explicit confirmation for the actual subscribed feed.
  if (!['1', '1000'].includes(String(config.multiplier))) {
    throw new MarketSourceNotConfigured('SSI');
  }
  const auth=await call('/auth/token',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({apiKey:config.apiKey,apiSecret:config.apiSecret})});
  if(typeof auth?.accessToken!=='string'||!auth.accessToken) throw fail('Không lấy được token Market Data SSI.');
  const today=day(now); const from=day(new Date(now.getTime()-14*86400000));
  const query=new URLSearchParams({symbol,from:from.replaceAll('-','/'),to:today.replaceAll('-','/'),pageIndex:'1',pageSize:'30'});
  const response=await call('/data/securitiesSummary?'+query,{headers:{'Content-Type':'application/json',Authorization:'Bearer '+auth.accessToken}});
  return normalizeClose(response,symbol,today,Number(config.multiplier));
}
