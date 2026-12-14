import {Router} from 'express';
import {randomUUID, randomInt, randomBytes} from 'node:crypto';
import bcrypt from 'bcryptjs';
import {getPool,sql} from '../config/database.js';
import {digest,normalizedEmail,throttle,validPassword} from '../services/credentials.js';
import {createRecoveryMailer} from '../services/recovery-mailer.js';

const uuid=/^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i;
const invalid=res=>res.status(400).json({message:'Mã không đúng hoặc đã hết hạn. Bạn có thể yêu cầu mã mới.'});

const database={
  async start(email,id,hash){
    const pool=await getPool();
    const r=await pool.request().input('email',sql.VarChar(320),email)
      .input('id',sql.UniqueIdentifier,id).input('hash',sql.Char(64),hash)
      .query(`MERGE assetone.password_challenge WITH (HOLDLOCK) AS t
        USING (SELECT user_id,email FROM assetone.app_user WHERE email=@email AND status='active') AS s
        ON t.user_id=s.user_id
        WHEN MATCHED AND t.sent_at <= DATEADD(second,-60,SYSUTCDATETIME()) THEN
          UPDATE SET challenge_id=@id,otp_hash=@hash,ticket_hash=NULL,attempts=0,
            sent_at=SYSUTCDATETIME(),expires_at=DATEADD(minute,10,SYSUTCDATETIME())
        WHEN NOT MATCHED THEN INSERT(user_id,challenge_id,otp_hash,sent_at,expires_at)
          VALUES(s.user_id,@id,@hash,SYSUTCDATETIME(),DATEADD(minute,10,SYSUTCDATETIME()))
        OUTPUT s.email AS email;`);
    return r.recordset[0]?.email;
  },
  async check(id,hash,ticket){
    const result=await (await getPool()).request().input('id',sql.UniqueIdentifier,id)
      .input('hash',sql.Char(64),hash).input('ticket',sql.Char(64),ticket)
      .query(`UPDATE assetone.password_challenge
        SET attempts=attempts+1,
          ticket_hash=CASE WHEN otp_hash=@hash THEN @ticket END,
          expires_at=CASE WHEN otp_hash=@hash THEN DATEADD(minute,5,SYSUTCDATETIME()) ELSE expires_at END,
          otp_hash=CASE WHEN otp_hash=@hash THEN NULL ELSE otp_hash END
        OUTPUT inserted.ticket_hash AS ticket
        WHERE challenge_id=@id AND otp_hash IS NOT NULL AND attempts<5 AND expires_at>SYSUTCDATETIME();`);
    return result.recordset[0]?.ticket===ticket;
  },
  async finish(id,ticket,passwordHash){
    const r=await (await getPool()).request().input('id',sql.UniqueIdentifier,id)
      .input('ticket',sql.Char(64),ticket).input('hash',sql.NVarChar(128),passwordHash)
      .query(`SET XACT_ABORT ON;
        BEGIN TRANSACTION;
        DECLARE @claimed TABLE (user_id uniqueidentifier);
        DECLARE @updated TABLE (user_id uniqueidentifier);
        DELETE FROM assetone.password_challenge OUTPUT deleted.user_id INTO @claimed
          WHERE challenge_id=@id AND ticket_hash=@ticket AND expires_at>SYSUTCDATETIME();
        UPDATE u SET password_hash=@hash,updated_at=SYSDATETIMEOFFSET()
          OUTPUT inserted.user_id INTO @updated
          FROM assetone.app_user u JOIN @claimed c ON c.user_id=u.user_id
          WHERE u.status='active';
        UPDATE s SET revoked_at=SYSDATETIMEOFFSET()
          FROM assetone.login_session s JOIN @updated u ON u.user_id=s.user_id
          WHERE s.revoked_at IS NULL;
        COMMIT TRANSACTION;
        SELECT user_id FROM @updated;`);
    return r.recordset.length===1;
  }
};

export function recoveryRoutes(repo=database,deliver=createRecoveryMailer()){
  const router=Router();
  router.use(throttle(20));
  router.post('/request',throttle(6),async(req,res)=>{
    const email=normalizedEmail(req.body?.email);
    if(!email)return invalid(res);
    if(!process.env.JWT_SECRET || !deliver){
      return res.status(503).json({
        code:'recovery_mail_not_configured',
        message:'Email khôi phục chưa được thiết lập trên máy chủ.',
      });
    }
    const challengeId=randomUUID();
    const code=String(randomInt(0,1000000)).padStart(6,'0');
    const send=await repo.start(email,challengeId,digest(challengeId,code));
    // Same public response regardless of membership. Never return the OTP.
    res.json({challengeId});
    if(send)try{await deliver(send,code);}catch{console.error('Password reset email delivery failed');}
  });
  router.post('/verify',async(req,res)=>{
    const {challengeId:id,code}=req.body??{};
    if(typeof id!=='string'||!uuid.test(id)||typeof code!=='string'||!/^\d{6}$/.test(code))return invalid(res);
    const ticket=randomBytes(32).toString('hex');
    if(!await repo.check(id,digest(id,code),digest('ticket',ticket)))return invalid(res);
    res.json({ticket});
  });
  router.post('/confirm',async(req,res)=>{
    const {challengeId:id,ticket,password}=req.body??{};
    if(typeof id!=='string'||!uuid.test(id)||typeof ticket!=='string'||!/^[a-f0-9]{64}$/.test(ticket))return invalid(res);
    if(!validPassword(password))return res.status(400).json({message:'Mật khẩu cần ít nhất 8 ký tự và tối đa 72 byte UTF-8.'});
    if(!await repo.finish(id,digest('ticket',ticket),await bcrypt.hash(password,12)))return invalid(res);
    res.json({success:true});
  });
  return router;
}
