import {publicChainBalance} from './public-chain-balance.js';
import { readEthBalance } from './verification.js';
const error = (message,status) => Object.assign(new Error(message),{status});
async function getJson(url) {
  const response = await fetch(url,{signal:AbortSignal.timeout(8000),redirect:'error'});
  if (!response.ok) throw error('Không đọc được địa chỉ Bitcoin.',response.status===400||response.status===404?400:502);
  return response.json();
}
export async function readWalletBalance(symbol,address,{get=getJson,eth=readEthBalance,chain=publicChainBalance}={}) {
  if (typeof address!=='string'||address!==address.trim()||address.length>100) throw error('Địa chỉ ví không hợp lệ.',400);
  if (['BNB','SOL','USDT','USDC'].includes(symbol)) return chain(symbol,address);
  if (symbol==='ETH' && eth===readEthBalance && !process.env.ETHERSCAN_API_KEY?.trim()) return chain(symbol,address);
  if (symbol==='ETH') {
    if (!/^0x[0-9a-fA-F]{40}$/.test(address)) throw error('Địa chỉ Ethereum không hợp lệ.',400);
    const r=await eth(address);
    return {symbol,address,balance:r.balanceEth,network:'Ethereum mainnet',source:r.source,checkedAt:r.checkedAt,ownership:'unverified'};
  }
  if (symbol!=='BTC') throw error('Chỉ hỗ trợ BTC và ETH mainnet.',400);
  if (!/^(?:[13][1-9A-HJ-NP-Za-km-z]{25,34}|bc1[ac-hj-np-z02-9]{11,87})$/.test(address)) throw error('Địa chỉ Bitcoin mainnet không hợp lệ.',400);
  try {
    const r=await get('https://mempool.space/api/address/'+encodeURIComponent(address));
    const a=r?.chain_stats;
    if(r?.address!==address || !Number.isSafeInteger(a?.funded_txo_sum)||!Number.isSafeInteger(a?.spent_txo_sum)||a.spent_txo_sum<0||a.funded_txo_sum<a.spent_txo_sum) throw Error('Invalid response');
    const sat=BigInt(a.funded_txo_sum)-BigInt(a.spent_txo_sum);
    const balance=(sat/100000000n).toString()+'.'+(sat%100000000n).toString().padStart(8,'0');
    return {symbol,address,balance,network:'Bitcoin mainnet',source:'mempool.space (đã xác nhận)',checkedAt:new Date().toISOString(),ownership:'unverified'};
  } catch(e) { if(e.status===400) throw e; throw error('Không đọc được số dư Bitcoin từ mempool.space.',502); }
}
