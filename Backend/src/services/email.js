// Email Service (SRDS 3.3.3.4): sends password reset emails over SMTP / TLS.
// Configure SMTP_HOST, SMTP_PORT, SMTP_USER, SMTP_PASS and MAIL_FROM in .env (e.g. Gmail with an
// app password). Without SMTP_HOST the email is printed to the server console instead, so the
// flow still works in development.
const nodemailer = require('nodemailer');

let transport = null;

function getTransport() {
  if (!process.env.SMTP_HOST) return null;
  if (!transport) {
    const port = Number(process.env.SMTP_PORT || 587);
    transport = nodemailer.createTransport({
      host: process.env.SMTP_HOST,
      port,
      secure: port === 465, // 465 = TLS from the start; 587 = STARTTLS
      requireTLS: port !== 465,
      auth: process.env.SMTP_USER
        ? { user: process.env.SMTP_USER, pass: process.env.SMTP_PASS }
        : undefined,
    });
  }
  return transport;
}

/** Sends one email. Returns 'smtp' or 'console'. Throws if the SMTP server rejects it. */
async function sendMail({ to, subject, text, html }) {
  const t = getTransport();
  if (!t) {
    console.log(`\n[email] SMTP not configured, email to ${to}:\n  ${subject}\n  ${text.replace(/\n/g, '\n  ')}\n`);
    return 'console';
  }
  await t.sendMail({
    from: process.env.MAIL_FROM || process.env.SMTP_USER,
    to,
    subject,
    text,
    html,
  });
  return 'smtp';
}

function sendPasswordResetCode(to, code, minutes) {
  const text =
    `Your INFUZE password reset code is ${code}.\n\n` +
    `Enter it in the app within ${minutes} minutes to set a new password.\n` +
    `If you did not ask to reset your password, you can ignore this email; your password stays the same.`;
  const html = `
  <div style="font-family:Arial,Helvetica,sans-serif;max-width:480px;margin:auto;color:#0b1c30">
    <h2 style="margin:0 0 4px">Reset your INFUZE password</h2>
    <p style="color:#46464d">Enter this code in the app to set a new password:</p>
    <p style="font-size:32px;font-weight:800;letter-spacing:8px;background:#eff4ff;
              border-radius:12px;padding:16px;text-align:center;margin:16px 0">${code}</p>
    <p style="color:#46464d">The code expires in ${minutes} minutes.</p>
    <p style="color:#77767e;font-size:12px">If you did not ask to reset your password, ignore this
      email; your password stays the same.</p>
  </div>`;
  return sendMail({ to, subject: `${code} is your INFUZE reset code`, text, html });
}

module.exports = { sendMail, sendPasswordResetCode };
