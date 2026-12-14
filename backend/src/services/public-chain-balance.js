const fail=(message,status=502)=>Object.assign(new Error(message),{status});
const ETH='https://ethereum-rpc.publicnode.com',BSC='https://bsc-dataseed-public.bnbchain.org',SOL='https://api.mainnet.solana.com';
const tokens={USDT:'0xdac17f958d2ee523a2206206994597c13d831ec7',USDC:'0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48'};
const genesis='5eykt4UsFv8P8NJdTREpY1vzqKqZKvdpKuc147dw2N9d';
async function rpc(url,method,params){const r=await fetch(url,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({jsonrpc:'2.0',id:1,method,params}),signal:AbortSignal.timeout(8000),redirect:'error'});if(!r.ok)throw Error('HTTP');const v=await r.json();if(v?.jsonrpc!=='2.0'||v.id!==1||v.error||!Object.hasOwn(v,'result'))throw Error('RPC');return v.result;}
function dec(n,places){const scale=10n**BigInt(places);return (n/scale).toString()+'.'+(n%scale).toString().padStart(places,'0');}
function hex(n){if(typeof n!=='string'||!/^0x[0-9a-fA-F]{1,64}$/.test(n))throw Error('Invalid hex');return BigInt(n);}
function solAddress(a){if(!/^[1-9A-HJ-NP-Za-km-z]{32,44}$/.test(a))return false;const alphabet='123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';let n=0n;for(const c of a)n=n*58n+BigInt(alphabet.indexOf(c));let bytes=0;while(n>0n){n>>=8n;bytes++;}return bytes+(a.match(/^1*/)?.[0].length??0)===32;}
export async function publicChainBalance(symbol,address,{call=rpc}={}){
 if(typeof address!=='string'||!['ETH','BNB','SOL','USDT','USDC'].includes(symbol)||(symbol==='SOL'?!solAddress(address):!/^0x[0-9a-fA-F]{40}$/.test(address)))throw fail('Địa chỉ hoặc mạng ví không hợp lệ.',400);
 let balance,network,source;
 try{
  if(symbol==='SOL'){
   if(await call(SOL,'getGenesisHash',[])!==genesis)throw Error('Wrong network');
   const r=await call(SOL,'getBalance',[address,{commitment:'finalized'}]);
   if(!Number.isSafeInteger(r?.value)||r.value<0||!Number.isSafeInteger(r?.context?.slot)||r.context.slot<0)throw Error('Invalid balance');
   balance=dec(BigInt(r.value),9);network='Solana mainnet';source='Solana public RPC (finalized)';
  }else{
   const bnb=symbol==='BNB',url=bnb?BSC:ETH,tag=bnb?'latest':'finalized';
   if(hex(await call(url,'eth_chainId',[]))!==(bnb?56n:1n))throw Error('Wrong network');
   if(Object.hasOwn(tokens,symbol)){
    const raw=await call(url,'eth_call',[{to:tokens[symbol],data:'0x70a08231'+address.slice(2).toLowerCase().padStart(64,'0')},tag]);
    if(typeof raw!=='string'||!/^0x[0-9a-fA-F]{64}$/.test(raw))throw Error('Invalid token balance');
    balance=dec(hex(raw),6);network='Ethereum mainnet (ERC20)';
   }else{balance=dec(hex(await call(url,'eth_getBalance',[address,tag])),18);network=bnb?'BNB Smart Chain mainnet':'Ethereum mainnet';}
   source=bnb?'BNB Chain public RPC (latest)':'PublicNode Ethereum RPC (finalized)';
  }
  return {symbol,address,balance,network,source,checkedAt:new Date().toISOString(),ownership:'unverified'};
 }catch{throw fail('Không đọc được số dư hợp lệ từ RPC công khai. Thử lại sau.');}
}
