import test from 'node:test';
import assert from 'node:assert/strict';
import {marketHistory} from '../src/services/market-history.js';
const now=Date.parse('2026-12-09T06:00:00Z'), t=now-86400000;
test('crypto uses exact coin id, VND and actual daily observations',async()=>{
 const r=await marketHistory('crypto','BTC',7,{now,env:{},request:async url=>{assert.match(url,/coins\/bitcoin\/market_chart\?vs_currency=vnd&days=7/);return {prices:[[t,120],[t+1000,121],[now,130],[now+9999999,999],[t-86400000,-1]]};}});
 assert.deepEqual(r.points.map(x=>x.unitPrice),[121,130]);assert.equal(r.source,'CoinGecko');
});
test('FX filters exact currency pair and invalid dates',async()=>{
 const r=await marketHistory('foreignCurrency','USD',30,{now,request:async()=>[{base:'USD',quote:'VND',date:'2026-12-08',rate:26000},{base:'EUR',quote:'VND',date:'2026-12-08',rate:999},{base:'USD',quote:'VND',date:'2026-12-09',rate:26031}]});assert.deepEqual(r.points.map(x=>x.unitPrice),[26000,26031]);
});
test('gold history uses exact product, buy price and unit; 30-day maximum',async()=>{
 const r=await marketHistory('metal','SJC-CHI',90,{now,request:async url=>{assert.match(url,/type=SJL1L10&days=30/);return {success:true,type:'SJL1L10',history:[{timestamp:t/1000,buy:132000000,sell:136000000},{type:'SJ9999',timestamp:now/1000,buy:999}]};}});assert.equal(r.coveredDays,30);assert.equal(r.points[0].unitPrice,13200000);assert.equal(r.points.length,1);
});
test('gold documented array is handled; missing history never fabricated',async()=>{
 const r=await marketHistory('metal','SJC-LUONG',7,{now,request:async()=>({success:true,data:[{type_code:'SJL1L10',update_time:t/1000,buy:132000000}]})});assert.equal(r.points.length,1);
 await assert.rejects(marketHistory('metal','SJC-LUONG',7,{now,request:async()=>({success:true,type:'SJL1L10',buy:132000000,timestamp:now/1000})}),{status:502});
});
test('reject invalid kinds, unsupported coin and range',async()=>{
 for(const [kind,symbol,days] of [['debt','X',7],['crypto','BTC',1],['metal','SJC',7]]) await assert.rejects(marketHistory(kind,symbol,days,{now}),{status:400});
 await assert.rejects(marketHistory('crypto','FOOBAR',7,{now}),{status:503});
});
test('configured SSI history respects its unit and the requested symbol',async()=>{
 const r=await marketHistory('stock','FPT',7,{now,env:{SSI_API_KEY:'x',SSI_API_SECRET:'y',SSI_PRICE_MULTIPLIER:'1000'},request:async url=>url.endsWith('/auth/token')?{accessToken:'fixture'}:{data:[{symbol:'FPT',tradingDate:'2026-12-08',close:125},{symbol:'VNM',tradingDate:'2026-12-08',close:1}]}});assert.equal(r.points[0].unitPrice,125000);
});
test('WiFeed NAV matches fund and refuses missing access',async()=>{
 await assert.rejects(marketHistory('fund','DCDS',7,{now,env:{PUBLIC_FUND_NAV:'false'}}),{status:503});
 const r=await marketHistory('fund','DCDS',7,{now,env:{WIFEED_API_KEY:'x'},request:async()=>({data:[{maquy:'DCDS',ngay:'2026-12-08',giatri_taisan_ccq:'50000'},{maquy:'DCDE',ngay:'2026-12-08',giatri_taisan_ccq:'1'}]})});assert.equal(r.points[0].unitPrice,50000);
});
