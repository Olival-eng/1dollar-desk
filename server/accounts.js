// 메일 로그인 (앱 0.2.32): 메인 PC(접속을 거는 PC)가 메일 주소로 로그인함. 주소 하나 = 고객 하나
// - 주소의 주인인지는 메일로 보낸 6자리 번호로 확인. 로그인하면 그 기기가 주소에 묶이고, 앱을 다시 켜도 유지됨
// - 주소 하나에 PC 한 대(max). 새 PC에서 로그인하면 예전 PC는 풀림. 예전 PC가 저절로 자리를 되찾을 수는 없음
// - 결제(유료 기간)는 주소에 붙으므로 PC가 바뀌어도 그대로. 결제 전에 로그인해 두어도 됨 (그동안은 체험)
// - 보관함: PC 목록을 앱이 복구 비밀번호로 잠가서 맡김. 서버는 내용을 볼 수 없음
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { normMail } = require('./smtp');

const MIN = 60000, HOUR = 60 * MIN, DAY = 24 * HOUR;
const CODE_MS = 10 * MIN, MAX_TRY = 5; // 번호 하나의 유효 시간, 틀릴 수 있는 횟수
const MAIL_HOUR = 5, MAIL_DAY = 10, IP_DAY = 20, ALL_DAY = 400; // 번호를 보내는 횟수: 주소마다, IP마다, 전체 (메일을 마구 보내는 데 쓰이지 않게)
const MAX_PCS = 5; // 한 달 동안 한 주소로 로그인할 수 있는 서로 다른 PC 수 (max 가 더 크면 그만큼 늘어남)
const MAX_BOX = 60000, BOX_DAY = 200;

