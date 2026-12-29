// 메일 한 통 보내기 (SMTP, 처음부터 TLS로 연결하는 465 포트). 다른 패키지 없이 Node 만 씀
// 설정은 /etc/1dollar-desk.env 의 MAIL_USER, MAIL_PASS (sudo node admin.js mail-setup 이 넣어 줌). MAIL_HOST, MAIL_PORT, MAIL_FROM 은 필요할 때만
const tls = require('tls');

const HOSTS = { 'gmail.com': 'smtp.gmail.com', 'daum.net': 'smtp.daum.net', 'hanmail.net': 'smtp.daum.net', 'kakao.com': 'smtp.kakao.com', 'naver.com': 'smtp.naver.com' };
/** 메일 주소. 줄바꿈이나 꺾쇠가 들어가면 메일 머리글을 바꿀 수 있으므로 흔히 쓰는 글자만 받음. 틀리면 '' */
function normMail(raw) {
  const s = typeof raw === 'string' ? raw.trim().toLowerCase() : '';
  return s.length <= 100 && /^[a-z0-9_%+-]+(\.[a-z0-9_%+-]+)*@([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$/.test(s) ? s : '';
}
function mailConfig(env = process.env) {
  const user = String(env.MAIL_USER || '').trim(), pass = String(env.MAIL_PASS || ''), from = normMail(env.MAIL_FROM || user);
  const host = env.MAIL_HOST || HOSTS[user.split('@')[1]] || '';
  return user && pass && from && host ? { host, port: Number(env.MAIL_PORT) || 465, user, pass, from } : null;
}
const b64 = (s) => Buffer.from(s).toString('base64');
const word = (s) => `=?UTF-8?B?${b64(s)}?=`;

function sendMail(cfg, { to, subject, text }) {
  return new Promise((resolve, reject) => {
    if (!normMail(to)) return reject(new Error('bad address'));
    const id = cfg.from.split('@')[1];
    const data = [`From: ${word('1달러데스크')} <${cfg.from}>`, `To: <${to}>`, `Subject: ${word(subject)}`, `Date: ${new Date().toUTCString().replace('GMT', '+0000')}`,
      `Message-ID: <${require('crypto').randomBytes(16).toString('hex')}@${id}>`, 'MIME-Version: 1.0', 'Content-Type: text/plain; charset=utf-8', 'Content-Transfer-Encoding: base64', '',
      ...(b64(text).match(/.{1,76}/g) || []), '.'].join('\r\n');
    // [보낼 것, 기다리는 답]
    const steps = [[null, 220], [`EHLO ${id}`, 250], ['AUTH LOGIN', 334], [b64(cfg.user), 334], [b64(cfg.pass), 235], [`MAIL FROM:<${cfg.from}>`, 250], [`RCPT TO:<${to}>`, 250], ['DATA', 354], [data, 250]];
    let i = 0, buf = '', over = false;
    const sock = tls.connect({ host: cfg.host, port: cfg.port, servername: cfg.host });
    const timer = setTimeout(() => end(new Error('timeout')), 20000);
    const end = (e) => { if (over) return; over = true; clearTimeout(timer); if (e) { sock.destroy(); reject(e); } else { sock.end('QUIT\r\n'); resolve(); } };
    sock.setEncoding('utf8');
    sock.on('error', end);
    sock.on('close', () => end(new Error('connection closed')));
    sock.on('data', (c) => {
      buf += c;
      if (buf.length > 100000) return end(new Error('too long reply'));
      for (let n; !over && (n = buf.indexOf('\n')) >= 0;) {
        const line = buf.slice(0, n).trim(); buf = buf.slice(n + 1);
        if (!/^\d{3}( |$)/.test(line)) continue; // 여러 줄 답의 중간
        if (Number(line.slice(0, 3)) !== steps[i][1]) return end(new Error(line.slice(0, 200)));
        if (++i === steps.length) return end();
        sock.write(steps[i][0] + '\r\n');
      }
    });
  });
}

module.exports = { sendMail, mailConfig, normMail };
