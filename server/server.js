// WebRTC 시그널링 서버: ID 발급 + 메시지 중계 + 체험/라이선스 판정. (영상/입력 데이터는 거치지 않음)
const http = require('http');
const crypto = require('crypto');
const path = require('path');
const { WebSocketServer } = require('ws');
const { createStore, TRIAL_DAYS } = require('./license');
const { createNumbers } = require('./numbers');
const { createAccounts } = require('./accounts');
const { sendMail, mailConfig } = require('./smtp');

const PORT = process.env.PORT || 8080;
const HOST = process.env.HOST || '0.0.0.0';
const DATA_FILE = process.env.DATA_FILE || path.join(process.env.STATE_DIRECTORY || __dirname, 'license-data.json');
const ADMIN_TOKEN = process.env.ADMIN_TOKEN || '';
const store = createStore(DATA_FILE);
const numbers = createNumbers(path.join(path.dirname(DATA_FILE), 'number-data.json'), path.join(path.dirname(DATA_FILE), 'number-mail.json'));
const mailCfg = mailConfig(); // 메일 발송 설정이 없으면 메일 로그인만 꺼짐
const accounts = createAccounts(path.join(path.dirname(DATA_FILE), 'account-data.json'), path.join(path.dirname(DATA_FILE), 'account-box'), mailCfg && ((m) => sendMail(mailCfg, m)));
const masters = new Map(); // 번호용 공개키 -> 번호를 확인한 마스터의 연결

const clients = new Map(); // id -> ws
const newId = () => {
  let id;
  do { id = String(Math.floor(100000000 + Math.random() * 900000000)); } while (clients.has(id));
  return id;
};
const clientIp = (req) => {
  // Caddy 뒤(127.0.0.1)에서만 X-Forwarded-For 를 믿음
  const xf = String(req.headers['x-forwarded-for'] || '').split(',')[0].trim();
  const direct = req.socket.remoteAddress || '';
  return (direct === '127.0.0.1' || direct === '::1' || direct === '::ffff:127.0.0.1') && xf ? xf : direct;
};
const eq = (a, b) => { const x = Buffer.from(String(a)), y = Buffer.from(String(b)); return x.length === y.length && crypto.timingSafeEqual(x, y); };