function createAccounts(file, boxDir, send) {
  let broken = false; // 깨진 파일을 빈 것으로 덮어써 결제 기록을 잃지 않게, 그대로 두고 이 기능만 멈춤
  let data = {}; // 주소 -> { at, trial(체험을 시작한 때), until, forever, max, note, devices: [], seen: { 기기: { t: 마지막 로그인, out: 스스로 로그아웃 } } }
  try { data = JSON.parse(fs.readFileSync(file, 'utf8')) || {}; } catch (e) { broken = e.code !== 'ENOENT'; if (broken) console.error('[accounts] 읽지 못함. 메일 로그인만 멈춤:', file, e.message); }
  const write = (f, o) => { fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f + '.tmp', JSON.stringify(o), { mode: 0o600 }); fs.renameSync(f + '.tmp', f); };
  const byDev = new Map(); // 기기 -> 주소
  const index = () => { byDev.clear(); for (const [m, a] of Object.entries(data)) for (const d of a.devices) byDev.set(d, m); };
  index();
  /** 바꾼 사본을 디스크에 쓴 다음에만 받아들임. 못 쓰면 false */
  const change = (fn) => {
    const next = structuredClone(data);
    fn(next);
    try { write(file, next); } catch (e) { console.error('[accounts] 저장하지 못함:', e.message); return false; }
    data = next; index();
    return true;
  };
  const has = (m) => Object.prototype.hasOwnProperty.call(data, m);
  const fresh = (now) => ({ at: now, trial: 0, until: 0, forever: false, max: 1, note: '', devices: [], seen: {} });

  const hits = new Map(); // 'kind who' -> 시각들
  const used = (k, ms, now) => { const l = (hits.get(k) || []).filter((t) => now - t < DAY); if (l.length) hits.set(k, l); else hits.delete(k); return l.filter((t) => now - t < ms).length; };
  const mark = (k, now) => hits.set(k, [...(hits.get(k) || []), now]);
  const codes = new Map(); // '주소 기기' -> { code, t, tries }. 번호를 요청한 PC에서만 쓸 수 있음
  setInterval(() => { const now = Date.now(); for (const k of [...hits.keys()]) used(k, DAY, now); for (const [k, c] of codes) if (now - c.t > CODE_MS) codes.delete(k); }, HOUR).unref();

  const okDev = (d) => typeof d === 'string' && /^[a-f0-9]{64}$/.test(d);
  async function request(raw, dev, ip, lang, now = Date.now()) {
    const m = normMail(raw);
    if (!m) return { ok: false, why: 'bad' };
    if (!send || broken) return { ok: false, why: 'off' };
    if (!okDev(dev)) return { ok: false, why: 'device' };
    if (used('m ' + m, MIN, now)) return { ok: false, why: 'soon' };
    if (used('m ' + m, HOUR, now) >= MAIL_HOUR || used('m ' + m, DAY, now) >= MAIL_DAY || used('i ' + ip, DAY, now) >= IP_DAY || used('all', DAY, now) >= ALL_DAY) return { ok: false, why: 'toomany' };
    for (const k of ['m ' + m, 'i ' + ip, 'all']) mark(k, now);
    const code = String(crypto.randomInt(1000000)).padStart(6, '0');
    try {
      await send(lang === 'en'
        ? { to: m, subject: `1DollarDesk login code ${code}`, text: `Your login code is ${code}\n\nEnter it in 1DollarDesk within 10 minutes.\n\nNever tell this code to anyone, even over the phone. If you did not ask for it, ignore this mail.\n` }
        : { to: m, subject: `1달러데스크 인증번호 ${code}`, text: `인증번호는 ${code} 입니다.\n\n10분 안에 1달러데스크 화면에 넣어 주세요.\n\n이 번호를 다른 사람에게 알려 주지 마세요. 전화나 문자로 물어보면 사기입니다. 직접 요청하지 않았다면 이 메일은 무시하세요.\n` });
    } catch (e) { console.error('[accounts] 메일을 보내지 못함:', e.message); return { ok: false, why: 'send' }; }
    codes.set(m + ' ' + dev, { code, t: now, tries: 0 });
    return { ok: true, mail: m };
  }
  /** 번호 확인. 맞으면 이 기기를 주소에 묶음. out: 풀린 기기들 */
  function login(raw, code, dev, now = Date.now()) {
    const m = normMail(raw), k = m + ' ' + dev, c = codes.get(k);
    if (broken) return { ok: false, why: 'off' };
    if (!c || now - c.t > CODE_MS) return { ok: false, why: 'late' };
    const given = Buffer.from(String(code)), want = Buffer.from(c.code);
    if (given.length !== want.length || !crypto.timingSafeEqual(given, want)) {
      if (++c.tries >= MAX_TRY) codes.delete(k);
      return { ok: false, why: codes.has(k) ? 'wrong' : 'late' };
    }
    const a = has(m) ? data[m] : fresh(now);
    const pcs = Object.entries(a.seen).filter(([d, s]) => d !== dev && now - s.t < 30 * DAY).length;
    if (pcs >= Math.max(MAX_PCS, a.max * 2)) return { ok: false, why: 'pcs' };
    const keep = a.devices.filter((d) => d !== dev), out = keep.splice(0, Math.max(0, keep.length - a.max + 1));
    const ok = change((n) => {
      for (const x of Object.values(n)) x.devices = x.devices.filter((d) => d !== dev); // 이 PC가 다른 주소로 로그인되어 있었으면 풂
      n[m] = { ...a, devices: [...keep, dev], seen: { ...Object.fromEntries(Object.entries(a.seen).filter(([, s]) => now - s.t < 365 * DAY)), [dev]: { t: now } } };
    });
    if (!ok) return { ok: false, why: 'off' };
    codes.delete(k);
    return { ok: true, mail: m, out };
  }
  const logout = (dev) => !broken && byDev.has(dev) && change((n) => { const a = n[byDev.get(dev)]; a.devices = a.devices.filter((d) => d !== dev); if (a.seen[dev]) a.seen[dev].out = true; });
  /** 이 기기의 상태. paid: 유료 기간 안. moved: 다른 PC에서 로그인해서 풀림 */
  function state(dev, now = Date.now()) {
    const m = byDev.get(dev);
    if (!m) return { mail: '', trial: 0, paid: false, until: 0, moved: Object.values(data).some((a) => a.seen[dev] && !a.seen[dev].out && now - a.seen[dev].t < 365 * DAY) };
    const a = data[m];
    return { mail: m, trial: a.trial, paid: a.forever || a.until > now, until: a.forever ? 0 : a.until, moved: false };
  }

  /** 이 메일의 체험 시작일 기억 (먼저 시작한 날) */
  const setTrial = (dev, first) => { const m = byDev.get(dev); if (!broken && m && first && (!data[m].trial || first < data[m].trial)) change((n) => { n[m].trial = first; }); };

  /* 보관함 */
  // PC마다 하나씩 따로 둠: 한 메일로 여러 대를 쓰는 요금제에서 서로 덮어쓰지 않게. '주소.json' 은 메일마다 하나이던 때의 것
  const LOOSE = 5; // 로그아웃된(바뀐) PC의 보관함은 새것부터 이만큼만 남김
  const boxHead = (m) => crypto.createHash('sha256').update(m).digest('hex');
  const boxFile = (m, dev) => path.join(boxDir, boxHead(m) + (dev ? '-' + dev : '') + '.json');
  const boxesOf = (m) => {
    let names; try { names = fs.readdirSync(boxDir); } catch { return []; }
    return names.filter((n) => n.startsWith(boxHead(m)) && n.endsWith('.json')).map((n) => {
      try { const b = JSON.parse(fs.readFileSync(path.join(boxDir, n), 'utf8')); return { file: path.join(boxDir, n), dev: n.slice(65, -5), at: b.at, box: b.box }; } catch { return null; }
    }).filter(Boolean).sort((a, b) => b.at - a.at);
  };
  /** 이 PC가 가져올 보관함. 한 대 요금제: 가장 새것. 여러 대: 이 PC의 것, 없으면 로그아웃된 PC의 것 중 가장 새것 (다른 PC가 쓰는 중인 것은 주지 않음) */
  function pick(dev) {
    const m = byDev.get(dev); if (!m) return null;
    const list = boxesOf(m).filter((b) => b.dev === dev || !data[m].devices.includes(b.dev));
    return (data[m].max > 1 && list.find((b) => b.dev === dev)) || list[0] || null;
  }
  function putBox(dev, box, now = Date.now()) {
    const m = byDev.get(dev);
    if (!m || typeof box !== 'string' || !box || box.length > MAX_BOX || !/^[A-Za-z0-9+/=.]+$/.test(box)) return { ok: false, why: 'bad' };
    if (used('b ' + dev, DAY, now) >= BOX_DAY) return { ok: false, why: 'toomany' };
    mark('b ' + dev, now);
    try { write(boxFile(m, dev), { at: now, box }); } catch (e) { console.error('[accounts] 보관함을 저장하지 못함:', e.message); return { ok: false, why: 'off' }; }
    for (const b of boxesOf(m).filter((x) => !data[m].devices.includes(x.dev)).slice(LOOSE)) fs.rmSync(b.file, { force: true });
    return { ok: true, at: now };
  }
  function getBox(dev) { const b = pick(dev); return b ? { ok: true, at: b.at, box: b.box } : { ok: false }; }
  const boxAt = (dev) => { const b = pick(dev); return b ? b.at : 0; };

  /* 관리용 */
  /** 결제 처리. days 0 = 기간 제한 없음. 남은 기간이 있으면 그 뒤로 이어 붙임 */
  function pay(raw, days, max, note, now = Date.now()) {
    const m = normMail(raw);
    if (broken || !m || !(days >= 0)) return null;
    const ok = change((n) => {
      const a = has(m) ? n[m] : (n[m] = fresh(now));
      a.trial = a.trial || now; // 결제 기간이 끝난 뒤에 체험이 새로 시작되지 않게
      if (days) a.until = Math.max(now, a.until) + days * DAY; else a.forever = true;
      if (max >= 1) a.max = Math.min(100, Math.floor(max));
      if (note) a.note = String(note).slice(0, 200);
    });
    return ok ? one(m) : null;
  }
  /** 결제 취소: 유료 기간만 끝냄 */
  const stop = (raw) => { const m = normMail(raw); return !broken && has(m) && change((n) => { n[m].until = 0; n[m].forever = false; }); };
  /** 로그인한 PC를 모두 풀고, 한 달 PC 수 제한도 처음으로 */
  const reset = (raw) => { const m = normMail(raw); return !broken && has(m) && change((n) => { n[m].devices = []; n[m].seen = {}; }); };
  /** 고객 정보 지우기 (보관함까지) */
  const remove = (raw) => { const m = normMail(raw); if (broken || !has(m)) return false; try { for (const n of fs.existsSync(boxDir) ? fs.readdirSync(boxDir) : []) if (n.startsWith(boxHead(m))) fs.rmSync(path.join(boxDir, n), { force: true }); } catch { return false; } return change((n) => { delete n[m]; }); };
  const devicesOf = (raw) => { const m = normMail(raw); return has(m) ? [...data[m].devices] : []; };
  const one = (m) => { const a = data[m]; return { mail: m, forever: a.forever, until: a.until ? new Date(a.until).toISOString() : null, paid: a.forever || a.until > Date.now(), max: a.max, pcs: a.devices.length, note: a.note }; };
  const list = () => Object.keys(data).map(one);
  return { on: () => !!send && !broken, request, login, logout, state, setTrial, putBox, getBox, boxAt, pay, stop, reset, remove, devicesOf, list };
}

module.exports = { createAccounts };
