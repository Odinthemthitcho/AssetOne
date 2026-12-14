import test from 'node:test';
import assert from 'node:assert/strict';
import {parseDragonNav,dragonNavQuote,parseDragonNavHistory,usePublicFundNav} from '../src/services/public-fund-nav.js';
import {parseVcbfNavSeries,vcbfNavQuote,vcbfNavHistory} from '../src/services/vcbf-fund-nav.js';
import {marketHistory} from '../src/services/market-history.js';
import {publicChainBalance} from '../src/services/public-chain-balance.js';
import {readWalletBalance} from '../src/services/wallet-balance.js';
const now=Date.parse('2026-12-09T03:00:00Z'),a='0x'+'a'.repeat(40);
const html='<table><tr><th>Quỹ</th><th>Loại quỹ</th><th>NAV/CCQ mới nhất</th><th>So với kỳ trước</th><th>Ngày định giá</th></tr><tr><td><a>DCDS</a>Quỹ năng động</td><td>Quỹ cổ phiếu</td><td>87.065,78 ₫</td><td>0%</td><td>07/12/2026</td></tr></table>';
test('official disclosure NAV per unit and date, no hardcoded quote',async()=>{const q=await dragonNavQuote('DCDS',{get:async()=>html,now});assert.equal(q.unitPrice,87065.78);assert.equal(q.observedAt,'2026-12-07');});
test('reject wrong fund, changed headers, stale dates, duplicate tables, and invalid price',()=>{for(const [h,s] of [[html,'DCBF'],[html,'E1VFVN30'],[html.replace('NAV/CCQ mới nhất','Tổng NAV'),'DCDS'],[html.replace('07/12/2026','07/12/2025'),'DCDS'],[html+html,'DCDS'],[html.replace('87.065,78','0,00'),'DCDS']])assert.throws(()=>parseDragonNav(h,s,now),{status:502});});
test('ETH and BNB use correct chain and wei precision',async()=>{for(const [symbol,chain] of [['ETH','0x1'],['BNB','0x38']]){const r=await publicChainBalance(symbol,a,{call:async(url,method,params)=>method==='eth_chainId'?chain:(assert.equal(params[0],a),'0x1')});assert.equal(r.balance,'0.000000000000000001');assert.equal(r.ownership,'unverified');}});
test('ERC20 fixed token contract, correct balanceOf ABI and 6 decimal precision',async()=>{for(const symbol of ['USDT','USDC']){const r=await publicChainBalance(symbol,a,{call:async(url,method,params)=>{if(method==='eth_chainId')return '0x1';assert.equal(method,'eth_call');assert.equal(params[0].data,'0x70a08231'+'0'.repeat(24)+a.slice(2));assert.equal(params[0].to,symbol==='USDT'?'0xdac17f958d2ee523a2206206994597c13d831ec7':'0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48');return '0x'+(1234567n).toString(16).padStart(64,'0');}});assert.equal(r.balance,'1.234567');}});
test('SOL uses mainnet genesis and finalized lamports',async()=>{const r=await publicChainBalance('SOL','11111111111111111111111111111111',{call:async(url,method,params)=>{if(method==='getGenesisHash')return '5eykt4UsFv8P8NJdTREpY1vzqKqZKvdpKuc147dw2N9d';assert.equal(params[1].commitment,'finalized');return {context:{slot:1},value:123};}});assert.equal(r.balance,'0.000000123');});
test('reject wrong chain, invalid addresses, malformed balances',async()=>{await assert.rejects(publicChainBalance('ETH',a,{call:async()=> '0x38'}),{status:502});await assert.rejects(publicChainBalance('SOL','abc'),{status:400});await assert.rejects(publicChainBalance('USDC',a,{call:async(u,m)=>m==='eth_chainId'?'0x1':'0x'}),{status:502});});
test('wallet dispatcher integrates new mainnet reader',async()=>{assert.equal(await readWalletBalance('SOL','11111111111111111111111111111111',{chain:async(s,a)=>s}),'SOL');});
import {verifyMarketAsset} from '../src/services/market-verification.js';
import {referenceQuote} from '../src/services/reference-quote.js';
test('explicit public NAV preference takes precedence over the configured provider',async()=>{const old=process.env.PUBLIC_FUND_NAV;process.env.PUBLIC_FUND_NAV='true';try{const q=await referenceQuote('fund','DCDS',undefined,undefined,undefined,undefined,async s=>parseDragonNav(html,s,now));assert.equal(q.data.unitPrice,87065.78);}finally{if(old===undefined)delete process.env.PUBLIC_FUND_NAV;else process.env.PUBLIC_FUND_NAV=old;}});
test('verification uses expanded source without claiming ownership',async()=>{const a={kind:'fund',symbol:'DCDS',quantity:'2'};const r=await verifyMarketAsset(a,async()=>({data:{...parseDragonNav(html,'DCDS',now),kind:'fund',symbol:'DCDS'}}),now);assert.equal(r.quote.value,174132);assert.equal(r.ownership,'unverified');assert.equal(r.valuation,'reference_quote');});
test('private asset stays unverified and requires independent evidence',async()=>{const r=await verifyMarketAsset({kind:'insurance',symbol:'ABC'},async()=>assert.fail(),now);assert.equal(r.valuation,'unverified');assert.ok(r.requiredEvidence);});

