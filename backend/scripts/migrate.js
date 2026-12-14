import 'dotenv/config';
import {readFile} from 'node:fs/promises';
import {getPool} from '../src/config/database.js';
let pool;
try{
  pool=await getPool();
  for(const file of ['001_integrations.sql','002_portfolio.sql','003_account_deletion.sql']){
    const body=await readFile(new URL('../migrations/'+file,import.meta.url),'utf8');
    await pool.request().batch(body);
    console.log('OK',file);
  }
} catch(e){
  console.error('Migration failed. Check DB_NAME, permissions and the base schema.',e.code);
  process.exitCode=1;
}finally{await pool?.close();}
