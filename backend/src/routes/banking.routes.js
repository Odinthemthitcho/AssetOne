import { Router } from 'express';
import { randomBytes, createHash, createCipheriv, createDecipheriv } from 'node:crypto';
import { getPool, sql } from '../config/database.js';
import { requireAuth } from '../middleware/auth.middleware.js';
const router=Router();
const base='https://my.sepay.vn';
const hash=s=>createHash('sha256').update(s).digest('hex');
function config(){
 const {SEPAY_CLIENT_ID:id,SEPAY_CLIENT_SECRET:secret,SEPAY_REDIRECT_URI:redirect,INTEGRATION_KEY:key}=process.env;
 if(!id||!secret||!redirect||!/^https:\/\//.test(redirect)||!key||!/^[a-fA-F0-9]{64}$/.test(key)) throw Object.assign(new Error('Chưa cấu hình SePay OAuth và khóa mã hóa.'),{status:503});
 return {id,secret,redirect,key:Buffer.from(key,'hex')};
}
function seal(value,key){const iv=randomBytes(12),cipher=createCipheriv('aes-256-gcm',key,iv);const encrypted=Buffer.concat([cipher.update(value,'utf8'),cipher.final()]);return [iv,cipher.getAuthTag(),encrypted].map(b=>b.toString('base64')).join('.');}
function unseal(value,key){const [iv,tag,encrypted]=value.split('.').map(s=>Buffer.from(s,'base64'));const d=createDecipheriv('aes-256-gcm',key,iv);d.setAuthTag(tag);return Buffer.concat([d.update(encrypted),d.final()]).toString('utf8');}
const reqFor=async u=>(await getPool()).request().input('u',sql.UniqueIdentifier,u);
router.post('/connect',requireAuth,async(req,res,next)=>{try{
 const c=config(),state=randomBytes(32).toString('hex');
 await (await reqFor(req.auth.userId)).input('s',sql.Char(64),hash(state)).query(`MERGE assetone.bank_connection WITH (HOLDLOCK) AS t USING (SELECT @u AS user_id) s ON t.user_id=s.user_id WHEN MATCHED THEN UPDATE SET state_hash=@s,state_expires=DATEADD(minute,10,SYSUTCDATETIME()) WHEN NOT MATCHED THEN INSERT(user_id,state_hash,state_expires) VALUES(@u,@s,DATEADD(minute,10,SYSUTCDATETIME()));`);
 const url=new URL('/oauth/authorize',base); url.search=new URLSearchParams({response_type:'code',client_id:c.id,redirect_uri:c.redirect,scope:'bank-account:read',state}).toString();
 res.json({authorizationUrl:url.href});
}catch(e){next(e);}});
router.get('/callback',async(req,res)=>{try{
 const c=config(),{code,state}=req.query;
 if(typeof state!=='string'||!/^[a-f0-9]{64}$/.test(state)||typeof code!=='string'||code.length>4096||!code) return res.status(400).type('text/plain').send('Yêu cầu cấp quyền không hợp lệ. Quay lại AssetOne.');
 // Reserve the single-use state; retain a unique marker so unlink/reconnect wins races.
 const marker=hash(randomBytes(32).toString('hex'));
 const pool=await getPool(); const row=await pool.request().input('s',sql.Char(64),hash(state)).input('m',sql.Char(64),marker).query(`UPDATE assetone.bank_connection SET state_hash=@m,state_expires=NULL OUTPUT INSERTED.user_id WHERE state_hash=@s AND state_expires>SYSUTCDATETIME();`);
 if(!row.recordset.length)return res.status(400).type('text/plain').send('Phiên cấp quyền đã hết hạn hoặc đã sử dụng.');
 const response=await fetch(base+'/oauth/token',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded',Accept:'application/json'},body:new URLSearchParams({grant_type:'authorization_code',code,redirect_uri:c.redirect,client_id:c.id,client_secret:c.secret}),signal:AbortSignal.timeout(8000),redirect:'error'});
 if(!response.ok)throw new Error('Token exchange failed');const token=await response.json();const ttl=Number(token.expires_in);
 if(typeof token.access_token!=='string'||!token.access_token||!Number.isInteger(ttl)||ttl<=0||ttl>31536000)throw new Error('Invalid token response');
 const updated=await (await reqFor(row.recordset[0].user_id)).input('m',sql.Char(64),marker).input('t',sql.NVarChar(sql.MAX),seal(token.access_token,c.key)).input('ttl',sql.Int,ttl).query(`UPDATE assetone.bank_connection SET encrypted_token=@t,token_expires=DATEADD(second,@ttl,SYSUTCDATETIME()),state_hash=NULL,state_expires=NULL WHERE user_id=@u AND state_hash=@m;`);
 if(!updated.rowsAffected[0])throw new Error('Connection canceled');
 res.type('text/plain').send('Đã cấp quyền SePay. Quay lại AssetOne và bấm Làm mới.');
}catch{res.status(502).type('text/plain').send('Không thể hoàn tất cấp quyền. Quay lại AssetOne và thử lại.');}});
router.get('/accounts',requireAuth,async(req,res,next)=>{try{
 const c=config();const row=(await (await reqFor(req.auth.userId)).query('SELECT encrypted_token FROM assetone.bank_connection WHERE user_id=@u AND token_expires>SYSUTCDATETIME()')).recordset[0];
 if(!row?.encrypted_token)return res.json({connected:false,data:[]});
 const token=unseal(row.encrypted_token,c.key);const page=Math.max(1,Math.min(10000,Number(req.query.page)||1));
 if(!Number.isInteger(page))return res.status(400).json({message:'Trang không hợp lệ'});
 const r=await fetch(`${base}/api/v1/bank-accounts?page=${page}&limit=100`,{headers:{Authorization:`Bearer ${token}`,Accept:'application/json'},signal:AbortSignal.timeout(8000),redirect:'error'});
 if(r.status===401)return res.json({connected:false,data:[],message:'Cần cấp quyền lại.'});
 if(!r.ok)throw Object.assign(new Error('Không đọc được tài khoản từ SePay.'),{status:502});const j=await r.json();
 if(!Array.isArray(j.data))throw Object.assign(new Error('Phản hồi SePay không hợp lệ.'),{status:502});
 const data=j.data.map(a=>({id:String(a.id),bank:String(a.bank?.short_name??'Ngân hàng'),maskedAccount:'•••• '+String(a.account_number??'').slice(-4),active:a.active===true}));
 res.json({connected:true,data,page,lastPage:Number(j.meta?.pagination?.last_page??1),checkedAt:new Date().toISOString()});
}catch(e){next(e);}});
router.delete('/connection',requireAuth,async(req,res,next)=>{try{await (await reqFor(req.auth.userId)).query('DELETE FROM assetone.bank_connection WHERE user_id=@u');res.json({disconnected:true});}catch(e){next(e);}});
export default router;
