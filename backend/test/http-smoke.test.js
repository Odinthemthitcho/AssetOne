import test from 'node:test';
import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import {once} from 'node:events';
import {mkdtemp,copyFile,mkdir,readFile,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {execFileSync} from 'node:child_process';

// Test key provisioning against a disposable file, never the developer's .env.
test('Initial setup preserves all previously provisioned keys',async t=>{
  const root=await mkdtemp(join(tmpdir(),'assetone-keys-'));
  t.after(()=>rm(root,{recursive:true,force:true}));
  await mkdir(join(root,'scripts'));
  await copyFile(new URL('../.env.example',import.meta.url),join(root,'.env.example'));
  await copyFile(new URL('../scripts/keys.js',import.meta.url),join(root,'scripts/keys.mjs'));
  const gen=()=>execFileSync(process.execPath,['scripts/keys.mjs'],{cwd:root});
  gen();
  const first=await readFile(join(root,'.env'),'utf8');
  for(const name of ['JWT_SECRET','INTEGRATION_KEY','PORTFOLIO_KEY'])assert.match(first,new RegExp('^'+name+'=[0-9a-f]{64}$','m'));
  gen();
  assert.equal(await readFile(join(root,'.env'),'utf8'),first);
});
test('API starts on loopback and rejects anonymous asset access',{timeout:15000},async t=>{
  const child=spawn(process.execPath,['src/server.js'],{env:{...process.env,PORT:'0',HOST:'127.0.0.1',DOTENV_CONFIG_PATH:'nonexistent-test-env'},stdio:['ignore','pipe','pipe']});
  t.after(()=>{child.kill();});
  let text='';
  for await (const chunk of child.stdout){
    text+=chunk;
    const port=text.match(/AssetOne API running at port (\d+)/)?.[1];
    if(!port)continue;
    const base='http://127.0.0.1:'+port;
    const status=await fetch(base+'/api/health');
    assert.equal((await status.json()).status,'ok');
    for(const path of ['assets','portfolio','banking/accounts','market/stocks']){
      assert.equal((await fetch(base+'/api/'+path)).status,401);
    }
    const exit=once(child,'exit');
    child.kill();await exit;
    return;
  }
  assert.fail('Missing API startup message');
});
