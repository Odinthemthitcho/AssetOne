import test from 'node:test';
import assert from 'node:assert/strict';
import {randomBytes} from 'node:crypto';
import express from 'express';
import {portfolioRoutes,seal,unseal} from '../src/routes/portfolio.routes.js';
import {recoveryRoutes} from '../src/routes/recovery.routes.js';
import {digest,validPassword} from '../src/services/credentials.js';
import {createRecoveryMailer} from '../src/services/recovery-mailer.js';
import bcrypt from 'bcryptjs';
import nodemailer from 'nodemailer';

process.env.JWT_SECRET=randomBytes(32).toString('hex');
process.env.PORTFOLIO_KEY=randomBytes(32).toString('hex');
const doc={version:1,isDemo:false,balanceHidden:false,autoMarket:true,nextSequence:3,
  budgets:{'2026-12':9000000},history:[],dismissedReminders:[],positions:[],
  accounts:[{id:'account-1',primary:true,institution:'',type:'Tiền mặt',name:'Ví riêng'}],
  entries:[{id:'entry-2',type:'income',date:'2026-12-01T00:00:00.000',amount:5,cashDelta:5,accountId:'account-1',note:'',category:'Lương',title:'Lương'}]};

async function setup(t,router){
  const app=express();
  app.use(router);
  const server=await new Promise(resolve=>{const s=app.listen(0,'127.0.0.1',()=>resolve(s));});
  t.after(()=>new Promise(resolve=>server.close(resolve)));
  return async (path,body,user='A')=>{
    const response=await fetch('http://127.0.0.1:'+server.address().port+path,{
      method:body?'POST':'GET',body:body?JSON.stringify(body):undefined,headers:{'content-type':'application/json',user}});
    return {status:response.status,data:await response.json()};
  };
}

test('Backup encryption binds the user, revision and ciphertext',()=>{
  const a=seal('A',1,doc);
  assert.notEqual(a,seal('A',1,doc));
  assert.deepEqual(unseal('A',1,a),doc);
  assert.throws(()=>unseal('B',1,a));
  assert.throws(()=>unseal('A',2,a));
  const b=Buffer.from(a,'base64');b[29]^=1;
  assert.throws(()=>unseal('A',1,b.toString('base64')));
});
test('Portfolio endpoint enforces authentication without touching DB',async t=>{
  const call=await setup(t,portfolioRoutes());
  assert.equal((await call('/')).status,401);
  assert.equal((await call('/',{})).status,401);
});
test('HTTP backup preserves ledger fields, rejects conflicts and isolates users',async t=>{
  const map=new Map();
  const repo={read:user=>map.get(user),write(user,rev,payload){
    if((map.get(user)?.revision??0)!==rev)return;
    const r={revision:rev+1,savedAt:new Date().toISOString()};
    map.set(user,{...r,payload});return r;
  }};
  const call=await setup(t,portfolioRoutes(repo,(req,res,next)=>{req.auth={userId:req.headers.user};next();}));
  const save={revision:0,portfolio:doc};
  assert.equal((await call('/')).data.revision,0);
  assert.equal((await call('/',save)).data.revision,1);
  assert.equal((await call('/',save)).status,409);
  assert.equal((await call('/',undefined,'B')).data.revision,0);
  assert.deepEqual((await call('/')).data.portfolio,doc);
  assert.equal((await call('/',{...save,revision:1})).data.revision,2);
  assert.equal((await call('/',{...save,portfolio:{...doc,isDemo:true}})).status,400);
  assert.equal((await call('/',{...save,portfolio:{...doc,entries:[{amount:-1}]}})).status,400);
  assert.equal((await call('/',{...save,userId:'B'})).status,400);
});
test('Password limits are measured in UTF-8 bytes',()=>{
  assert(!validPassword('1234567'));
  assert(validPassword('a'.repeat(72)));
  assert(!validPassword('á'.repeat(37)));
});
test('Gmail recovery mail uses TLS and the registered recipient', async (t) => {
  const sender = 'assetone-sender@example.invalid';
  const recipient = 'assetone-user@example.invalid';
  assert.equal(createRecoveryMailer({ RESET_MAIL_GMAIL_USER: sender }), null);

  const deliveries = [];
  const create = t.mock.method(nodemailer, 'createTransport', () => ({
    async sendMail(message) { deliveries.push(message); },
  }));
  const deliver = createRecoveryMailer({
    RESET_MAIL_GMAIL_USER: sender,
    RESET_MAIL_GMAIL_APP_PASSWORD: 'abcd efgh ijkl mnop',
  });
  await deliver(recipient, '123456');
  const [options] = create.mock.calls[0].arguments;
  assert.equal(options.host, 'smtp.gmail.com');
  assert.equal(options.port, 465);
  assert.equal(options.secure, true);
  assert.deepEqual(options.auth, { user: sender, pass: 'abcdefghijklmnop' });
  assert.equal(deliveries.length, 1);
  assert.deepEqual(deliveries[0].envelope, { from: sender, to: [recipient] });
  assert.match(deliveries[0].text, /123456/);
});
test('Recovery returns no OTP and a one-use verification ticket',async t=>{
  let challenge,mail,saved;
  const repo={
    start(email,id,hash){challenge={id,hash};return email;},
    check(id,hash,ticket){if(challenge.id!==id||challenge.hash!==hash)return false;challenge={id,ticket};return true;},
    finish(id,ticket,hash){if(id!==challenge.id||challenge.ticket!==ticket)return false;saved=hash;challenge={};return true;}
  };
  const call=await setup(t,express.Router().use(express.json(),recoveryRoutes(repo,async(email,code)=>{mail={email,code};})));
  const start=await call('/request',{email:'TEST@example.com'});
  assert.deepEqual(Object.keys(start.data),['challengeId']);
  assert.equal(mail.email,'test@example.com');
  assert.equal(challenge.hash,digest(start.data.challengeId,mail.code));
  const verify={...start.data,code:mail.code};
  assert.equal((await call('/verify',{...verify,code:mail.code==='000000'?'111111':'000000'})).status,400);
  const result=await call('/verify',verify);
  assert.equal(result.status,200);
  assert.equal((await call('/verify',verify)).status,400);
  const confirm={...start.data,...result.data,password:'new-password32'};
  assert.equal((await call('/confirm',confirm)).status,200);
  assert(await bcrypt.compare(confirm.password,saved));
  assert.equal((await call('/confirm',confirm)).status,400);
});
