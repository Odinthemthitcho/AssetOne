import {readFileSync,writeFileSync,existsSync} from 'node:fs';
import {randomBytes} from 'node:crypto';
const file=new URL('../.env',import.meta.url);
const sample=new URL('../.env.example',import.meta.url);
let source=readFileSync(existsSync(file)?file:sample,'utf8');
for(const name of ['JWT_SECRET','PORTFOLIO_KEY','INTEGRATION_KEY']){
  const pattern=new RegExp('^\\s*'+name+'[ \\t]*=(.*)$','m');
  const match=source.match(pattern);
  if(match && match[1].trim())continue;
  const value=name+'='+randomBytes(32).toString('hex');
  source=match?source.replace(pattern,()=> '\n'+value):source+'\n'+value+'\n';
  console.log('Created',name);
}
writeFileSync(file,source,{mode:0o600});
