import test from 'node:test';
import assert from 'node:assert/strict';
import {referenceQuote} from '../src/services/reference-quote.js';
test('only returns provider reference quotes for supported kinds',async()=>{
 const r=await referenceQuote('crypto','BTC',async a=>{assert.equal(a.quantity,'1');return {valuation:'reference_quote',quote:{unitPrice:200,currency:'VND',source:'test'}};});
 assert.equal(r.data.unitPrice,200);
});
test('rejects invalid and unsupported kinds before calling provider',async()=>{
 for(const [k,s] of [['metal','SJC'],['crypto','../BTC'],['foreignCurrency',null]]) await assert.rejects(referenceQuote(k,s,async()=>assert.fail()),{status:400});
});
test('unavailable, malformed and wrong currency quotes are errors',async()=>{
 for(const result of [{valuation:'unverified'},{valuation:'reference_quote',quote:{unitPrice:-1,currency:'VND'}},{valuation:'reference_quote',quote:{unitPrice:1,currency:'USD'}}]) await assert.rejects(referenceQuote('crypto','BTC',async()=>result),{status:502});
});
