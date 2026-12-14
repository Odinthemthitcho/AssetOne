import test from 'node:test';
import assert from 'node:assert/strict';
import {normalizeAsset,checkAsset,requirements} from '../src/services/verification.js';
const asset=(kind,symbol='')=>normalizeAsset({id:'position-1',kind,name:'Test',symbol,quantity:'2',value:100,revision:'abc'});
test('all 14 kinds, cash account and card have a proof checklist and do not imply ownership',async()=>{
 for(const kind of Object.keys(requirements)){
  const r=await checkAsset(asset(kind)); assert.ok(r.requiredEvidence);assert.equal(r.ownership,'unverified');assert.equal(r.existence,'unverified');
 }
 assert.equal(Object.keys(requirements).length,16);
});
test('crypto quote uses canonical coin ID and cannot verify ownership',async()=>{
 const r=await checkAsset(asset('crypto','btc'),async url=>{assert.match(url,/ids=bitcoin/);return {bitcoin:{vnd:200,last_updated_at:1700000000}};});
 assert.equal(r.quote.value,400);assert.equal(r.valuation,'reference_quote');assert.equal(r.ownership,'unverified');
});
test('FX quote reports source date and value',async()=>{
 const r=await checkAsset(asset('foreignCurrency','usd'),async url=>{assert.match(url,/USD\/VND$/);return {rate:25000,date:'2026-12-08'};});assert.equal(r.quote.value,50000);assert.equal(r.quote.observedAt,'2026-12-08');
});
test('unavailable or malformed providers fail closed',async()=>{
 for(const fake of [async()=>{throw Error('timeout');},async()=>({rate:-1}),async()=>({rate:'25000'}),async()=>({rate:Infinity})]){
  const r=await checkAsset(asset('foreignCurrency','USD'),fake);assert.equal(r.valuation,'unverified');assert.equal(r.quote,undefined);
 }
});
test('invalid kinds and numbers rejected',()=>{
 for(const b of [{kind:'__proto__'},{quantity:'-1'},{quantity:'NaN'},{value:-1},{value:Infinity},{value:9007199254740992},{revision:5}]){
  assert.throws(()=>normalizeAsset({...asset('stock'),...b}),/không hợp lệ/);
 }
});
test('unknown coin symbol does not silently select a different asset',async()=>{
 const r=await checkAsset(asset('crypto','UNKNOWN'),async()=>{throw Error('unexpected call');});assert.equal(r.valuation,'unverified');
});
import { readEthBalance } from '../src/services/verification.js';
test('ETH balance uses exact wei conversion and does not assert ownership',async()=>{
 const r=await readEthBalance('0x'+'a'.repeat(40),async url=>{assert.match(url,/chainid=1/);return {status:'1',result:'1234567890123456789'};},'test-key');
 assert.equal(r.balanceEth,'1.234567890123456789');assert.equal(r.ownership,'unverified');
});
test('ETH invalid address, missing key, and provider error are rejected',async()=>{
 await assert.rejects(readEthBalance('bad',async()=>{},'key'),{status:400});
 await assert.rejects(readEthBalance('0x'+'a'.repeat(40),async()=>{},''),{status:503});
 await assert.rejects(readEthBalance('0x'+'a'.repeat(40),async()=>({status:'0',result:'0'}),'key'),{status:502});
});
