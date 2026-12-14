import {requirements} from './verification.js';
import {cachedQuote,supportedQuote} from './reference-quote.js';
// Independent reference valuation, never a certificate of ownership.
export async function verifyMarketAsset(a,quote=cachedQuote,now=Date.now()){
 const result={checkedAt:new Date(now).toISOString(),ownership:'unverified',existence:'unverified',valuation:'unverified',requiredEvidence:requirements[a.kind],message:'Cần xác nhận độc lập; hồ sơ tự khai không chứng minh quyền sở hữu.'};
 if(!supportedQuote(a.kind,a.symbol))return result;
 try{
  const {data:q}=await quote(a.kind,a.symbol),at=Date.parse(q.observedAt);
  if(q.kind!==a.kind||q.symbol!==a.symbol||q.currency!=='VND'||typeof q.unitPrice!=='number'||!Number.isFinite(q.unitPrice)||q.unitPrice<=0||!Number.isFinite(at)||at>now+300000||now-at>(a.kind==='crypto'?3600000:7*86400000))throw Error('Invalid quote');
  const value=Math.round(Number(a.quantity)*q.unitPrice);
  if(!Number.isSafeInteger(value)||value<0)throw Error('Invalid value');
  return {...result,valuation:'reference_quote',quote:{...q,value},message:'Đã đối chiếu báo giá từ nguồn bên ngoài. Số lượng và quyền sở hữu vẫn chưa xác minh.'};
 }catch{return {...result,message:'Nguồn giá chưa khả dụng hoặc chưa cấu hình; chưa xác minh tài sản.'};}
}
