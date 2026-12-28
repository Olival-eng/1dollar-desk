// 등록 번호 (앱 0.2.29): 마스터가 정한 숫자 -> 마스터의 번호용 공개키. 숫자 하나에 주인은 하나뿐이고, 주인은 서명으로 증명함
// 서버는 숫자를 공개키로 바꿔 알려 주고, 새 PC의 등록 정보를 마스터가 받아 갈 때까지 맡아 둠 (앱 0.2.30, 마스터가 꺼져 있을 때)
// 등록 정보(비밀번호 등)는 새 PC가 마스터의 키로 잠가서 보내므로 서버는 내용을 볼 수 없음. 마스터가 받으면 지우고, 안 받아 가도 30일 뒤에 지움
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const HOUR = 3600000;
const MAX_MISS = 20; // 같은 IP에서 한 시간에 없는 번호를 찾아볼 수 있는 횟수 (마구 넣어 보기 방지)
const MAX_FIND = 200;
const MAX_NEW = 10; // 같은 IP에서 하루에 새로 정할 수 있는 번호 수 (비슷한 번호를 잔뜩 차지하는 것 방지)

const MAX_BOX = 2000; // 맡기는 정보 하나의 최대 글자 수
const MAX_MAIL = 200; // 번호 하나에 맡겨 둘 수 있는 PC 수
const MAX_MAIL_ALL = 5000;
const MAX_PUT = 60; // 같은 IP에서 하루에 맡길 수 있는 횟수
const MAIL_MS = 30 * 24 * HOUR;
const BATCH = 20;

const okNum = (n) => typeof n === 'string' && /^\d{6,12}$/.test(n);
const okName = (n) => typeof n === 'string' && n.length > 0 && n.length <= 30 && !/[\p{C}\p{Zl}\p{Zp}]/u.test(n);

