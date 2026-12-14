import nodemailer from 'nodemailer';
import { normalizedEmail } from './credentials.js';

const subject = 'Đặt lại mật khẩu AssetOne';

function messageText(code) {
  return `Mã xác nhận của bạn là ${code}. Mã có hiệu lực 10 phút. Nếu bạn không yêu cầu, hãy bỏ qua email này.`;
}

export function createGmailRecoveryTransport(user, appPassword) {
  return nodemailer.createTransport({
    host: 'smtp.gmail.com',
    port: 465,
    secure: true,
    auth: { user, pass: appPassword },
    connectionTimeout: 8000,
    greetingTimeout: 8000,
    socketTimeout: 15000,
    disableFileAccess: true,
    disableUrlAccess: true,
  });
}

export function createRecoveryMailer(env = process.env) {
  const {
    RESET_MAIL_GMAIL_USER: gmailUser,
    RESET_MAIL_GMAIL_APP_PASSWORD: gmailPassword,
    RESET_MAIL_URL: mailUrl,
    RESET_MAIL_KEY: mailKey,
    RESET_MAIL_FROM: mailFrom,
  } = env;

  if (gmailUser || gmailPassword) {
    const sender = normalizedEmail(gmailUser);
    const appPassword = gmailPassword?.replace(/\s/g, '');
    if (!sender || !appPassword) return null;

    const transport = createGmailRecoveryTransport(sender, appPassword);
    return async (recipient, code) => {
      await transport.sendMail({
        from: { name: 'AssetOne', address: sender },
        to: { address: recipient },
        envelope: { from: sender, to: [recipient] },
        subject,
        text: messageText(code),
      });
    };
  }

  if (!mailUrl || !mailKey || !mailFrom || !URL.canParse(mailUrl)) return null;
  const endpoint = new URL(mailUrl);
  if (endpoint.protocol !== 'https:' ||
      endpoint.username || endpoint.password) return null;

  return async (recipient, code) => {
    const response = await fetch(endpoint, {
      method: 'POST',
      redirect: 'error',
      signal: AbortSignal.timeout(8000),
      headers: { Authorization: 'Bearer ' + mailKey, 'Content-Type': 'application/json' },
      body: JSON.stringify({ from: mailFrom, to: [recipient], subject, text: messageText(code) }),
    });
    if (!response.ok) throw new Error('Mail delivery failed');
  };
}
