import {Router,json} from 'express';
import {createCipheriv,createDecipheriv,randomBytes} from 'node:crypto';
import {z} from 'zod';
import {getPool,sql} from '../config/database.js';
import {requireAuth} from '../middleware/auth.middleware.js';

const money=z.number().int().nonnegative().max(Number.MAX_SAFE_INTEGER);
const day=z.string().max(40).refine(s=>Number.isFinite(Date.parse(s)));
const text=z.string().max(4096);
const portfolio=z.object({
  version:z.literal(1),isDemo:z.literal(false),balanceHidden:z.boolean(),autoMarket:z.boolean().optional(),
  nextSequence:z.number().int().positive(),budgets:z.record(z.string().regex(/^\d{4}-(0[1-9]|1[0-2])$/),money).optional(),
  savingsGoals:z.record(z.string().regex(/^\d{4}-(0[1-9]|1[0-2])$/),money).optional(),
  accounts:z.array(z.object({id:z.string().regex(/^account-\d+$/),name:text,type:text,institution:text,primary:z.boolean()})),
  positions:z.array(z.object({id:z.string().regex(/^position-\d+$/),kind:text,name:text,symbol:text,quantity:text,
    cost:money,marketValue:money,acquiredAt:day,updatedAt:day,details:z.record(z.string(),text)})),
  entries:z.array(z.object({id:z.string().regex(/^entry-\d+$/),title:text,type:text,amount:money,date:day,cashDelta:z.number().int(),note:text})),
  history:z.array(z.object({date:day,assets:money,debts:money})),
  dismissedReminders:z.array(text)
}).strict();
const input=z.object({revision:z.number().int().min(0).max(2147483646),portfolio}).strict();

function key(){
  const raw=process.env.PORTFOLIO_KEY;
  if(!/^[a-f0-9]{64}$/i.test(raw??''))throw Object.assign(new Error('Chưa cấu hình khóa sao lưu trên máy chủ.'),{status:503});
  return Buffer.from(raw,'hex');
}
function aad(user,revision){return Buffer.from('portfolio:v1:'+user.toLowerCase()+':'+revision);}
export function seal(user,revision,document){
  const iv=randomBytes(12);
  const c=createCipheriv('aes-256-gcm',key(),iv);
  c.setAAD(aad(user,revision));
  const data=Buffer.concat([c.update(JSON.stringify(document),'utf8'),c.final()]);
  return Buffer.concat([iv,c.getAuthTag(),data]).toString('base64');
}
export function unseal(user,revision,payload){
  const b=Buffer.from(payload,'base64');
  const d=createDecipheriv('aes-256-gcm',key(),b.subarray(0,12));
  d.setAAD(aad(user,revision));d.setAuthTag(b.subarray(12,28));
  return JSON.parse(Buffer.concat([d.update(b.subarray(28)),d.final()]).toString('utf8'));
}
const request=async id=>(await getPool()).request().input('id',sql.UniqueIdentifier,id);
const storage={
  async read(user){
    const r=await (await request(user)).query('SELECT revision,payload,saved_at AS savedAt FROM assetone.portfolio_backup WHERE user_id=@id');
    return r.recordset[0];
  },
  async write(user,rev,payload){
    const r=await (await request(user)).input('revision',sql.Int,rev).input('payload',sql.NVarChar(sql.MAX),payload)
      .query(`MERGE assetone.portfolio_backup WITH (HOLDLOCK) AS t
        USING (SELECT @id AS user_id) AS s ON t.user_id=s.user_id
        WHEN MATCHED AND t.revision=@revision THEN UPDATE SET revision=t.revision+1,payload=@payload,saved_at=SYSUTCDATETIME()
        WHEN NOT MATCHED AND @revision=0 THEN INSERT(user_id,revision,payload) VALUES(@id,1,@payload)
        OUTPUT INSERTED.revision,INSERTED.saved_at AS savedAt;`);
    return r.recordset[0];
  }
};

export function portfolioRoutes(repo=storage,auth=requireAuth){
  const router=Router();
  router.use(auth,json({limit:'2mb'}));
  router.get('/',async(req,res)=>{
    const user=req.auth.userId;
    const r=await repo.read(user);
    if(!r)return res.json({revision:0});
    try{
      res.json({revision:r.revision,savedAt:r.savedAt,portfolio:unseal(user,r.revision,r.payload)});
    }catch{
      res.status(503).json({message:'Không mở được bản sao lưu. Hãy kiểm tra khóa mã hóa.'});
    }
  });
  router.post('/',async(req,res)=>{
    if(!input.safeParse(req.body).success)return res.status(400).json({message:'Dữ liệu sao lưu không đúng định dạng.'});
    const {revision,portfolio:doc}=req.body;
    const user=req.auth.userId;
    // Preserve nullable transaction fields, never store the validation projection.
    const r=await repo.write(user,revision,seal(user,revision+1,doc));
    if(!r)return res.status(409).json({message:'Bản trên máy chủ đã thay đổi. Tải lại trước khi tiếp tục.'});
    res.json(r);
  });
  return router;
}