test('known public fund sources work without a WiFeed key and respect opt-out', () => {
  for (const symbol of ['DCDS', 'DCBA', 'DCBF', 'VCBF-BCF', 'VCBF-TBF', 'VCBF-FIF']) {
    assert.equal(usePublicFundNav(symbol, {}), true);
    assert.equal(usePublicFundNav(symbol, { PUBLIC_FUND_NAV: 'false' }), false);
    assert.equal(usePublicFundNav(symbol, { WIFEED_API_KEY: 'fixture' }), false);
    assert.equal(usePublicFundNav(symbol, { WIFEED_API_KEY: 'fixture', PUBLIC_FUND_NAV: 'true' }), true);
  }
  assert.equal(usePublicFundNav('E1VFVN30', {}), false);
  assert.equal(usePublicFundNav('UNKNOWN', {}), false);
});

const navTable = (symbol, rows) => '<p class="dcNavB-pTitle"><b>' + symbol + '</b> — quỹ thử</p>' +
  '<table><tr><th>Ngày</th><th>Giá NAV</th><th>Thay đổi</th></tr>' +
  rows.map(([date, value]) => '<tr><td>' + date + '</td><td>' + value + '</td><td>0%</td></tr>').join('') +
  '</table>';

test('Dragon history uses the exact fund panel and the actual disclosed date range', async () => {
  const page = html +
    navTable('DCDS', [['07/12/2026', '87.065,78 ₫'], ['01/12/2026', '88.105,57 ₫']]) +
    navTable('DCBA', [['07/12/2026', '9.275,32 ₫']]);
  const history = await marketHistory('fund', 'DCDS', 90, {
    env: {},
    now,
    fundHistory: async (symbol, days) => parseDragonNavHistory(page, symbol, days, now),
  });
  assert.equal(history.coveredDays, 9);
  assert.match(history.source, /Dragon Capital/);
  assert.deepEqual(history.points.map(point => point.unitPrice), [88105.57, 87065.78]);
  assert.deepEqual(parseDragonNavHistory(page, 'DCBA', 90, now).points.map(point => point.unitPrice), [9275.32]);
  assert.throws(() => parseDragonNavHistory(page, 'DCIP', 90, now), { status: 502 });
  const conflict = navTable('DCDS', [['07/12/2026', '87.065,78 ₫'], ['07/12/2026', '88.105,57 ₫']]);
  assert.throws(() => parseDragonNavHistory(conflict, 'DCDS', 30, now), { status: 502 });
});

test('VCBF reads raw NAV per unit and never substitutes benchmark values', async () => {
  const htmlWithChart = "var json_parse = JSON.parse('[{\"d\":\"07\",\"m\":\"12\",\"Y\":\"2026\",\"price\":37664.30}," +
    "{\"d\":\"06\",\"m\":\"12\",\"Y\":\"2026\",\"price\":37417.75},{\"d\":\"30\",\"m\":\"02\",\"Y\":\"2026\",\"price\":99999}," +
    "{\"d\":\"01\",\"m\":\"12\",\"Y\":\"2026\",\"price\":37000},{\"d\":\"01\",\"m\":\"12\",\"Y\":\"2026\",\"price\":37001}]');" +
    "var json_benchmark = JSON.parse('[{\"d\":\"07\",\"m\":\"12\",\"Y\":\"2026\",\"price\":77111}]');" +
    'NAV/ 1CCQ (NAV per Unit)';
  const points = parseVcbfNavSeries(htmlWithChart);
  assert.deepEqual(points, [
    { observedAt: '2026-12-06', unitPrice: 37417.75 },
    { observedAt: '2026-12-07', unitPrice: 37664.3 },
  ]);
  const series = async symbol => {
    assert.equal(symbol, 'VCBF-BCF');
    return points;
  };
  const quote = await vcbfNavQuote('VCBF-BCF', { now, series });
  assert.equal(quote.unitPrice, 37664.3);
  assert.equal(quote.observedAt, '2026-12-07');
  assert.match(quote.source, /^VCBF/);
  assert.deepEqual((await vcbfNavHistory('VCBF-BCF', 30, { now, series })).points, points);
  assert.throws(() => parseVcbfNavSeries(htmlWithChart.replace('NAV/ 1CCQ (NAV per Unit)', 'Benchmark')), { status: 502 });
});