function createNumbers(file, mailFile) {
  let broken = false; // 깨진 파일을 빈 것으로 덮어쓰면 남이 번호를 차지할 수 있으므로 그대로 두고 이 기능만 멈춤
  let data = {}; // 숫자 -> { pub, name, at }
  try { data = JSON.parse(fs.readFileSync(file, 'utf8')) || {}; } catch (e) { broken = e.code !== 'ENOENT'; if (broken) console.error('[numbers] 읽지 못함. 등록 번호 기능만 멈춤:', file, e.message); }
  const save = () => {
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file + '.tmp', JSON.stringify(data), { mode: 0o600 });
    fs.renameSync(file + '.tmp', file);
  };
  let mail = []; // { n, to(번호용 공개키), key(보낸 PC의 공개키), id, at, box, sig }. 깨지면 빈 것으로 시작 (새 PC가 다시 등록하면 됨)
  try { const j = JSON.parse(fs.readFileSync(mailFile, 'utf8')); if (Array.isArray(j)) mail = j; } catch (e) { if (e.code !== 'ENOENT') console.error('[numbers] 맡아 둔 등록 정보를 읽지 못함:', e.message); }
  const setMail = (list) => { // 디스크에 쓰지 못하면 false (서버는 계속 돌아감)
    if (list.length === mail.length && list.every((x, i) => x === mail[i])) return true;
    try {
      fs.mkdirSync(path.dirname(mailFile), { recursive: true });
      fs.writeFileSync(mailFile + '.tmp', JSON.stringify(list), { mode: 0o600 });
      fs.renameSync(mailFile + '.tmp', mailFile);
      mail = list;
      return true;
    } catch (e) { console.error('[numbers] 등록 정보를 저장하지 못함:', e.message); return false; }
  };
  const sweep = (now = Date.now()) => setMail(mail.filter((x) => now - x.at < MAIL_MS));
  sweep();
  const dropMail = (pub) => setMail(mail.filter((x) => x.to !== pub));
  const seen = new Map(); // 'kind ip' -> 시각들
  const used = (kind, ip, ms, now) => { const k = kind + ' ' + ip, l = (seen.get(k) || []).filter((t) => now - t < ms); if (l.length) seen.set(k, l); else seen.delete(k); return l.length; };
  const mark = (kind, ip, now) => { const k = kind + ' ' + ip; seen.set(k, [...(seen.get(k) || []), now]); };
  setInterval(() => { const now = Date.now(); for (const [k, l] of seen) if (now - l[l.length - 1] > 24 * HOUR) seen.delete(k); sweep(); }, HOUR).unref();

  const signed = (pub, sig, ...parts) => {
    try {
      const der = Buffer.from(String(pub), 'base64');
      if (der.length !== 91 || typeof sig !== 'string' || sig.length > 200) return false;
      const k = crypto.createPublicKey({ key: der, format: 'der', type: 'spki' });
      return k.asymmetricKeyType === 'ec' && der.toString('base64') === pub && crypto.verify('sha256', Buffer.from(['1dollar-desk-number-v1', ...parts].join('\n')), k, Buffer.from(sig, 'base64'));
    } catch { return false; }
  };
  const numOf = (pub) => Object.keys(data).find((n) => data[n].pub === pub);

  /** 마스터의 기기 키와 등록 정보를 잠글 키. 번호용 키로 서명되어 있어 서버가 바꿀 수 없음 */
  const okCard = (pub, c) => c && typeof c === 'object' && typeof c.mp === 'string' && c.mp.length <= 200 && typeof c.dh === 'string' && c.dh.length <= 100 && signed(pub, c.sig, 'card', c.mp, c.dh);
  /** 번호 정하기. id 는 지금 연결의 ID (서명을 다른 연결에서 다시 쓰지 못하게). 같은 키로 다른 번호를 정하면 예전 번호는 비워짐 */
  function claim(m, id, ip, now = Date.now()) {
    if (broken) return { ok: false, why: 'offline' };
    if (!okNum(m.num) || !okName(m.name) || !signed(m.pub, m.sig, 'claim', id, m.num, m.name)) return { ok: false, why: 'bad' };
    const cur = data[m.num];
    if (cur && cur.pub !== m.pub) return { ok: false, why: 'taken' };
    const card = okCard(m.pub, m.card) ? { mp: m.card.mp, dh: m.card.dh, sig: m.card.sig } : undefined;
    if (cur && cur.name === m.name && (cur.card && cur.card.sig) === (card && card.sig)) return { ok: true };
    if (!cur) {
      if (used('new', ip, 24 * HOUR, now) >= MAX_NEW) return { ok: false, why: 'toomany' };
      mark('new', ip, now);
      const old = numOf(m.pub); if (old) { delete data[old]; dropMail(m.pub); }
    }
    data[m.num] = { pub: m.pub, name: m.name, at: cur ? cur.at : now, card };
    save();
    return { ok: true };
  }
  function free(m, id) {
    const cur = !broken && okNum(m.num) && data[m.num];
    if (!cur || cur.pub !== m.pub || !signed(m.pub, m.sig, 'free', id, m.num)) return false;
    delete data[m.num]; save(); dropMail(m.pub);
    return true;
  }
  function find(num, ip, now = Date.now()) {
    if (broken) return { ok: false, why: 'toomany' };
    if (used('miss', ip, HOUR, now) >= MAX_MISS || used('find', ip, HOUR, now) >= MAX_FIND) return { ok: false, why: 'toomany' };
    mark('find', ip, now);
    const r = okNum(num) && data[num];
    if (!r) { mark('miss', ip, now); return { ok: false, why: 'none' }; }
    return { ok: true, pub: r.pub, name: r.name, ...(r.card ? { card: r.card } : {}) };
  }

  /** 새 PC가 등록 정보를 맡김. 같은 PC가 다시 맡기면 앞의 것을 바꿈 */
  function put(m, id, ip, now = Date.now()) {
    const cur = !broken && okNum(m.num) && data[m.num];
    if (!cur || cur.pub !== m.pub || !cur.card) return { ok: false, why: 'none' };
    if (typeof m.box !== 'string' || !m.box || m.box.length > MAX_BOX || !signed(m.key, m.sig, 'put', id, m.num, m.pub, m.box)) return { ok: false, why: 'bad' };
    if (used('put', ip, 24 * HOUR, now) >= MAX_PUT) return { ok: false, why: 'toomany' };
    const rest = mail.filter((x) => (x.to !== m.pub || x.key !== m.key) && now - x.at < MAIL_MS);
    if (rest.length >= MAX_MAIL_ALL || rest.filter((x) => x.to === m.pub).length >= MAX_MAIL) return { ok: false, why: 'full' };
    mark('put', ip, now);
    return { ok: setMail([...rest, { n: crypto.randomBytes(12).toString('hex'), to: m.pub, key: m.key, id, at: now, box: m.box, sig: m.sig }]) };
  }
  /** 마스터가 받아 감. 저장한 뒤 done 으로 알리면 지움. skip: 목록이 가득 차서 이번에는 받지 못한 것 */
  function take(m, id, now = Date.now()) {
    if (!signed(m.pub, m.sig, 'take', id)) return null;
    const skip = new Set(Array.isArray(m.skip) ? m.skip.slice(0, MAX_MAIL) : []);
    return mail.filter((x) => x.to === m.pub && now - x.at < MAIL_MS && !skip.has(x.n)).slice(0, BATCH).map(({ n, key, id: from, box, sig }) => ({ n, key, id: from, box, sig }));
  }
  function done(m, id) {
    if (!Array.isArray(m.ns) || m.ns.length > BATCH || !m.ns.every((n) => typeof n === 'string') || !signed(m.pub, m.sig, 'done', id, m.ns.join())) return false;
    return setMail(mail.filter((x) => x.to !== m.pub || !m.ns.includes(x.n)));
  }
  const list = () => Object.entries(data).map(([num, r]) => ({ num, name: r.name, at: new Date(r.at).toISOString(), waiting: mail.filter((x) => x.to === r.pub).length }));
  const remove = (num) => { if (broken || !okNum(num) || !data[num]) return false; const { pub } = data[num]; delete data[num]; save(); dropMail(pub); return true; };
  return { claim, free, find, put, take, done, sweep, list, remove };
}

module.exports = { createNumbers };
