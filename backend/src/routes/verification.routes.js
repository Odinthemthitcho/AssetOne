import {verifyMarketAsset} from '../services/market-verification.js';
import { Router } from 'express';
import { createHash } from 'node:crypto';
import { getPool, sql } from '../config/database.js';
import { requireAuth } from '../middleware/auth.middleware.js';
import { normalizeAsset, readEthBalance } from '../services/verification.js';
const router = Router();
router.use(requireAuth);
function fingerprint(asset) { return createHash('sha256').update(JSON.stringify(asset)).digest('hex'); }
router.post('/status', async (req,res,next) => {
 try {
  const asset = normalizeAsset(req.body); const key = fingerprint(asset);
  const pool = await getPool();
  const row = await pool.request().input('u',sql.UniqueIdentifier,req.auth.userId).input('k',sql.Char(64),key)
   .query('SELECT result FROM assetone.verification_record WHERE user_id=@u AND fingerprint=@k');
  res.json({data: row.recordset[0] ? JSON.parse(row.recordset[0].result) : null});
 } catch(e) { next(e); }
});
router.post('/check', async(req,res,next) => {
 try {
  const asset = normalizeAsset(req.body); const key = fingerprint(asset);
  const data = await verifyMarketAsset(asset);
  const pool=await getPool();
  await pool.request().input('u',sql.UniqueIdentifier,req.auth.userId).input('k',sql.Char(64),key).input('r',sql.NVarChar(sql.MAX),JSON.stringify(data)).query(`
   MERGE assetone.verification_record WITH (HOLDLOCK) AS t
   USING (SELECT @u AS user_id,@k AS fingerprint) AS s ON t.user_id=s.user_id AND t.fingerprint=s.fingerprint
   WHEN MATCHED THEN UPDATE SET result=@r,checked_at=SYSUTCDATETIME()
   WHEN NOT MATCHED THEN INSERT(user_id,fingerprint,result) VALUES(@u,@k,@r);`);
  res.json({data});
 } catch(e) { next(e); }
});
router.post('/evidence', async(req,res,next) => {
 try {
  const key=fingerprint(normalizeAsset(req.body));const digest=req.body.digest;
  if(typeof digest!=='string'||!/^[a-f0-9]{64}$/.test(digest))return res.status(400).json({message:'Mã băm chứng từ không hợp lệ.'});
  const pool=await getPool();await pool.request().input('u',sql.UniqueIdentifier,req.auth.userId).input('k',sql.Char(64),key).input('d',sql.Char(64),digest).query(`MERGE assetone.verification_evidence WITH (HOLDLOCK) AS t USING (SELECT @u AS user_id,@k AS fingerprint,@d AS digest) s ON t.user_id=s.user_id AND t.fingerprint=s.fingerprint AND t.digest=s.digest WHEN NOT MATCHED THEN INSERT(user_id,fingerprint,digest) VALUES(@u,@k,@d);`);
  res.json({status:'submitted_digest',message:'Đã ghi nhận mã băm tự nộp. Chưa xác minh tính xác thực của chứng từ.'});
 }catch(e){next(e);}
});
router.post('/evidence/list', async(req,res,next)=>{try{
 const key=fingerprint(normalizeAsset(req.body));const pool=await getPool();const r=await pool.request().input('u',sql.UniqueIdentifier,req.auth.userId).input('k',sql.Char(64),key).query('SELECT TOP (100) digest,submitted_at AS submittedAt FROM assetone.verification_evidence WHERE user_id=@u AND fingerprint=@k ORDER BY submitted_at DESC');res.json({data:r.recordset});
}catch(e){next(e);}});
router.post('/ethereum/balance',async(req,res,next)=>{try{res.json({data:await readEthBalance(req.body?.address)});}catch(e){next(e);}});
export default router;
