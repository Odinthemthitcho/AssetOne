import test from 'node:test';
import assert from 'node:assert/strict';
import {normalizeStocks,fetchStocks} from '../src/services/stock-catalog.js';
test('filters warrants and normalizes common stock candidates',()=>{
 assert.deepEqual(normalizeStocks([{symbol:'FPT',symbolNameVi:'FPT',board:'HOSE'},{symbol:'CFPT01',board:'HOSE'},{symbol:'ABC',cwUnderlyingSymbol:'FPT'}],'HOSE'),[{symbol:'FPT',name:'FPT',exchange:'HOSE'}]);
});
test('SSI catalog requests market-only token and all three boards',async()=>{
 const calls=[];
 const result=await fetchStocks(async(path,options)=>{calls.push(path);if(path==='/auth/token'){assert.equal(JSON.parse(options.body).otp,undefined);return {accessToken:'example'};} assert.equal(options.headers.Authorization,'Bearer example'); const board=path.split('=')[1];return [{symbol:{HOSE:'FPT',HNX:'SHS',UPCOM:'ACV'}[board],symboNameVi:'Example',board}];},{apiKey:'test',apiSecret:'test'});
 assert.equal(calls.length,4);assert.equal(result.data.length,3);assert.equal(result.data[0].exchange,'UPCoM');
});
test('missing SSI credentials fails closed',async()=>{
 await assert.rejects(fetchStocks(async()=>assert.fail(),{}),{status:503});
});