/* ---------- 관리용 HTTP API (ADMIN_TOKEN 필요) ---------- */
const server = http.createServer((req, res) => {
  const send = (code, obj) => { res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8' }); res.end(JSON.stringify(obj)); };
  if (!req.url.startsWith('/api/')) { res.writeHead(426, { 'Content-Type': 'text/plain' }); return res.end('Upgrade Required'); }
  if (!ADMIN_TOKEN || !eq(req.headers['x-admin-token'] || '', ADMIN_TOKEN)) return send(403, { error: 'forbidden' });
  let body = '';
  req.on('data', (c) => { body += c; if (body.length > 10000) req.destroy(); });
  req.on('end', () => {
    let j = {}; try { j = body ? JSON.parse(body) : {}; } catch { return send(400, { error: 'bad json' }); }
    const u = req.url.split('?')[0];
    if (req.method === 'POST' && u === '/api/issue') return send(200, store.issue({ max: j.max, note: j.note, days: j.days }));
    if (req.method === 'GET' && u === '/api/keys') return send(200, { keys: store.list(), stats: store.stats() });
    if (req.method === 'POST' && u === '/api/extend') { const e = store.extend(j.key, Number(j.days)); return send(e ? 200 : 404, { ok: !!e, expires: e ? new Date(e).toISOString() : null }); }
    if (req.method === 'POST' && u === '/api/revoke') return send(200, { ok: store.revoke(j.key) });
    if (req.method === 'POST' && u === '/api/unbind') return send(200, { ok: store.unbind(j.key, j.device) });
    if (req.method === 'POST' && u === '/api/reset-trial') return send(200, { ok: store.resetTrial(String(j.device || '')) });
    if (req.method === 'GET' && u === '/api/numbers') return send(200, { numbers: numbers.list() });
    if (req.method === 'POST' && u === '/api/free-number') return send(200, { ok: numbers.remove(String(j.num || '')) });
    if (req.method === 'GET' && u === '/api/mails') return send(200, { on: accounts.on(), mails: accounts.list() });
    if (req.method === 'POST' && u === '/api/mail-pay') { const r = accounts.pay(j.mail, Number(j.days), Number(j.max) || 0, j.note); if (r) judgeAll(accounts.devicesOf(j.mail)); return send(r ? 200 : 400, r || { error: 'bad' }); }
    if (req.method === 'POST' && ['/api/mail-stop', '/api/mail-reset', '/api/mail-remove'].includes(u)) {
      const devs = accounts.devicesOf(j.mail), ok = accounts[u.slice(10)](j.mail);
      judgeAll(devs);
      return send(200, { ok });
    }
    send(404, { error: 'not found' });
  });
});

const wss = new WebSocketServer({ server, maxPayload: 64 * 1024 });

const licMsg = (lic) => ({ state: lic.state, daysLeft: lic.daysLeft, trialDays: TRIAL_DAYS, limited: !!lic.limited, until: lic.until || 0, mailOn: accounts.on(), mail: lic.mail || '', moved: !!lic.moved });
/** 이 기기의 상태: 메일로 로그인했고 결제했으면 유료, 아니면 전처럼 키와 체험으로 판정 */
function judge(ws, key) {
  const a = accounts.state(ws.dev);
  ws.lic = a.paid ? { state: 'licensed', daysLeft: null, until: a.until, key } : store.evaluate(ws.dev, key, ws.ip, Date.now(), ws.canLogin && accounts.on() ? { on: !!a.mail, first: a.trial } : null);
  if (a.mail && ws.lic.first) accounts.setTrial(ws.dev, ws.lic.first);
  ws.lic.mail = a.mail; ws.lic.moved = a.moved && ws.lic.state !== 'licensed';
}
/** 로그인, 결제, PC 교체로 상태가 바뀐 기기들의 모든 창에 바로 알림 */
function judgeAll(devs) {
  for (const ws of wss.clients) if (ws.id && ws.dev && devs.includes(ws.dev)) { judge(ws, ws.lic && ws.lic.key); if (ws.readyState === 1) ws.send(JSON.stringify({ type: 'license', lic: licMsg(ws.lic) })); }
}

wss.on('connection', (ws, req) => {
  ws.alive = true;
  ws.count = 0;
  ws.ip = clientIp(req);
  ws.actFails = 0;
  ws.on('pong', () => { ws.alive = true; });

  ws.on('message', (raw) => {
    if (++ws.count > 300) return ws.terminate(); // 초당 300개 초과 시 차단
    let msg;
    try { msg = JSON.parse(raw); } catch { return; }
    if (!msg || typeof msg !== 'object') return;

    if (msg.type === 'register' && !ws.id) {
      const id = /^\d{9}$/.test(msg.id || '') && !clients.has(msg.id) ? msg.id : newId();
      ws.id = id;
      ws.dev = /^[a-f0-9]{64}$/.test(msg.deviceId || '') ? msg.deviceId : '';
      ws.canLogin = msg.ml === true; // 메일 로그인을 아는 앱 (0.2.32부터)
      judge(ws, msg.key);
      clients.set(id, ws);
      ws.send(JSON.stringify({ type: 'registered', id, lic: licMsg(ws.lic) }));
    } else if (msg.type === 'activate' && ws.id) {
      if (++ws.actFails > 8) return ws.send(JSON.stringify({ type: 'activated', ok: false, why: 'toomany' })); // 키 무작위 대입 방지
      const r = store.activate(ws.dev, msg.key);
      if (r.ok) { ws.actFails = 0; judge(ws, r.key); }
      ws.send(JSON.stringify({ type: 'activated', ok: r.ok, why: r.why, key: r.key, lic: licMsg(ws.lic) }));
    } else if (msg.type === 'mail-code' && ws.id) {
      accounts.request(msg.mail, ws.dev, ws.ip, msg.lang).then((r) => { if (ws.readyState === 1) ws.send(JSON.stringify({ type: 'mail-code', ...r })); });
    } else if (msg.type === 'mail-login' && ws.id) {
      const r = accounts.login(msg.mail, msg.code, ws.dev);
      if (r.ok) judgeAll([ws.dev, ...r.out]);
      ws.send(JSON.stringify({ type: 'mail-login', ok: r.ok, why: r.why, mail: r.mail, box: r.ok ? accounts.boxAt(ws.dev) : 0 }));
    } else if (msg.type === 'mail-logout' && ws.id) {
      const ok = accounts.logout(ws.dev);
      if (ok) judgeAll([ws.dev]);
      ws.send(JSON.stringify({ type: 'mail-logout', ok }));
    } else if (msg.type === 'box-put' && ws.id) { // PC 목록 보관 (앱이 복구 비밀번호로 잠가서 보냄)
      ws.send(JSON.stringify({ type: 'box-put', ...accounts.putBox(ws.dev, msg.box) }));
    } else if (msg.type === 'box-get' && ws.id) {
      ws.send(JSON.stringify({ type: 'box-get', ...accounts.getBox(ws.dev) }));
    } else if (msg.type === 'num-claim' && ws.id) {
      const r = numbers.claim(msg, ws.id, ws.ip);
      if (r.ok) { if (masters.get(ws.master) === ws) masters.delete(ws.master); ws.master = msg.pub; masters.set(msg.pub, ws); }
      ws.send(JSON.stringify({ type: 'num-claimed', num: msg.num, ...r }));
    } else if (msg.type === 'num-free' && ws.id) {
      numbers.free(msg, ws.id);
    } else if (msg.type === 'num-put' && ws.id) { // 새 PC의 등록 정보 맡기 (내용은 잠겨 있음)
      const r = numbers.put(msg, ws.id, ws.ip);
      const m = r.ok && masters.get(msg.pub), online = !!m && m.readyState === 1;
      ws.send(JSON.stringify({ type: 'num-stored', num: msg.num, ...r, online }));
      if (online) m.send(JSON.stringify({ type: 'num-mail-new' }));
    } else if (msg.type === 'num-take' && ws.id) {
      const items = numbers.take(msg, ws.id);
      if (items) ws.send(JSON.stringify({ type: 'num-mail', items }));
    } else if (msg.type === 'num-done' && ws.id) {
      if (numbers.done(msg, ws.id)) ws.send(JSON.stringify({ type: 'num-done' }));
    } else if (msg.type === 'num-find' && ws.id) {
      ws.send(JSON.stringify({ type: 'num-found', num: msg.num, ...numbers.find(msg.num, ws.ip) }));
    } else if (msg.type === 'relay' && ws.id) {
      const target = clients.get(String(msg.to));
      if (!target || target.readyState !== 1) {
        return ws.send(JSON.stringify({ type: 'unreachable', to: msg.to }));
      }
      // 체험이 끝났거나 아직 로그인하지 않은 PC는 '접속을 거는 것'만 막음 (접속을 받는 쪽은 막지 않음). 이미 연결된 세션에는 영향 없음
      if (msg.payload && msg.payload.k === 'req' && ws.lic && ['expired', 'login'].includes(ws.lic.state)) {
        return ws.send(JSON.stringify({ type: 'blocked', to: msg.to, reason: 'viewer_expired' }));
      }
      target.send(JSON.stringify({ type: 'relay', from: ws.id, payload: msg.payload }));
    }
  });

  ws.on('close', () => {
    if (masters.get(ws.master) === ws) masters.delete(ws.master);
    if (ws.id && clients.get(ws.id) === ws) clients.delete(ws.id);
  });
});

setInterval(() => wss.clients.forEach((ws) => { ws.count = 0; }), 1000);
setInterval(() => {
  wss.clients.forEach((ws) => {
    if (!ws.alive) return ws.terminate();
    ws.alive = false;
    ws.ping();
  });
}, 30000);
// 연결 중에 체험이 끝난 PC도 다시 판정
setInterval(() => wss.clients.forEach((ws) => {
  if (!ws.id) return;
  const old = ws.lic && ws.lic.state;
  judge(ws, ws.lic && ws.lic.key);
  if (old !== ws.lic.state && ws.readyState === 1) ws.send(JSON.stringify({ type: 'license', lic: licMsg(ws.lic) }));
}), 10 * 60 * 1000);

for (const sig of ['SIGTERM', 'SIGINT']) process.on(sig, () => { store.flush(); process.exit(0); });
server.listen(PORT, HOST, () => console.log(`[signaling] listening on ${HOST}:${PORT} (trial ${TRIAL_DAYS}d, admin api ${ADMIN_TOKEN ? 'on' : 'off'})`));
