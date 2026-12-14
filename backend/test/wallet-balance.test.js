import test from 'node:test';
import assert from 'node:assert/strict';
import { readWalletBalance } from '../src/services/wallet-balance.js';
const address='1BoatSLRHtKNngkdXEeobR76b53LETtpyT';
test('BTC confirmed balance is exact, excludes unconfirmed transfers', async()=>{
 const result=await readWalletBalance('BTC',address,{get:async url=>{assert.equal(url,'https://mempool.space/api/address/'+address);return {address,chain_stats:{funded_txo_sum:100000003,spent_txo_sum:2},mempool_stats:{funded_txo_sum:90000000}};}});
 assert.equal(result.balance,'1.00000001'); assert.equal(result.ownership,'unverified');
});
test('BTC zero is a valid provider response',async()=>assert.equal((await readWalletBalance('BTC',address,{get:async()=>({address,chain_stats:{funded_txo_sum:10,spent_txo_sum:10}})})).balance,'0.00000000'));
test('reject wrong address, wrong chain and inconsistent provider response',async()=>{
 await assert.rejects(readWalletBalance('BTC','../invalid'),{status:400});
 await assert.rejects(readWalletBalance('USDT',address),{status:400});
 await assert.rejects(readWalletBalance('BTC',address,{get:async()=>({address:'other',chain_stats:{funded_txo_sum:1,spent_txo_sum:0}})}),{status:502});
});
test('ETH uses existing mainnet provider and exact decimal',async()=>{
 const ethAddress='0x'+'a'.repeat(40);
 const result=await readWalletBalance('ETH',ethAddress,{eth:async a=>{assert.equal(a,ethAddress);return {balanceEth:'0.000000000000000001',source:'Etherscan',checkedAt:'2026-12-09T00:00:00Z'};}});
 assert.equal(result.balance,'0.000000000000000001');
});
