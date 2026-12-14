import { MarketSourceNotConfigured } from './market-source-error.js';

// Documented endpoints: https://wifeed.vn/dashboard (NAV quỹ; Dữ liệu giá EOD gốc).
const error = (message,status=502)=>Object.assign(new Error(message),{status});
async function getJson(url) {
  const r=await fetch(url,{signal:AbortSignal.timeout(8000),redirect:'error'});
  if(!r.ok) throw Error('Provider unavailable');
  return r.json();
}
const dayMs=86400000;
const vnDay = time => new Date(time+7*3600000).toISOString().slice(0,10);
function dateOf(value){
  if(typeof value!=='string'||!/^\d{4}-\d{2}-\d{2}(?:T00:00:00(?:\.000)?Z)?$/.test(value))return null;
  const date=value.slice(0,10),time=Date.parse(date+'T00:00:00Z');
  return Number.isFinite(time)&&new Date(time).toISOString().slice(0,10)===date?date:null;
}
function positive(value){
  if(typeof value==='string'&&!/^\d+(?:\.\d+)?$/.test(value))return null;
  if(typeof value!=='string'&&typeof value!=='number')return null;
  const n=Number(value);return Number.isFinite(n)&&n>0&&n<=Number.MAX_SAFE_INTEGER?n:null;
}
const groups={stock:7,etf:2,bond:1};
export async function wifeedQuote(kind,symbol,{get=getJson,key=process.env.WIFEED_API_KEY,now=Date.now()}={}){
  if(!['fund','bond','stock','etf'].includes(kind)||typeof symbol!=='string'||!/^[A-Z0-9][A-Z0-9-]{1,29}$/.test(symbol))throw error('Mã chứng khoán/quỹ không hợp lệ.',400);
  if (!key?.trim()) throw new MarketSourceNotConfigured('WiFeed');
  const fund=kind==='fund', end=vnDay(now),start=vnDay(now-7*dayMs);
  const q=new URLSearchParams({apikey:key,'from-date':start,'to-date':end});
  if(fund)q.set('maquy',symbol);
  else {q.set('symbol',symbol);q.set('security_group_id',String(groups[kind]));q.set('page','1');q.set('limit','100');}
  try {
    const r=await get('https://wifeed.vn/api/'+(fund?'quy-dau-tu/nav':'du-lieu-gia-eod/root-put')+'?'+q);
    if(!Array.isArray(r?.data)||Number(r?.meta?.total_page??1)>1)throw Error('Invalid or incomplete data');
    const rows=r.data.filter(row=>row&&(fund?row.maquy:row.symbol)===symbol).filter(row=>fund||Number(row.security_group_id)===groups[kind]&&(kind==='bond'?Number(row.market_id)===4:[6,7,8].includes(Number(row.market_id)))).map(row=>({date:dateOf(fund?row.ngay:row.trading_date),price:positive(fund?row.giatri_taisan_ccq:row.close),traded:fund||positive(row.volume_match)!=null||positive(row.volume_put)!=null})).filter(row=>row.date&&row.date>=start&&row.date<=end&&row.price!==null&&row.traded).sort((a,b)=>b.date.localeCompare(a.date));
    if(!rows.length||rows.some(r=>r.date===rows[0].date&&r.price!==rows[0].price))throw Error('No unambiguous quote');
    const {date,price}=rows[0];
    return {unitPrice:price,value:price,currency:'VND',source:fund?'WiFeed · NAV/CCQ công bố':kind==='bond'?'WiFeed · HNX giá đóng cửa trái phiếu đã giao dịch':'WiFeed · giá đóng cửa chưa điều chỉnh',observedAt:date};
  }catch{throw error('Không lấy được báo giá hợp lệ từ WiFeed. Kiểm tra quyền dữ liệu và mã tài sản.');}
}
