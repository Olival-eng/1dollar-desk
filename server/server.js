// WebRTC 시그널링 서버: ID 발급 + 메시지 중계 + 체험/라이선스 판정. (영상/입력 데이터는 거치지 않음)
const http = require('http');
const crypto = require('crypto');
const path = require('path');
const { WebSocketServer } = require('ws');
const { createStore, TRIAL_DAYS } = require('./license');
const { createNumbers } = require('./numbers');

const PORT = process.env.PORT || 8080;
const HOST = process.env.HOST || '0.0.0.0';
const DATA_FILE = process.env.DATA_FILE || path.join(process.env.STATE_DIRECTORY || __dirname, 'license-data.json');
const ADMIN_TOKEN = process.env.ADMIN_TOKEN || '';
const store = createStore(DATA_FILE);
const numbers = createNumbers(path.join(path.dirname(DATA_FILE), 'number-data.json'), path.join(path.dirname(DATA_FILE), 'number-mail.json'));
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
    send(404, { error: 'not found' });
  });
});

const wss = new WebSocketServer({ server, maxPayload: 64 * 1024 });

const licMsg = (lic) => ({ state: lic.state, daysLeft: lic.daysLeft, trialDays: TRIAL_DAYS, limited: !!lic.limited, until: lic.until || 0 });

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
      ws.lic = store.evaluate(ws.dev, msg.key, ws.ip);
      clients.set(id, ws);
      ws.send(JSON.stringify({ type: 'registered', id, lic: licMsg(ws.lic) }));
    } else if (msg.type === 'activate' && ws.id) {
      if (++ws.actFails > 8) return ws.send(JSON.stringify({ type: 'activated', ok: false, why: 'toomany' })); // 키 무작위 대입 방지
      const r = store.activate(ws.dev, msg.key);
      if (r.ok) { ws.actFails = 0; ws.lic = store.evaluate(ws.dev, r.key, ws.ip); }
      ws.send(JSON.stringify({ type: 'activated', ok: r.ok, why: r.why, key: r.key, lic: licMsg(ws.lic) }));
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
      // 체험이 끝나고 라이선스가 없는 PC는 '접속을 거는 것'만 막음 (접속을 받는 쪽은 막지 않음). 이미 연결된 세션에는 영향 없음
      if (msg.payload && msg.payload.k === 'req' && ws.lic && ws.lic.state === 'expired') {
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
  ws.lic = store.evaluate(ws.dev, ws.lic && ws.lic.key, ws.ip);
  if (old !== ws.lic.state && ws.readyState === 1) ws.send(JSON.stringify({ type: 'license', lic: licMsg(ws.lic) }));
}), 10 * 60 * 1000);

for (const sig of ['SIGTERM', 'SIGINT']) process.on(sig, () => { store.flush(); process.exit(0); });
server.listen(PORT, HOST, () => console.log(`[signaling] listening on ${HOST}:${PORT} (trial ${TRIAL_DAYS}d, admin api ${ADMIN_TOKEN ? 'on' : 'off'})`));
