// node --test server/board.test.js
const test = require('node:test');
const assert = require('node:assert');
const { spawn } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');

const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'board-')), file = path.join(dir, 'd.json');
let proc, base;
const start = () => new Promise((ok) => {
  proc = spawn(process.execPath, [path.join(__dirname, 'board.js')], { env: { ...process.env, BOARD_PORT: 0, BOARD_FILE: file, BOARD_ADMIN_PW: 'adm-secret', BOARD_INSECURE: '1' }, stdio: ['ignore', 'pipe', 'inherit'] });
  proc.stdout.once('data', (d) => { base = 'http://127.0.0.1:' + String(d).match(/:(\d+) /)[1]; ok(); });
});
function user(ip) {
  let cookie = '';
  return async (p, form, headers) => {
    const r = await fetch(base + p, { method: form ? 'POST' : 'GET', redirect: 'manual', body: form ? new URLSearchParams(form) : undefined, headers: { cookie, 'x-forwarded-for': ip, ...headers } });
    const sc = r.headers.get('set-cookie'); if (sc) cookie = sc.split(';')[0];
    return { code: r.status, to: r.headers.get('location'), html: await r.text() };
  };
}
const ask = (o) => ({ name: '손님', pw: 'abcd', title: '질문 제목', body: '질문 내용', ...o });
test.before(start);
test.after(() => { proc.kill(); fs.rmSync(dir, { recursive: true }); });

test('문의, 답글, 고치기, 지우기', async () => {
  const a = user('1.1.1.1'), other = user('1.1.1.2'), admin = user('1.1.1.3');
  const url = (await a('/board/new', ask({ title: '<script>x</script>', body: 'https://ad.example/ <b>' }))).to;
  let h = (await other(url)).html;
  assert(h.includes('&lt;script&gt;') && !h.includes('<script>') && !h.includes('<a href="https://ad'));
  for (const act of ['edit', 'delete', 'reply', 'unreply']) assert.equal((await other(url + '/' + act, ask())).code, 403, act);
  assert.equal((await admin('/board/admin', { pw: 'no' })).code, 403);
  assert.equal((await admin('/board/admin', { pw: 'adm-secret' })).code, 303);
  assert((await other('/board')).html.includes('답변 대기'));
  await admin(url + '/reply', { body: '답입니다 https://1dollardesk.com/?a=1&b=2' });
  h = (await other(url)).html;
  assert(h.includes('<a href="https://1dollardesk.com/?a=1&amp;b=2">'));
  assert((await other('/board')).html.includes('답변 완료'));
  assert.equal((await a(url + '/reply', { body: '고마워요' })).code, 303);
  assert((await admin('/board?k=wait')).html.includes('답할 글 1'));
  assert.equal((await other(url + '/unlock', { pw: 'abcd', next: 'edit' })).to, url + '/edit');
  await other(url + '/edit', { title: '고친 제목', body: 'b' });
  assert((await a(url)).html.includes('고친 제목'));
  await other(url + '/delete', { x: 1 });
  assert.equal((await a(url)).code, 404);
});

test('비밀글은 본인과 운영자만', async () => {
  const a = user('2.1.1.1'), other = user('2.1.1.2'), admin = user('2.1.1.3');
  const url = (await a('/board/new', ask({ title: '숨긴제목', body: '숨긴내용', secret: '1' }))).to;
  for (const p of ['/board', url, url + '/edit', url + '/delete', url + '/mine']) { const h = (await other(p)).html; assert(!h.includes('숨긴제목') && !h.includes('숨긴내용'), p); }
  assert((await a(url)).html.includes('숨긴내용'));
  await admin('/board/admin', { pw: 'adm-secret' });
  assert((await admin(url)).html.includes('숨긴내용'));
  for (let i = 0; i < 10; i++) await other(url + '/unlock', { pw: 'bad' + i });
  assert((await other(url + '/unlock', { pw: 'abcd' })).html.includes('여러 번')); // 막힌 뒤에는 맞아도 안 됨
});

test('공지는 운영자만, 사칭과 자동 글과 연속 글 막기', async () => {
  const a = user('3.1.1.1'), admin = user('3.1.1.3');
  await admin('/board/admin', { pw: 'adm-secret' });
  const url = (await admin('/board/new', { title: '공지 하나', body: 'x' })).to;
  assert((await a(url)).html.includes('공지 하나'));
  assert.equal((await a(url + '/unlock', { pw: '' })).to, url);
  assert.equal((await a(url + '/delete', { x: 1 })).code, 403);
  for (const name of ['운영자', '1dollardesk.com']) assert.equal((await a('/board/new', ask({ name }))).code, 400);
  assert.equal((await a('/board/new', ask({ site: 'http://spam' }))).code, 400);
  assert.equal((await a('/board/new', ask(), { 'sec-fetch-site': 'cross-site' })).code, 403);
  const codes = []; for (let i = 0; i < 4; i++) codes.push((await a('/board/new', ask())).code);
  assert.deepEqual(codes, [303, 303, 303, 400]);
});

test('다시 시작해도 글이 남음', async () => {
  const n = JSON.parse(fs.readFileSync(file)).posts.length;
  assert(n > 0 && !fs.readFileSync(file, 'utf8').includes('abcd'));
  proc.kill(); await new Promise((r) => proc.once('exit', r)); await start();
  assert((await user('4.1.1.1')('/board')).html.includes('공지 하나'));
});

test('board-setup.sh 안의 서버가 board.js 와 같음', () => {
  const sh = fs.readFileSync(path.join(__dirname, '..', 'board-setup.sh'), 'utf8');
  assert.equal(sh.split("<<'BOARDJS'\n")[1].split('\nBOARDJS\n')[0] + '\n', fs.readFileSync(path.join(__dirname, 'board.js'), 'utf8'));
});
