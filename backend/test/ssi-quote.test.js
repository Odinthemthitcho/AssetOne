import test from 'node:test';
import assert from 'node:assert/strict';
import {ssiQuote,normalizeClose} from '../src/services/ssi-quote.js';
import {referenceQuote} from '../src/services/reference-quote.js';
const now=new Date('2026-12-09T02:00:00Z');
const config={apiKey:'example',apiSecret:'secret',multiplier:'1000'};
const rows={data:[{symbol:'FPT',tradingDate:'2026-12-07',close:'100.5'},{symbol:'FPT',tradingDate:'2026-12-08',close:'101.2'},{symbol:'FPT',tradingDate:'2026-12-10',close:'999'},{symbol:'HPG',tradingDate:'2026-12-09',close:'999'}]};
test('select latest valid matching close and convert configured units',()=>{assert.deepEqual(normalizeClose(rows,'FPT','2026-12-09',1000),{unitPrice:101200,currency:'VND',source:'SSI FastConnect – giá đóng cửa phiên',observedAt:'2026-12-08'});});
test('SSI only uses data token and summary with requested symbol',async()=>{const calls=[];const result=await ssiQuote('FPT',async(path,options)=>{calls.push(path);if(path==='/auth/token')return {accessToken:'test'};assert.match(path,/symbol=FPT/);assert.equal(options.headers.Authorization,'Bearer test');return rows;},config,now);assert.equal(result.unitPrice,101200);assert.equal(calls.length,2);});
test('missing key or unspecified units report unconfigured data without contacting SSI', async () => {
  for (const settings of [{}, { ...config, multiplier: undefined }]) {
    await assert.rejects(
      ssiQuote('FPT', async () => assert.fail('unexpected request'), settings, now),
      { status: 503, code: 'market_source_not_configured' },
    );
  }
});
test('reject wrong symbol, invalid date or nonpositive price',()=>{for(const row of [{symbol:'ABC',tradingDate:'2026-12-08',close:'1'},{symbol:'FPT',tradingDate:'2026-02-30',close:'1'},{symbol:'FPT',tradingDate:'2026-12-08',close:'0'}])assert.throws(()=>normalizeClose([row],'FPT','2026-12-09',1000));});
test('ETF uses same market provider, not NAV or fabricated price',async()=>{const r=await referenceQuote('etf','E1VFVN30',async()=>assert.fail(),async symbol=>{assert.equal(symbol,'E1VFVN30');return {unitPrice:20000,currency:'VND',source:'SSI',observedAt:'2026-12-08'};});assert.equal(r.data.unitPrice,20000);assert.equal(r.data.kind,'etf');});
