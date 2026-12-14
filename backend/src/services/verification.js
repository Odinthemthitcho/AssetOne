export const requirements = Object.freeze({
 stock:'Sao kê danh mục chứng khoán hoặc xác nhận của công ty chứng khoán',
 etf:'Sao kê số chứng chỉ quỹ và mã ETF', bond:'Hợp đồng trái phiếu, sao kê và xác nhận tổ chức phát hành',
 fund:'Sao kê chứng chỉ quỹ và xác nhận đơn vị quản lý quỹ', crypto:'Địa chỉ ví công khai, chữ ký ví hoặc sao kê sàn; không cung cấp seed phrase',
 realEstate:'Giấy chứng nhận quyền sử dụng đất, hồ sơ đăng ký và thẩm định', deposit:'Chứng nhận tiền gửi hoặc sao kê do ngân hàng cung cấp',
 foreignCurrency:'Sao kê ngoại tệ hoặc hóa đơn đổi tiền', metal:'Hóa đơn, trọng lượng và chứng thư kiểm định',
 vehicle:'Đăng ký xe, số VIN và chứng nhận đăng kiểm', retirement:'Sao kê quyền lợi từ đơn vị quản lý chương trình',
 insurance:'Hợp đồng bảo hiểm và xác nhận giá trị hoàn lại', other:'Hóa đơn, số serial hoặc chứng thư thẩm định', debt:'Hợp đồng tín dụng và xác nhận dư nợ',
 cashAccount:'Sao kê ngân hàng hoặc biên bản kiểm kê tiền mặt', card:'Xác nhận của ngân hàng phát hành; không cung cấp PAN, CVV, PIN hoặc OTP'
});
export function normalizeAsset(body) {
 const b=body??{};
 if(!Object.hasOwn(requirements,b.kind)||typeof b.id!=='string'||!b.id||b.id.length>100||typeof b.name!=='string'||!b.name.trim()||b.name.length>200||typeof b.symbol!=='string'||b.symbol.length>64||typeof b.quantity!=='string'||!/^\d{1,16}(\.\d{1,18})?$/.test(b.quantity)||!Number.isSafeInteger(b.value)||b.value<0||typeof b.revision!=='string'||b.revision.length>128) {
  throw Object.assign(new Error('Dữ liệu tài sản không hợp lệ.'),{status:400});
 }
 return {id:b.id,kind:b.kind,name:b.name.trim(),symbol:b.symbol.trim().toUpperCase(),quantity:b.quantity,value:b.value,revision:b.revision};
}
const coins={BTC:'bitcoin',ETH:'ethereum',SOL:'solana',BNB:'binancecoin',XRP:'ripple',USDT:'tether',USDC:'usd-coin',ADA:'cardano',DOGE:'dogecoin'};
async function json(url,headers={}) {
 const r=await fetch(url,{headers,signal:AbortSignal.timeout(8000),redirect:'error'});
 if(!r.ok) throw new Error('Nguồn dữ liệu không khả dụng'); return r.json();
}
export async function checkAsset(a, get=json) {
 const result={checkedAt:new Date().toISOString(),ownership:'unverified',existence:'unverified',valuation:'unverified',requiredEvidence:requirements[a.kind],message:'Cần xác nhận độc lập; hồ sơ tự khai không chứng minh quyền sở hữu.'};
 try {
  let price,source,observedAt;
  if(a.kind==='foreignCurrency' && /^[A-Z]{3}$/.test(a.symbol)) {
   const r=a.symbol==='VND'?{rate:1,date:new Date().toISOString().slice(0,10)}:await get(`https://api.frankfurter.dev/v2/rate/${a.symbol}/VND`);
   price=r.rate;source='Frankfurter (tỷ giá tham khảo)';observedAt=r.date;
  } else if(a.kind==='crypto' && Object.hasOwn(coins,a.symbol)) {
   const id=coins[a.symbol]; const headers=process.env.COINGECKO_API_KEY?{'x-cg-demo-api-key':process.env.COINGECKO_API_KEY}:{};
   const r=await get(`https://api.coingecko.com/api/v3/simple/price?ids=${id}&vs_currencies=vnd&include_last_updated_at=true`,headers);
   price=r[id]?.vnd; source='CoinGecko'; observedAt=r[id]?.last_updated_at?new Date(r[id].last_updated_at*1000).toISOString():null;
  } else return result;
  const value=Math.round(Number(a.quantity)*price);
  if(typeof price!=='number'||!Number.isFinite(price)||price<=0||!Number.isSafeInteger(value)||value<0) throw new Error('Invalid quote');
  return {...result,valuation:'reference_quote',quote:{unitPrice:price,currency:'VND',value,source,observedAt:observedAt??null},message:'Có giá tham khảo; số lượng và quyền sở hữu vẫn chưa xác minh.'};
 } catch {return {...result,message:'Không lấy được giá từ nguồn bên ngoài. Thử lại sau; không đánh dấu đã xác minh.'};}
}

// Public chain data only. A balance does not establish wallet ownership.
export async function readEthBalance(address, get=json, apiKey=process.env.ETHERSCAN_API_KEY) {
 if(typeof address!=='string'||!/^0x[0-9a-fA-F]{40}$/.test(address))throw Object.assign(new Error('Địa chỉ Ethereum không hợp lệ.'),{status:400});
 if(!apiKey)throw Object.assign(new Error('Chưa cấu hình ETHERSCAN_API_KEY.'),{status:503});
 try {
  const q=new URLSearchParams({chainid:'1',module:'account',action:'balance',address,tag:'latest',apikey:apiKey});
  const r=await get('https://api.etherscan.io/v2/api?'+q.toString());
  if(r.status!=='1'||typeof r.result!=='string'||!/^\d{1,80}$/.test(r.result))throw Error('Invalid chain response');
  const wei=BigInt(r.result),scale=10n**18n;
  return {chain:'Ethereum mainnet',balanceEth:(wei/scale).toString()+'.'+(wei%scale).toString().padStart(18,'0'),source:'Powered by Etherscan.io APIs',checkedAt:new Date().toISOString(),ownership:'unverified'};
 }catch{throw Object.assign(new Error('Không đọc được số dư Ethereum từ Etherscan.'),{status:502});}
}
