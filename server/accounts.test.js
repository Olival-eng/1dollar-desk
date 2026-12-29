// 메일 로그인 테스트. 사용법: node accounts.test.js  (ws 와 openssl 이 있으면 진짜 서버와 가짜 메일 서버로도 확인)
const assert = require('assert'), fs = require('fs'), os = require('os'), path = require('path'), tls = require('tls');
const { execFileSync, spawn } = require('child_process');
const { createAccounts } = require('./accounts');
const { normMail, mailConfig } = require('./smtp');
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'acc-')), f = path.join(dir, 'a.json'), bd = path.join(dir, 'box');
const D = 86400000, [A, B, C] = ['a', 'b', 'c'].map((x) => x.repeat(64));
let last = null, fail = false;
const send = async (m) => { if (fail) throw new Error('x'); last = m; };
const codeOf = (m) => /\d{6}/.exec(m.subject)[0];
let s = createAccounts(f, bd, send), t = Date.now(), ip = 0;
const login = async (mail, dev) => { t += 3 * 3600000; const r = await s.request(mail, dev, '1.1.1.' + ip++, 'ko', t); assert(r.ok, r.why); return s.login(mail, codeOf(last), dev, t); };

(async () => {
  for (const x of ['a@b', 'a b@c.com', 'a@b.com\r\nBcc: x@y.com', '<a@b.com>', 'a@b..com', '', null, {}, 'a'.repeat(100) + '@b.com']) assert.strictEqual(normMail(x), '', String(x));
  assert.strictEqual(normMail(' Kim.A+1@Example.co.KR '), 'kim.a+1@example.co.kr');
  assert.strictEqual(mailConfig({ MAIL_USER: 'a@gmail.com', MAIL_PASS: 'x' }).host, 'smtp.gmail.com'); assert.strictEqual(mailConfig({}), null);

  // 로그인 -> 결제 -> 새 PC로 옮기기
  let r = await login('Kim@Ex.com', A);
  assert(r.ok && r.mail === 'kim@ex.com' && !r.out.length);
  assert.deepStrictEqual(s.state(A, t), { mail: 'kim@ex.com', trial: 0, paid: false, until: 0, moved: false });
  assert(s.pay('KIM@ex.com', 30, 0, '메모', t).max === 1);
  assert(s.state(A, t).paid && !s.state(A, t + 31 * D).paid);
  assert.strictEqual(s.pay('kim@ex.com', 365, 0, '', t) && s.state(A, t).until, t + 395 * D, '남은 기간 뒤로');
  s = createAccounts(f, bd, send); assert(s.state(A, t).paid, '서버를 다시 켜도 유지');
  r = await login('kim@ex.com', B);
  assert.deepStrictEqual(r.out, [A]);
  assert(s.state(B, t).paid && !s.state(A, t).paid && s.state(A, t).moved);
  r = await login('kim@ex.com', B); assert(r.ok && !r.out.length && !s.state(A, t).paid, '예전 PC는 저절로 돌아오지 않음');
  // PC 두 대 요금제
  s.pay('kim@ex.com', 30, 2, '', t); r = await login('kim@ex.com', A); assert(!r.out.length && s.state(A, t).paid && s.state(B, t).paid);
  r = await login('kim@ex.com', C); assert.deepStrictEqual(r.out, [B]);
  s.logout(C); assert(!s.state(C, t).mail && !s.state(C, t).moved);
  // 다른 주소로 로그인하면 앞의 주소에서는 풀림
  await login('lee@ex.com', A); assert.strictEqual(s.state(A, t).mail, 'lee@ex.com'); assert.strictEqual(s.devicesOf('kim@ex.com').length, 0);

  // 번호: 다른 PC, 틀림, 늦음, 다시 쓰기
  t += D; await s.request('x@ex.com', A, 'i', 'en', t); const code = codeOf(last), bad = code === '000000' ? '111111' : '000000';
  assert(/login code/.test(last.subject));
  assert.strictEqual(s.login('x@ex.com', code, B, t).why, 'late', '요청한 PC에서만');
  assert.strictEqual(s.login('x@ex.com', code, A, t + 11 * 60000).why, 'late');
  for (let i = 0; i < 4; i++) assert.strictEqual(s.login('x@ex.com', bad, A, t).why, 'wrong');
  assert.strictEqual(s.login('x@ex.com', bad, A, t).why, 'late'); assert.strictEqual(s.login('x@ex.com', code, A, t).why, 'late', '다섯 번 틀리면 끝');
  for (const v of [undefined, null, {}, '', 5]) assert(!s.login('x@ex.com', v, A, t).ok);
  // 보내는 횟수
  assert.strictEqual((await s.request('x@ex.com', A, 'i', 'ko', t + 1000)).why, 'soon');
  for (let i = 1; i < 5; i++) assert((await s.request('x@ex.com', A, 'i' + i, 'ko', t + i * 61000)).ok);
  assert.strictEqual((await s.request('x@ex.com', A, 'i9', 'ko', t + 6 * 61000)).why, 'toomany');
  for (let i = 0; i < 20; i++) assert((await s.request(`y${i}@ex.com`, A, 'same', 'ko', t)).ok);
  assert.strictEqual((await s.request('y99@ex.com', A, 'same', 'ko', t)).why, 'toomany');
  fail = true; assert.strictEqual((await s.request('z@ex.com', A, 'q', 'ko', t)).why, 'send'); fail = false;
  assert.strictEqual((await createAccounts(f, bd, null).request('z@ex.com', A, 'q', 'ko', t)).why, 'off');
  // 한 달 PC 수
  t += 40 * D; for (let i = 0; i < 5; i++) assert((await login('many@ex.com', String(i).repeat(64))).ok);
  assert.strictEqual((await login('many@ex.com', '9'.repeat(64))).why, 'pcs'); assert((await login('many@ex.com', '3'.repeat(64))).ok);
  s.reset('many@ex.com'); assert((await login('many@ex.com', '9'.repeat(64))).ok);

  // 보관함: 로그인한 PC만
  s.pay('kim@ex.com', 1, 1, '', t);
  await login('kim@ex.com', A);
  assert(s.putBox(A, 'AAAA', t).ok && !s.putBox(B, 'BBBB', t).ok && s.getBox(A).box === 'AAAA' && !s.getBox(B).ok);
  assert(!s.putBox(A, 'x'.repeat(60001), t).ok && !s.putBox(A, '<a>', t).ok);
  await login('kim@ex.com', B); assert.strictEqual(s.getBox(B).box, 'AAAA');
  await login('kim@ex.com', A); assert.strictEqual(s.getBox(A).box, 'AAAA'); // 한 대: 로그아웃된 PC의 것도 새것이면 가져옴
  await login('kim@ex.com', B); s.putBox(B, 'BBBB', t + 1); await login('kim@ex.com', A); assert.strictEqual(s.getBox(A).box, 'BBBB');
  { // 여러 대: 서로 덮어쓰지 않고, 쓰는 중인 PC의 것은 주지 않음
    const [P, Q, R] = ['d', 'e', 'f'].map((x) => x.repeat(64)), m = 'site@ex.com'; s.pay(m, 365, 2, '', t);
    await login(m, P); await login(m, Q); s.putBox(P, 'PPPP', t); assert(!s.getBox(Q).ok && !s.boxAt(Q)); s.putBox(Q, 'QQQQ', t + 1);
    assert(s.getBox(P).box === 'PPPP' && s.getBox(Q).box === 'QQQQ');
    assert.deepStrictEqual((await login(m, R)).out, [P]); assert.strictEqual(s.getBox(R).box, 'PPPP'); s.putBox(R, 'RRRR', t); assert.strictEqual(s.getBox(R).box, 'RRRR');
    s.remove(m);
    // 메일마다 하나이던 때의 보관함도 새 PC에서 가져옴
    await login('old1@ex.com', P); fs.writeFileSync(path.join(bd, require('crypto').createHash('sha256').update('old1@ex.com').digest('hex') + '.json'), JSON.stringify({ at: 5, box: 'OLD1' }));
    await login('old1@ex.com', Q); assert.strictEqual(s.getBox(Q).box, 'OLD1'); s.remove('old1@ex.com');
    await login('lots@ex.com', P); const all = [...'0123456789'].map((x) => (x + 'a').repeat(32)); for (const [i, d] of all.entries()) { s.reset('lots@ex.com'); await login('lots@ex.com', d); s.putBox(d, 'X', t + i); }
    assert.strictEqual(fs.readdirSync(bd).length - 2, 6, '로그아웃된 PC의 것은 5개까지'); s.remove('lots@ex.com');
  }
  await login('kim@ex.com', B); assert(s.stop('kim@ex.com') && !s.state(B, t).paid); assert(s.remove('kim@ex.com') && !fs.readdirSync(bd).length && !s.remove('kim@ex.com'));
  assert.strictEqual(s.pay('bad', 30), null); assert.strictEqual(s.pay('a@b.com', NaN), null); assert(s.pay('free@b.com', 0).forever);
  // 깨진 파일은 덮어쓰지 않음
  const ff = path.join(dir, 'broken.json'); fs.writeFileSync(ff, '{oops'); const e = console.error; console.error = () => {};
  const q = createAccounts(ff, bd, send); console.error = e; assert(!q.on() && q.pay('a@b.com', 30) === null && !q.logout(A) && fs.readFileSync(ff, 'utf8') === '{oops');
  console.log('ok 1 로그인, 결제, PC 교체, 횟수 제한, 보관함');

  // 체험: 메일로 처음 로그인한 날부터. 메일 하나에 한 번, PC 한 대에 한 번
  {
    const L = require('./license').createStore(path.join(dir, 'lic.json')), n = Date.now(), on = (first = 0) => ({ on: true, first }), off = { on: false, first: 0 };
    for (let i = 0; i < 9; i++) assert.strictEqual(L.evaluate('l' + i, '', 'ip', n, off).state, 'login'); // 로컬 PC는 몇 대든 체험 자리를 차지하지 않음
    const r1 = L.evaluate('m1', '', 'ip', n, on()); assert(r1.state === 'trial' && r1.daysLeft === 30 && r1.first === n);
    assert.strictEqual(L.evaluate('m1', '', 'ip', n, off).state, 'login', '로그아웃하면 다시 로그인해야 함');
    assert.strictEqual(L.evaluate('m1', '', 'ip', n + 10 * D, on()).daysLeft, 20, '같은 PC에서 새 메일');
    assert.strictEqual(L.evaluate('m2', '', 'ip', n + 10 * D, on(n)).daysLeft, 20, '같은 메일로 새 PC');
    assert.strictEqual(L.evaluate('m2', '', 'ip', n + 31 * D, on(n)).state, 'expired');
    assert.strictEqual(L.evaluate('old', '', 'ip', n).daysLeft, 30); assert.strictEqual(L.evaluate('old', '', 'ip', n + 5 * D, off).daysLeft, 25, '예전 방식 체험은 그대로'); assert.strictEqual(L.evaluate('old', '', 'ip', n + 5 * D, on()).daysLeft, 25);
    for (let i = 0; i < 3; i++) assert.strictEqual(L.evaluate('n' + i, '', 'ip', n, on()).state, 'trial'); assert(L.evaluate('n9', '', 'ip', n, on()).limited);
    L.sweep(n + 29 * D); assert(L._data.ips.ip); L.sweep(n + 41 * D); assert.deepStrictEqual(L._data.ips, {}, 'IP 기록은 30일 뒤 지움');
    await login('tr@ex.com', A); s.setTrial(A, n); s.setTrial(A, n + D); assert.strictEqual(s.state(A).trial, n);
    s.pay('paid@ex.com', 30, 0, '', n); await login('paid@ex.com', B); assert.strictEqual(s.state(B).trial, n);
  }
  /* 진짜 서버 + 가짜 메일 서버 */
  let WS; try { WS = require('ws'); } catch { console.log('ws 가 없어 서버 시험은 건너뜀'); process.exit(0); }
  execFileSync('openssl', ['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-keyout', path.join(dir, 'k.pem'), '-out', path.join(dir, 'c.pem'), '-days', '2', '-subj', '/CN=localhost', '-addext', 'subjectAltName=DNS:localhost'], { stdio: 'ignore' });
  const got = [];
  const smtp = tls.createServer({ key: fs.readFileSync(path.join(dir, 'k.pem')), cert: fs.readFileSync(path.join(dir, 'c.pem')) }, (c) => {
    let buf = '', data = false, auth = 0, mail = ''; const say = (x) => c.write(x + '\r\n'); say('220 hi'); c.on('error', () => {});
    c.on('data', (d) => { buf += d; for (let n; (n = buf.indexOf('\r\n')) >= 0;) { const l = buf.slice(0, n); buf = buf.slice(n + 2);
      if (data) { if (l === '.') { data = false; got.push(mail); say('250 ok'); } else mail += l + '\n'; }
      else if (/^EHLO/.test(l)) c.write('250-localhost\r\n250-SIZE 100\r\n250 AUTH LOGIN\r\n');
      else if (l === 'AUTH LOGIN') { auth = 1; say('334 VXNlcm5hbWU6'); }
      else if (auth === 1) { auth = 2; say('334 UGFzc3dvcmQ6'); }
      else if (auth === 2) { auth = 3; say(Buffer.from(l, 'base64').toString() === 'pw 1' ? '235 ok' : '535 no'); }
      else if (l === 'DATA') { data = true; say('354 go'); } else if (l === 'QUIT') c.end(); else say('250 ok'); } });
  });
  await new Promise((ok) => smtp.listen(0, ok));
  const PORT = String(20000 + Math.floor(Math.random() * 9000));
  const env = { ...process.env, PORT, HOST: '127.0.0.1', DATA_FILE: path.join(dir, 'srv', 'license-data.json'), ADMIN_TOKEN: 'tok', NODE_EXTRA_CA_CERTS: path.join(dir, 'c.pem'), MAIL_USER: 'boss@corp.kr', MAIL_PASS: 'pw 1', MAIL_HOST: 'localhost', MAIL_PORT: String(smtp.address().port) };
  const srv = spawn(process.execPath, [path.join(__dirname, 'server.js')], { env, stdio: ['ignore', 'pipe', 'inherit'] });
  await new Promise((ok) => srv.stdout.once('data', ok));
  const pc = (dev) => new Promise((ok) => { const w = new WS('ws://127.0.0.1:' + PORT), box = [], wait = [];
    w.on('message', (d) => { const m = JSON.parse(d); const i = wait.findIndex((x) => x.type === m.type); if (i >= 0) wait.splice(i, 1)[0].ok(m); else box.push(m); });
    const next = (type) => new Promise((res, rej) => { const i = box.findIndex((m) => m.type === type); if (i >= 0) return res(box.splice(i, 1)[0]); wait.push({ type, ok: res }); setTimeout(() => rej(new Error('no ' + type)), 5000).unref(); });
    w.on('open', async () => { w.send(JSON.stringify({ type: 'register', deviceId: dev, ml: true })); const reg = await next('registered'); ok({ w, next, reg, send: (o) => w.send(JSON.stringify(o)) }); }); });
  const admin = (...a) => execFileSync(process.execPath, [path.join(__dirname, 'admin.js'), ...a], { env, encoding: 'utf8' });
  const enter = async (p) => { p.send({ type: 'mail-code', mail: 'kim@ex.com' }); const x = await p.next('mail-code'); assert(x.ok, x.why);
    const m = got.at(-1), subj = Buffer.from(/Subject: =\?UTF-8\?B\?(.+)\?=/.exec(m)[1], 'base64').toString(), body = Buffer.from(m.split('\n\n')[1].replace(/\n/g, ''), 'base64').toString();
    const code = /\d{6}/.exec(subj)[0]; assert(body.includes(code) && /To: <kim@ex.com>/.test(m)); p.send({ type: 'mail-login', mail: 'kim@ex.com', code }); return p.next('mail-login'); };
  try {
    const a = await pc(A), a2 = await pc(A), b = await pc(B);
    assert(a.reg.lic.mailOn && a.reg.lic.state === 'login' && a.reg.lic.mail === '');
    assert((await enter(a)).ok); assert.deepStrictEqual((({ mail, state, daysLeft }) => [mail, state, daysLeft])((await a2.next('license')).lic), ['kim@ex.com', 'trial', 30]);
    assert(/PAID until .* 유료 PC 1\/1 카페/.test(admin('mail', 'Kim@ex.com', '30', '카페')));
    const l = (await a2.next('license')).lic; assert(l.state === 'licensed' && l.until > Date.now());
    a.send({ type: 'box-put', box: 'QUJD' }); assert((await a.next('box-put')).ok);
    b.send({ type: 'box-get' }); assert(!(await b.next('box-get')).ok);
    b.send({ type: 'mail-code', mail: 'kim@ex.com' }); assert.strictEqual((await b.next('mail-code')).why, 'soon');
    admin('mail-reset', 'kim@ex.com'); const z = (await a2.next('license')).lic; assert(z.state === 'login' && !z.moved);
    assert(/유료/.test(admin('mails')) && /못|없는/.test(admin('mail-stop', 'no@ex.com')) && /메일 주소를 확인/.test(admin('mail', 'bad', '30')));
    assert(/mail-remove/.test(admin()) && !/require/.test(admin()));
    console.log('ok 2 서버와 메일 발송, 관리 명령');
  } finally { srv.kill(); smtp.close(); }
  process.exit(0);
})().catch((e) => { console.error(e); process.exit(1); });
