import { createHmac, randomBytes } from 'node:crypto';
import bcrypt from 'bcryptjs';

const dummyHash = bcrypt.hashSync(randomBytes(32).toString('hex'), 12);

export function normalizedEmail(value) {
  if (typeof value !== 'string') return null;
  // Copied addresses can contain invisible formatting marks.
  const email = value.replace(/\p{Default_Ignorable_Code_Point}/gu, '').trim().toLowerCase();
  return email.length <= 320 && /^[\x21-\x7e]+$/.test(email) &&
    /^[^@]+@[^@]+\.[^@]+$/.test(email) ? email : null;
}

export function isPasswordInput(value) {
  return typeof value === 'string' && value.length > 0 &&
    Buffer.byteLength(value, 'utf8') <= 72;
}

export async function matchesPassword(password, user) {
  const hash = user?.passwordHash;
  const matches = await bcrypt.compare(password, hash || dummyHash);
  return Boolean(matches && hash && user.status === 'active');
}

export function digest(purpose, value) {
  return createHmac('sha256',process.env.JWT_SECRET)
    .update(purpose + ':' + value).digest('hex');
}
export function validPassword(value) {
  return isPasswordInput(value) && value.length >= 8;
}

// A single API process owns this short-lived throttle. SQL also rate limits
// password challenges across replicas and counts incorrect attempts.
export function throttle(limit, windowMs=60000){
  const clients=new Map();
  return (req,res,next)=>{
    const now=Date.now();
    if(clients.size>=5000) for(const [k,v] of clients) if(v.until<=now)clients.delete(k);
    const key=req.ip;
    let bucket=clients.get(key);
    if(!bucket || bucket.until<=now){
      if(!bucket && clients.size>=5000)return res.status(429).json({message:'Vui lòng thử lại sau.'});
      bucket={count:0,until:now+windowMs};clients.set(key,bucket);
    }
    if (++bucket.count > limit) {
      res.set('Retry-After', String(Math.ceil((bucket.until - now) / 1000)));
      return res.status(429).json({message:'Quá nhiều yêu cầu. Vui lòng thử lại sau.'});
    }
    next();
  };
}
