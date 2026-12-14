import test from 'node:test';
import assert from 'node:assert/strict';
import {wifeedQuote} from '../src/services/wifeed-quote.js';
import {referenceQuote} from '../src/services/reference-quote.js';
const now=Date.parse('2026-12-09T03:00:00Z'),key='fixture';
const nav={maquy:'DCDS',ngay:'2026-12-08',giatri_taisan_ccq:'80000.25',giatri_taisan:999999999};
const bond={symbol:'ABC1234567',trading_date:'2026-12-08',close:100100,security_group_id:1,market_id:4,volume_put:1};
test('fund uses latest matching NAV per certificate, not total NAV',async()=>{
 const r=await wifeedQuote('fund','DCDS',{key,now,get:async url=>{const u=new URL(url);assert.equal(u.pathname,'/api/quy-dau-tu/nav');assert.equal(u.searchParams.get('maquy'),'DCDS');assert.equal(u.searchParams.get('apikey'),key);return {data:[{...nav,ngay:'2026-12-07',giatri_taisan_ccq:79000},{...nav,maquy:'OTHER',ngay:'2026-12-09'},nav,{...nav,ngay:'2026-12-10'}]};}});assert.equal(r.unitPrice,80000.25);assert.equal(r.observedAt,'2026-12-08');
});
test('bond uses unadjusted closing price only on matching HNX corporate bond trades',async()=>{
 const r=await wifeedQuote('bond',bond.symbol,{key,now,get:async url=>{const u=new URL(url);assert.equal(u.pathname,'/api/du-lieu-gia-eod/root-put');assert.equal(u.searchParams.get('security_group_id'),'1');return {data:[bond,{...bond,trading_date:'2026-12-09',market_id:6},{...bond,trading_date:'2026-12-09',volume_put:0}]};}});assert.equal(r.unitPrice,100100);
});
test('no prices from old, ambiguous, invalid, incomplete or unrelated rows',async()=>{
 for(const data of [[{...nav,ngay:'2020-01-01'}],[{...nav,ngay:'2026-02-30'}],[{...nav,giatri_taisan_ccq:0}],[{...nav,maquy:'OTHER'}],[nav,{...nav,giatri_taisan_ccq:1}]])await assert.rejects(wifeedQuote('fund','DCDS',{key,now,get:async()=>({data})}),{status:502});
 await assert.rejects(wifeedQuote('fund','DCDS',{key,now,get:async()=>({data:[nav],meta:{total_page:2}})}),{status:502});
});
test('missing key and invalid code fail before provider request',async()=>{
 await assert.rejects(wifeedQuote('fund','DCDS',{key:'',get:async()=>assert.fail()}),{status:503});
 await assert.rejects(wifeedQuote('bond','../', {key,get:async()=>assert.fail()}),{status:400});
});
test('reference route supports both fund and bond with WiFeed configured',async t=>{
 const priorKey=process.env.WIFEED_API_KEY;
 process.env.WIFEED_API_KEY=key;
 t.after(()=>{if(priorKey===undefined)delete process.env.WIFEED_API_KEY;else process.env.WIFEED_API_KEY=priorKey;});
 for(const [kind,symbol,row] of [['fund','DCDS',nav],['bond',bond.symbol,bond]]){
 const r=await referenceQuote(kind,symbol,undefined,undefined,undefined,(k,s)=>wifeedQuote(k,s,{key,now,get:async()=>({data:[row]})}));assert.equal(r.data.kind,kind);assert.equal(r.data.symbol,symbol);
 }
});
test('optional stock and ETF provider validates security group',async()=>{
 for(const [kind,group,symbol] of [['stock',7,'FPT'],['etf',2,'E1VFVN30']]){
 const row={...bond,symbol,security_group_id:group,market_id:6,volume_match:100};const r=await wifeedQuote(kind,symbol,{key,now,get:async()=>({data:[row]})});assert.equal(r.unitPrice,bond.close);
 await assert.rejects(wifeedQuote(kind,symbol,{key,now,get:async()=>({data:[{...row,security_group_id:1}]})}),{status:502});
 }
});
