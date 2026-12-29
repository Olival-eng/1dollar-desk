#!/usr/bin/env node
// 라이선스 관리 도구 (서버 안에서 실행). 사용법:
//   node admin.js month ["메모"]             월 결제 키 발급 (30일, 1대)
//   node admin.js year ["메모"]              연 결제 키 발급 (365일, 1대)
//   node admin.js extend 1DD-XXXX-... 30|365  기간 연장 (재결제)
//   node admin.js new [기기수=1] [일수=0(무기한)] ["메모"]  직접 지정
//   node admin.js list                      키 목록
//   node admin.js revoke 1DD-XXXX-...       키 폐기
//   node admin.js unbind 1DD-XXXX-... [기기ID]  기기 연결 해제(PC 교체)
//   node admin.js reset-trial 기기ID         체험 다시 시작 (테스트용)
//   node admin.js numbers                   등록 번호 목록 (마스터가 정한 숫자)
//   node admin.js free-number 숫자           등록 번호 비우기 (마스터 PC를 다시 설치해 번호를 못 쓸 때)
//   ---- 메일로 로그인하는 고객 (앱 0.2.32) ----
//   sudo node admin.js mail-setup             인증번호를 보낼 메일 설정 (처음 한 번)
//   node admin.js mail 주소 30|365 [PC수] ["메모"]  결제 처리. 남은 기간 뒤로 이어 붙임. 0 은 기간 제한 없음
//   node admin.js mails                      메일 고객 목록
//   node admin.js mail-stop 주소              결제 취소 (유료 기간 끝내기)
//   node admin.js mail-reset 주소             로그인한 PC 모두 풀기
//   node admin.js mail-remove 주소            고객 정보와 보관된 PC 목록 지우기
const http = require('http');
const fs = require('fs');
let token = process.env.ADMIN_TOKEN;
if (!token) { try { token = fs.readFileSync('/etc/1dollar-desk.env', 'utf8').match(/^ADMIN_TOKEN=(.+)$/m)[1].trim(); } catch {} }
if (!token) { console.error('ADMIN_TOKEN 을 찾을 수 없습니다. sudo 로 실행하세요: sudo node admin.js ...'); process.exit(1); }
const port = process.env.PORT || 8080;
function call(method, path, body) {
  return new Promise((resolve, reject) => {
    const data = body ? JSON.stringify(body) : '';
    const r = http.request({ host: '127.0.0.1', port, path, method, headers: { 'X-Admin-Token': token, 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(data) } }, (res) => {
      let b = ''; res.on('data', (c) => (b += c)); res.on('end', () => { try { resolve(JSON.parse(b)); } catch { resolve(b); } });
    });
    r.on('error', reject); r.end(data);
  });
}
const mailLine = (r) => console.log(r.mail, r.forever ? 'PAID forever 유료(무기한)' : r.paid ? `PAID until ${r.until.slice(0, 10)} 유료` : r.until ? `ENDED 끝남 ${r.until.slice(0, 10)}` : 'NOT PAID 결제 안 함', `PC ${r.pcs}/${r.max}`, r.note || '');
/** 메일 발송 설정: 시험 메일이 실제로 나간 뒤에만 저장하고 서버를 다시 켬 */
async function mailSetup() {
  const { sendMail, mailConfig, normMail } = require('./smtp');
  const ENVF = '/etc/1dollar-desk.env';
  const rl = require('readline').createInterface({ input: process.stdin, output: process.stdout });
  const lines = rl[Symbol.asyncIterator](), ask = async (q) => { rl.setPrompt(q); rl.prompt(); const r = await lines.next(); return r.done ? '' : r.value.trim(); }; // rl.prompt 로 써야 터미널에서 안내 글이 지워지지 않음
  try {
    const user = normMail(await ask('Email address / 메일 주소 (name@gmail.com): '));
    if (!user) return console.log('ERROR: bad email address. 메일 주소가 올바르지 않습니다. 다시 실행해 주세요.');
    let pass = await ask('App password / 앱 비밀번호: ');
    if (user.endsWith('@gmail.com')) pass = pass.replace(/\s/g, '');
    if (!/^[\x21-\x7e]+$/.test(pass)) return console.log('ERROR: bad password. 비밀번호가 올바르지 않습니다. 다시 실행해 주세요.');
    const set = { MAIL_USER: user, MAIL_PASS: pass };
    let cfg = mailConfig(set);
    if (!cfg) { set.MAIL_HOST = await ask('SMTP server / 메일 서버: '); cfg = mailConfig(set); }
    if (!cfg || !/^[A-Za-z0-9.-]+$/.test(cfg.host)) return console.log('ERROR: unknown SMTP server. 메일 서버를 알 수 없습니다.');
    console.log('Sending a test mail... 시험 메일을 보내는 중');
    try { await sendMail(cfg, { to: user, subject: '1달러데스크 시험 메일', text: '메일 발송 설정이 되었습니다.\n' }); } catch (e) { return console.log('ERROR: not sent, not saved. 보내지 못했습니다. 저장하지 않았습니다. 메일 서버의 답:', e.message); }
    const keep = fs.readFileSync(ENVF, 'utf8').split('\n').filter((l) => l && !/^MAIL_(USER|PASS|HOST|PORT|FROM)=/.test(l));
    fs.writeFileSync(ENVF + '.tmp', [...keep, ...Object.entries(set).map(([k, v]) => `${k}="${v.replace(/[\\"`$]/g, '\\$&')}"`), ''].join('\n'), { mode: 0o600 });
    fs.renameSync(ENVF + '.tmp', ENVF);
    require('child_process').execFileSync('systemctl', ['restart', '1dollar-signal'], { stdio: 'inherit' });
    console.log(`MAIL SETUP DONE: ${user} 로 시험 메일을 보냈습니다. 받은 메일함을 확인해 주세요.`);
  } finally { rl.close(); }
}
(async () => {
  const [cmd, a, b] = process.argv.slice(2);
  const show = (r) => console.log('새 키:', r.key, ' (기기', r.max, '대,', r.expires ? new Date(r.expires).toISOString().slice(0, 10) + ' 까지' : '무기한', ')');
  if (cmd === 'month') show(await call('POST', '/api/issue', { max: 1, days: 30, note: a || '' }));
  else if (cmd === 'year') show(await call('POST', '/api/issue', { max: 1, days: 365, note: a || '' }));
  else if (cmd === 'extend' && a && Number(b) > 0) console.log(await call('POST', '/api/extend', { key: a, days: Number(b) }));
  else if (cmd === 'new') show(await call('POST', '/api/issue', { max: Number(a) || 1, days: Number(b) || 0, note: process.argv[5] || '' }));
  else if (cmd === 'list') { const r = await call('GET', '/api/keys'); r.keys.forEach((k) => console.log(k.key, `${k.used}/${k.max}`, k.revoked ? '폐기' : '사용가능', k.expires ? k.expires.slice(0, 10) + '까지' : '무기한', k.note || '')); console.log('체험 기기', r.stats.devices, '대 / 키', r.stats.keys, '개'); }
  else if (cmd === 'revoke' && a) console.log(await call('POST', '/api/revoke', { key: a }));
  else if (cmd === 'unbind' && a) console.log(await call('POST', '/api/unbind', { key: a, device: b }));
  else if (cmd === 'reset-trial' && a) console.log(await call('POST', '/api/reset-trial', { device: a }));
  else if (cmd === 'numbers') (await call('GET', '/api/numbers')).numbers.forEach((n) => console.log(n.num, n.at.slice(0, 10), n.name, n.waiting ? `(받아 가기를 기다리는 PC ${n.waiting}대)` : ''));
  else if (cmd === 'free-number' && a) console.log(await call('POST', '/api/free-number', { num: a }));
  else if (cmd === 'mail-setup') await mailSetup();
  else if (cmd === 'mail' && a && /^\d+$/.test(b || '')) {
    const [max, note] = /^\d+$/.test(process.argv[5] || '') ? [Number(process.argv[5]), process.argv[6]] : [0, process.argv[5]];
    const r = await call('POST', '/api/mail-pay', { mail: a, days: Number(b), max, note });
    if (r.error) console.log('ERROR: bad email address. 메일 주소를 확인해 주세요:', a); else mailLine(r);
  } else if (cmd === 'mails') { const r = await call('GET', '/api/mails'); if (!r.on) console.log('Email login is OFF. 메일 로그인이 꺼져 있습니다. 먼저: sudo node admin.js mail-setup'); r.mails.forEach(mailLine); console.log('Customers 메일 고객', r.mails.length, '명'); }
  else if (['mail-stop', 'mail-reset', 'mail-remove'].includes(cmd) && a) console.log((await call('POST', '/api/' + cmd, { mail: a })).ok ? 'DONE 했습니다.' : 'ERROR: no such customer. 없는 메일 주소입니다: ' + a);
  else console.log(fs.readFileSync(__filename, 'utf8').split('\n').slice(1, 19).join('\n'));
})().catch((e) => { console.error('서버에 연결할 수 없습니다:', e.message); process.exit(1); });
