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
  else console.log(fs.readFileSync(__filename, 'utf8').split('\n').slice(1, 14).join('\n'));
})().catch((e) => { console.error('서버에 연결할 수 없습니다:', e.message); process.exit(1); });
