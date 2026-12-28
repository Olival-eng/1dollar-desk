// 등록 번호 (앱 0.2.29): 마스터가 정한 숫자 -> 마스터의 번호용 공개키. 숫자 하나에 주인은 하나뿐이고, 주인은 서명으로 증명함
// 서버는 숫자를 공개키로 바꿔 알려 주기만 함. 그 뒤의 등록(비밀번호 등)은 앱끼리 암호화해서 주고받으므로 서버가 볼 수 없음
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const HOUR = 3600000;
const MAX_MISS = 20; // 같은 IP에서 한 시간에 없는 번호를 찾아볼 수 있는 횟수 (마구 넣어 보기 방지)
const MAX_FIND = 200;
const MAX_NEW = 10; // 같은 IP에서 하루에 새로 정할 수 있는 번호 수 (비슷한 번호를 잔뜩 차지하는 것 방지)

const okNum = (n) => typeof n === 'string' && /^\d{6,12}$/.test(n);
const okName = (n) => typeof n === 'string' && n.length > 0 && n.length <= 30 && !/[\p{C}\p{Zl}\p{Zp}]/u.test(n);

function createNumbers(file) {
  let broken = false; // 깨진 파일을 빈 것으로 덮어쓰면 남이 번호를 차지할 수 있으므로 그대로 두고 이 기능만 멈춤
  let data = {}; // 숫자 -> { pub, name, at }
  try { data = JSON.parse(fs.readFileSync(file, 'utf8')) || {}; } catch (e) { broken = e.code !== 'ENOENT'; if (broken) console.error('[numbers] 읽지 못함. 등록 번호 기능만 멈춤:', file, e.message); }
  const save = () => {
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file + '.tmp', JSON.stringify(data), { mode: 0o600 });
    fs.renameSync(file + '.tmp', file);
  };
  const seen = new Map(); // 'kind ip' -> 시각들
  const used = (kind, ip, ms, now) => { const k = kind + ' ' + ip, l = (seen.get(k) || []).filter((t) => now - t < ms); if (l.length) seen.set(k, l); else seen.delete(k); return l.length; };
  const mark = (kind, ip, now) => { const k = kind + ' ' + ip; seen.set(k, [...(seen.get(k) || []), now]); };
  setInterval(() => { const now = Date.now(); for (const [k, l] of seen) if (now - l[l.length - 1] > 24 * HOUR) seen.delete(k); }, HOUR).unref();

  const signed = (pub, sig, ...parts) => {
    try {
      const der = Buffer.from(String(pub), 'base64');
      if (der.length !== 91 || typeof sig !== 'string' || sig.length > 200) return false;
      const k = crypto.createPublicKey({ key: der, format: 'der', type: 'spki' });
      return k.asymmetricKeyType === 'ec' && der.toString('base64') === pub && crypto.verify('sha256', Buffer.from(['1dollar-desk-number-v1', ...parts].join('\n')), k, Buffer.from(sig, 'base64'));
    } catch { return false; }
  };
  const numOf = (pub) => Object.keys(data).find((n) => data[n].pub === pub);

  /** 번호 정하기. id 는 지금 연결의 ID (서명을 다른 연결에서 다시 쓰지 못하게). 같은 키로 다른 번호를 정하면 예전 번호는 비워짐 */
  function claim(m, id, ip, now = Date.now()) {
    if (broken) return { ok: false, why: 'offline' };
    if (!okNum(m.num) || !okName(m.name) || !signed(m.pub, m.sig, 'claim', id, m.num, m.name)) return { ok: false, why: 'bad' };
    const cur = data[m.num];
    if (cur && cur.pub !== m.pub) return { ok: false, why: 'taken' };
    if (cur && cur.name === m.name) return { ok: true };
    if (!cur) {
      if (used('new', ip, 24 * HOUR, now) >= MAX_NEW) return { ok: false, why: 'toomany' };
      mark('new', ip, now);
      const old = numOf(m.pub); if (old) delete data[old];
    }
    data[m.num] = { pub: m.pub, name: m.name, at: cur ? cur.at : now };
    save();
    return { ok: true };
  }
  function free(m, id) {
    const cur = !broken && okNum(m.num) && data[m.num];
    if (!cur || cur.pub !== m.pub || !signed(m.pub, m.sig, 'free', id, m.num)) return false;
    delete data[m.num]; save();
    return true;
  }
  function find(num, ip, now = Date.now()) {
    if (broken) return { ok: false, why: 'toomany' };
    if (used('miss', ip, HOUR, now) >= MAX_MISS || used('find', ip, HOUR, now) >= MAX_FIND) return { ok: false, why: 'toomany' };
    mark('find', ip, now);
    const r = okNum(num) && data[num];
    if (!r) { mark('miss', ip, now); return { ok: false, why: 'none' }; }
    return { ok: true, pub: r.pub, name: r.name };
  }
  const list = () => Object.entries(data).map(([num, r]) => ({ num, name: r.name, at: new Date(r.at).toISOString() }));
  const remove = (num) => { if (broken || !okNum(num) || !data[num]) return false; delete data[num]; save(); return true; };
  return { claim, free, find, list, remove };
}

module.exports = { createNumbers };
