// 체험(30일) + 라이선스 키 저장/판정. 데이터는 JSON 파일 하나 (작은 규모용)
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const DAY = 86400000;
const TRIAL_DAYS = Number(process.env.TRIAL_DAYS || 30);
const MAX_NEW_TRIALS_PER_IP = Number(process.env.MAX_NEW_TRIALS_PER_IP || 5); // 같은 IP에서 30일에 새로 시작할 수 있는 체험 수 (재설치/ID 위조 방지)
const LEGACY_GRACE_UNTIL = Date.parse(process.env.LEGACY_GRACE_UNTIL || '2027-01-15T00:00:00Z'); // 구버전 앱(기기 ID 없음) 임시 허용 기한

function createStore(file) {
  let data = { devices: {}, keys: {}, ips: {} };
  try { data = { ...data, ...JSON.parse(fs.readFileSync(file, 'utf8')) }; } catch {}
  let timer = null;
  const save = () => {
    if (timer) return;
    timer = setTimeout(() => {
      timer = null;
      try {
        fs.mkdirSync(path.dirname(file), { recursive: true });
        const tmp = file + '.tmp';
        fs.writeFileSync(tmp, JSON.stringify(data), { mode: 0o600 });
        fs.renameSync(tmp, file);
      } catch (e) { console.error('[license] save failed', e.message); }
    }, 300);
    if (timer.unref) timer.unref();
  };
  const flush = () => { if (timer) { clearTimeout(timer); timer = null; } try { fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file + '.tmp', JSON.stringify(data), { mode: 0o600 }); fs.renameSync(file + '.tmp', file); } catch {} };

  /** 같은 IP의 체험 시작 기록은 30일(체험 기간)이 지나면 지움. 서버가 켜질 때와 6시간마다 */
  const sweep = (now = Date.now()) => {
    let n = 0;
    for (const [ip, l] of Object.entries(data.ips)) { const keep = l.filter((t) => now - t < TRIAL_DAYS * DAY); if (keep.length === l.length && l.length) continue; n++; if (keep.length) data.ips[ip] = keep; else delete data.ips[ip]; }
    if (n) save();
  };
  sweep();
  setInterval(sweep, 6 * 3600000).unref();

  const newKey = () => {
    const A = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // 헷갈리는 글자(0,O,1,I) 제외
    let k;
    do {
      const b = crypto.randomBytes(16);
      const s = Array.from(b, (x) => A[x % A.length]).join('');
      k = '1DD-' + [0, 4, 8, 12].map((i) => s.slice(i, i + 4)).join('-');
    } while (data.keys[k]);
    return k;
  };
  const normKey = (k) => String(k || '').trim().toUpperCase();

  // 유효한 키인지 (폐기/만료 확인)
  const keyOk = (k, now) => {
    const r = data.keys[k];
    return !!r && !r.revoked && (!r.expires || r.expires > now);
  };

  /** 기기 상태 판정. 반환: { state: 'licensed'|'trial'|'expired'|'login', daysLeft, first(체험을 시작한 때) }
      login: 메일 로그인을 아는 앱(0.2.32부터)만 { on: 로그인했는지, first: 그 메일이 체험을 시작한 때 }. 없으면 예전처럼 처음 연결한 날부터 체험
      - 체험은 메일로 처음 로그인한 날부터. 메일 하나에 한 번, PC 한 대에 한 번 (둘 중 먼저 시작한 날)
      - 로그인하지 않은 새 PC는 'login': 접속을 받기만 하는 PC는 체험을 시작하지 않으므로 IP 제한도 차지하지 않음 */
  function evaluate(deviceId, keyRaw, ip, now = Date.now(), login = null) {
    if (!deviceId) { // 구버전 앱
      return now < LEGACY_GRACE_UNTIL ? { state: 'trial', daysLeft: Math.ceil((LEGACY_GRACE_UNTIL - now) / DAY), legacy: true } : { state: 'expired', daysLeft: 0, legacy: true };
    }
    const key = normKey(keyRaw);
    if (key && keyOk(key, now)) {
      const r = data.keys[key];
      if (r.devices.includes(deviceId)) return { state: 'licensed', daysLeft: null, key, until: r.expires || 0 };
      if (r.devices.length < r.max) { r.devices.push(deviceId); save(); return { state: 'licensed', daysLeft: null, key, until: r.expires || 0 }; }
    }
    // 이 기기가 어떤 키에 이미 묶여 있으면 (키 입력 없이도) 라이선스 유지
    for (const [k, r] of Object.entries(data.keys)) if (!r.revoked && keyOk(k, now) && r.devices.includes(deviceId)) return { state: 'licensed', daysLeft: null, key: k, until: r.expires || 0 };

    let d = data.devices[deviceId];
    if (login && !login.on && (!d || d.mail)) return { state: 'login', daysLeft: 0 }; // 예전 방식으로 이미 시작한 체험은 그대로 이어 감
    if (login && login.on && login.first && (!d || login.first < d.first)) { d = data.devices[deviceId] = { first: login.first, mail: !d || !!d.mail }; save(); }
    if (!d) {
      const list = (data.ips[ip] || []).filter((t) => now - t < TRIAL_DAYS * DAY);
      if (list.length >= MAX_NEW_TRIALS_PER_IP) { data.ips[ip] = list; return { state: 'expired', daysLeft: 0, limited: true }; }
      list.push(now); data.ips[ip] = list;
      d = data.devices[deviceId] = login ? { first: now, mail: true } : { first: now };
      save();
    }
    const left = d.first + TRIAL_DAYS * DAY - now;
    return left > 0 ? { state: 'trial', daysLeft: Math.ceil(left / DAY), first: d.first } : { state: 'expired', daysLeft: 0, first: d.first };
  }

  function activate(deviceId, keyRaw, now = Date.now()) {
    const key = normKey(keyRaw);
    if (!deviceId) return { ok: false, why: 'device' };
    const r = data.keys[key];
    if (!r) return { ok: false, why: 'invalid' };
    if (r.revoked) return { ok: false, why: 'revoked' };
    if (r.expires && r.expires <= now) return { ok: false, why: 'expired' };
    if (!r.devices.includes(deviceId)) {
      if (r.devices.length >= r.max) return { ok: false, why: 'full' };
      r.devices.push(deviceId); save();
    }
    return { ok: true, key };
  }

  // ----- 관리용 -----
  const issue = ({ max = 1, note = '', days = 0 } = {}) => {
    const k = newKey();
    data.keys[k] = { max: Math.min(Math.max(parseInt(max, 10) || 1, 1), 100), note: String(note).slice(0, 200), created: Date.now(), expires: days > 0 ? Date.now() + days * DAY : 0, devices: [], revoked: false };
    save(); return { key: k, ...data.keys[k] };
  };
  const revoke = (k) => { const r = data.keys[normKey(k)]; if (!r) return false; r.revoked = true; save(); return true; };
  const unbind = (k, deviceId) => { const r = data.keys[normKey(k)]; if (!r) return false; r.devices = deviceId ? r.devices.filter((d) => d !== deviceId) : []; save(); return true; };
  const list = () => Object.entries(data.keys).map(([k, r]) => ({ key: k, max: r.max, used: r.devices.length, note: r.note, revoked: r.revoked, created: new Date(r.created).toISOString(), expires: r.expires ? new Date(r.expires).toISOString() : null }));
  // 기간 연장: 아직 남아 있으면 그 뒤로 이어서, 이미 끝났으면 오늘부터 (월 결제=30일, 연 결제=365일)
  const extend = (k, days) => { const r = data.keys[normKey(k)]; if (!r || !(days > 0)) return null; const base = Math.max(Date.now(), r.expires || 0); r.expires = base + days * DAY; save(); return r.expires; };
  const resetTrial = (deviceId) => { delete data.devices[deviceId]; save(); return true; };
  const stats = () => ({ devices: Object.keys(data.devices).length, keys: Object.keys(data.keys).length });

  return { evaluate, activate, issue, extend, revoke, unbind, list, resetTrial, stats, sweep, flush, _data: data };
}

module.exports = { createStore, TRIAL_DAYS };
