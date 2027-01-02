#!/bin/bash
# 1달러데스크 홈페이지에 게시판 붙이기 (서버에서 실행): sudo bash board-setup.sh
# 여러 번 실행해도 됨. 올라온 글과 운영자 비밀번호는 그대로 둠. 원격 접속 서버(1dollar-signal)는 건드리지 않음.
# 운영자 비밀번호 바꾸기: sudo BOARD_ADMIN_PW='새 비밀번호' bash board-setup.sh
# 아래 BOARDJS 묶음은 저장소의 server/board.js 와 같음
set -e
DEST="${DEST:-/usr/local/lib/1dollar-board}" # 서비스 전용 계정이 읽을 수 있는 곳이어야 함
SIGNAL_UNIT="${SIGNAL_UNIT:-/etc/systemd/system/1dollar-signal.service}"
ENVF="${ENVF:-/etc/1dollar-board.env}"
UNIT="${UNIT:-/etc/systemd/system/1dollar-board.service}"
ROOT="${SITE_ROOT:-/var/www/1dollardesk}"
CADDYFILE="${CADDYFILE:-/etc/caddy/Caddyfile}"
if [ ! -f "$ROOT/index.html" ] || [ ! -f "$CADDYFILE" ]; then echo "ERROR: 홈페이지가 이 서버에 없습니다 ($ROOT, $CADDYFILE). 아무것도 바꾸지 않았습니다."; exit 1; fi
if [ -L "$CADDYFILE" ]; then CADDYFILE=$(readlink -f "$CADDYFILE"); fi
case "$BOARD_ADMIN_PW" in *[!A-Za-z0-9._@%+=-]*) echo "ERROR: 운영자 비밀번호에는 영문, 숫자, . _ @ % + = - 만 쓸 수 있습니다."; exit 1;; esac
if [ -n "$BOARD_ADMIN_PW" ] && [ "${#BOARD_ADMIN_PW}" -lt 10 ]; then echo "ERROR: 운영자 비밀번호는 10자 이상이어야 합니다."; exit 1; fi

# 원격 접속 서버가 쓰는 node 를 그대로 씀. 개인 폴더에 있으면 서비스 계정이 못 읽으므로 복사해서 씀
install -d -m 755 "$DEST"
NODE="${NODE:-$(sed -n 's/^ExecStart=[-@:+!]*\([^ ]*node\)\( .*\)\{0,1\}$/\1/p' "$SIGNAL_UNIT" 2>/dev/null | head -1)}"
if [ ! -x "$NODE" ]; then NODE=$(command -v node || command -v nodejs || true); fi
if [ -z "$NODE" ]; then echo "ERROR: node not found. Nothing was changed on the homepage. (node 를 찾지 못했습니다)"; exit 1; fi
NODE=$(readlink -f "$NODE")
case "$NODE" in /home/*|/root/*) install -m 755 "$NODE" "$DEST/node"; NODE="$DEST/node";; esac
cat > "$DEST/board.js" <<'BOARDJS'
// 홈페이지 게시판 (공지 + 사용자 문의). 시그널링 서버와 따로 도는 작은 서버라, 다시 시작해도 원격 접속에 영향이 없음.
// 외부 모듈과 브라우저 스크립트를 쓰지 않음. 글은 JSON 파일 하나에 저장.
const http = require('http');
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

const PORT = process.env.BOARD_PORT || 18490;
const HOST = process.env.BOARD_HOST || '127.0.0.1';
const FILE = process.env.BOARD_FILE || path.join(process.env.STATE_DIRECTORY || __dirname, 'board-data.json');
const ADMIN_PW = process.env.BOARD_ADMIN_PW || '';
const COOKIE = process.env.BOARD_INSECURE ? 'bs' : '__Secure-bs'; // BOARD_INSECURE 는 http 로 시험할 때만
const PER_PAGE = 20, MAX_POSTS = 20000, MAX_REPLIES = 100, HOUR = 3600e3;
const LIM = { name: 20, title: 100, body: 5000, pw: 64 };

/* ---------- 저장 ---------- */
let db = { next: 1, posts: [] };
if (fs.existsSync(FILE)) db = JSON.parse(fs.readFileSync(FILE, 'utf8')); // 깨졌으면 덮어쓰지 않도록 여기서 멈춤
let backupDay = '';
function save() {
  const day = new Date().toISOString().slice(0, 10);
  if (day !== backupDay && fs.existsSync(FILE)) { fs.copyFileSync(FILE, FILE + '.bak'); backupDay = day; } // 하루 한 번, 바꾸기 전 것을 남김
  const tmp = FILE + '.tmp';
  fs.writeFileSync(tmp, JSON.stringify(db), { mode: 0o600 });
  fs.renameSync(tmp, FILE);
}
const find = (id) => db.posts.find((p) => p.id === id);

/* ---------- 비밀번호, 로그인 상태, 횟수 제한 ---------- */
const hashPw = (pw) => { const s = crypto.randomBytes(16); return s.toString('hex') + ':' + crypto.scryptSync(pw, s, 32).toString('hex'); };
const checkPw = (pw, h) => { const a = h.split(':'); return crypto.timingSafeEqual(crypto.scryptSync(pw, Buffer.from(a[0], 'hex'), 32), Buffer.from(a[1], 'hex')); };
const sha = (s) => crypto.createHash('sha256').update(String(s)).digest();
const isAdminPw = (pw) => !!ADMIN_PW && crypto.timingSafeEqual(sha(pw), sha(ADMIN_PW));

const sessions = new Map(); // 쿠키 값 -> { admin, posts(비밀번호를 맞힌 글 번호), until }
function grant(c, change) {
  if (!c.s) {
    if (sessions.size >= 5000) sessions.delete(sessions.keys().next().value);
    c.s = { admin: false, posts: new Set(), until: 0 };
  } else sessions.delete(c.sid);
  c.sid = crypto.randomBytes(24).toString('hex'); // 권한이 바뀔 때마다 새 값
  change(c.s);
  c.s.until = Date.now() + 12 * HOUR;
  sessions.set(c.sid, c.s);
  c.cookie = `${COOKIE}=${c.sid}; Path=/board; HttpOnly; SameSite=Strict; Max-Age=43200${process.env.BOARD_INSECURE ? '' : '; Secure'}`;
}
const hits = new Map(); // "종류:대상" -> { n, until }
function over(key, max, ms) {
  const h = hits.get(key);
  if (!h || h.until < Date.now()) { hits.set(key, { n: 1, until: Date.now() + ms }); return false; }
  return ++h.n > max;
}
setInterval(() => {
  const now = Date.now();
  hits.forEach((h, k) => { if (h.until < now) hits.delete(k); });
  sessions.forEach((s, k) => { if (s.until < now) sessions.delete(k); });
}, 60e3).unref();

/* ---------- 화면 ---------- */
const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const text = (s, link) => { // 주소 연결은 운영자 글에만 (광고 글 방지)
  const h = esc(s);
  return link ? h.replace(/https?:\/\/(?:(?!&(?:lt|gt|quot|#39);)[^\s])+/g, (u) => `<a href="${u}">${u}</a>`) : h;
};
const when = (t, full) => { const d = new Date(t + 9 * HOUR).toISOString(); return full ? d.slice(0, 16).replace('T', ' ') : d.slice(0, 10); }; // 한국 시간
const CSS = `*{box-sizing:border-box}body{margin:0;color:#151b26;background:#eceef2;font:16px/1.65 "Segoe UI","Malgun Gothic","Apple SD Gothic Neo",system-ui,sans-serif}
a{color:#3a4a63}.wrap{max-width:960px;margin:0 auto;padding:0 20px}header{display:flex;align-items:center;justify-content:space-between;gap:12px;padding:22px 0}
.logo{display:flex;align-items:center;gap:10px;font-weight:700;font-size:18px;color:#151b26;text-decoration:none}.logo svg{width:30px;height:30px}
h1{font-size:26px;margin:12px 0 4px;letter-spacing:-.4px;overflow-wrap:anywhere}.mute{color:#5f6b7d;font-size:14px}
.bar{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:12px;margin:18px 0 12px}
.tabs a{display:inline-block;padding:6px 14px;border-radius:6px;text-decoration:none}.tabs a.on{background:#1b2433;color:#fff}
.btn{display:inline-block;background:#f2b544;color:#141a24;font:inherit;font-weight:700;text-decoration:none;padding:9px 18px;border:0;border-radius:8px;cursor:pointer}.btn:hover{background:#f6d48a}
.btn.sub{background:#fff;border:1px solid #c3cad5;font-weight:400}.btn.red{background:#c43d38;color:#fff}
.box{background:#fff;border:1px solid #d3d8e0;border-radius:8px;margin:0 0 14px}.pad{padding:20px}
.row{display:flex;align-items:center;gap:12px;padding:13px 18px;border-top:1px solid #e6e9ee;color:#151b26;text-decoration:none}.row:first-child{border-top:0}.row:hover{background:#f6f7f9}
.row .t{flex:1;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}.row.n .t{font-weight:700}.row .who{max-width:130px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.tag{flex:none;font-size:12px;padding:2px 9px;border-radius:4px;background:#e3e7ee;color:#3a4a63}.tag.n{background:#1b2433;color:#f2b544}.tag.ok{background:#dcefe2;color:#1d6237}
.body{white-space:pre-wrap;overflow-wrap:anywhere}.reply{border-left:4px solid #c3cad5}.reply.a{border-left-color:#f2b544}
label{display:block;font-weight:700;margin:0 0 14px}label.c{font-weight:400}input[type=text],input[type=password],textarea{display:block;width:100%;font:inherit;padding:10px 12px;margin-top:4px;border:1px solid #c3cad5;border-radius:6px;background:#fff}textarea{min-height:200px}
.two{display:grid;grid-template-columns:1fr 1fr;gap:14px}.err{background:#fdeceb;border:1px solid #e9a9a6;border-radius:8px;padding:12px 16px;margin:0 0 14px}.hp{position:absolute;left:-9999px}
a:focus-visible,.btn:focus-visible,input:focus-visible,textarea:focus-visible{outline:3px solid #e0a12f;outline-offset:2px}
footer{margin:40px 0 28px;color:#5f6b7d;font-size:13px;text-align:center}
@media(max-width:600px){.row{flex-wrap:wrap;gap:4px 10px}.row .t{flex:1 1 70%;white-space:normal}.two{grid-template-columns:1fr;gap:0}}`;
const LOGO = '<svg viewBox="0 0 32 32" aria-hidden="true"><rect width="32" height="32" rx="6" fill="#1b2433"/><path d="M6 26V14h6v12zM13 26V7h7v19zM21 26V11h5v15z" fill="#e8ecf3"/><path d="M15 10h3v2h-3zM15 15h3v2h-3zM8 17h2v2H8zM22.5 14h2v2h-2z" fill="#f2b544"/></svg>';
function page(c, title, body, o) {
  o = o || {};
  const h = {
    'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff', 'X-Frame-Options': 'DENY', 'Referrer-Policy': 'no-referrer',
    'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'",
  };
  if (c.cookie) h['Set-Cookie'] = c.cookie;
  if (o.hide) h['X-Robots-Tag'] = 'noindex';
  c.res.writeHead(o.code || 200, h);
  c.res.end(`<!doctype html><html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${esc(title)} - 1달러데스크 게시판</title><style>${CSS}</style></head><body><div class="wrap">
<header><a class="logo" href="/">${LOGO}1달러데스크</a><span><a href="/board">게시판</a>${c.admin ? ' · <b>운영자</b> <form method="post" action="/board/logout" style="display:inline"><button class="btn sub">로그아웃</button></form>' : ''}</span></header>
${body}
<footer>© 1달러데스크${c.admin ? '' : ' · <a href="/board/admin">운영자</a>'}</footer></div></body></html>`);
}
const go = (c, to) => { const h = { Location: to, 'Cache-Control': 'no-store' }; if (c.cookie) h['Set-Cookie'] = c.cookie; c.res.writeHead(303, h); c.res.end(); };
const stop = (c, code, msg) => page(c, '알림', `<div class="box pad"><p>${esc(msg)}</p><a class="btn sub" href="/board">목록으로</a></div>`, { code, hide: true });
const errBox = (e) => (e ? `<div class="err" role="alert">${esc(e)}</div>` : '');

const owns = (c, p) => !!c.s && c.s.posts.has(p.id);
const canRead = (c, p) => !p.secret || c.admin || owns(c, p);
const answered = (p) => p.replies.some((r) => r.admin);

function list(c, q) {
  const kind = ['notice', 'ask', 'wait'].includes(q.get('k')) ? q.get('k') : '';
  const wait = (p) => p.kind === 'ask' && (!p.replies.length || !p.replies[p.replies.length - 1].admin); // 마지막 글이 운영자 답이 아니면 대기
  const all = db.posts.filter((p) => (kind === 'wait' ? wait(p) : !kind || p.kind === kind)).sort((a, b) => (b.kind === 'notice') - (a.kind === 'notice') || b.id - a.id);
  const pages = Math.max(1, Math.ceil(all.length / PER_PAGE)), n = Math.min(pages, Math.max(1, parseInt(q.get('p'), 10) || 1));
  const rows = all.slice((n - 1) * PER_PAGE, n * PER_PAGE).map((p) => `<a class="row ${p.kind === 'notice' ? 'n' : ''}" href="/board/${p.id}">${p.kind === 'notice' ? '<span class="tag n">공지</span>' : answered(p) ? '<span class="tag ok">답변 완료</span>' : '<span class="tag">답변 대기</span>'}<span class="t">${canRead(c, p) ? esc(p.title) : '비밀글이에요'}${p.secret ? ' <span class="tag">비밀</span>' : ''}</span><span class="mute who">${esc(p.name)}</span><span class="mute">${when(p.at)}</span></a>`).join('');
  const url = (k, pg) => '/board' + (k || pg > 1 ? '?' + [k && 'k=' + k, pg > 1 && 'p=' + pg].filter(Boolean).join('&amp;') : '');
  const tab = (k, name) => `<a href="${url(k, 1)}"${k === kind ? ' class="on" aria-current="page"' : ''}>${name}</a>`;
  page(c, '게시판', `<h1>게시판</h1><div class="mute">공지를 보고, 궁금한 점을 물어보세요.</div>
<div class="bar"><nav class="tabs">${tab('', '전체')}${tab('notice', '공지')}${tab('ask', '문의')}${c.admin ? tab('wait', '답할 글 ' + db.posts.filter(wait).length) : ''}</nav><a class="btn" href="/board/new">${c.admin ? '공지 쓰기' : '문의하기'}</a></div>
<div class="box">${rows || '<div class="pad mute">아직 글이 없어요.</div>'}</div>
${pages > 1 ? `<div class="bar"><span>${n > 1 ? `<a href="${url(kind, n - 1)}">이전</a>` : ''}</span><span class="mute">${n} / ${pages}</span><span>${n < pages ? `<a href="${url(kind, n + 1)}">다음</a>` : ''}</span></div>` : ''}`);
}

function form(c, v, err, edit) { // 새 글과 고치기가 같이 씀
  const notice = edit ? edit.kind === 'notice' : c.admin;
  page(c, edit ? '글 고치기' : notice ? '공지 쓰기' : '문의하기', `<h1>${edit ? '글 고치기' : notice ? '공지 쓰기' : '문의하기'}</h1>${errBox(err)}
<form class="box pad" method="post" action="${edit ? `/board/${edit.id}/edit` : '/board/new'}">
${notice || edit ? '' : `<div class="two"><label>이름<input type="text" name="name" required maxlength="${LIM.name}" value="${esc(v.name || '')}"></label><label>글 비밀번호 (4자 이상)<input type="password" name="pw" required minlength="4" maxlength="${LIM.pw}" autocomplete="new-password"></label></div>
<p class="mute" style="margin-top:0">글을 고치거나 지울 때, 비밀글을 다시 볼 때 필요해요. 잊으면 찾을 수 없어요.</p>
<div class="hp" aria-hidden="true"><label>비워 두세요<input type="text" name="site" tabindex="-1" autocomplete="off"></label></div>`}
<label>제목<input type="text" name="title" required maxlength="${LIM.title}" value="${esc(v.title || '')}"></label>
<label>내용<textarea name="body" required maxlength="${LIM.body}">
${esc(v.body || '')}</textarea></label>
${notice ? '' : `<label class="c"><input type="checkbox" name="secret" value="1"${v.secret ? ' checked' : ''}> 비밀글로 쓰기 (나와 운영자만 볼 수 있어요)</label>
<p class="mute">원격 접속 ID와 비밀번호, 라이선스 키, 전화번호는 적지 마세요.</p>`}
<button class="btn">${edit ? '저장' : '올리기'}</button> <a class="btn sub" href="/board${edit ? '/' + edit.id : ''}">취소</a></form>`, { code: err ? 400 : 200, hide: true });
}

const askPw = (c, p, next, err) => page(c, '비밀번호 확인', `<h1>비밀번호 확인</h1>${errBox(err)}<form class="box pad" method="post" action="/board/${p.id}/unlock"><p style="margin-top:0">글을 쓸 때 정한 비밀번호를 넣어 주세요.</p><input type="hidden" name="next" value="${next}"><label>글 비밀번호<input type="password" name="pw" required maxlength="${LIM.pw}" autocomplete="off" autofocus></label><button class="btn">확인</button> <a class="btn sub" href="/board">목록으로</a></form>`, { code: err ? 403 : 200, hide: true });

function view(c, p, err, draft) {
  if (!canRead(c, p)) return askPw(c, p, '');
  const mine = owns(c, p), notice = p.kind === 'notice';
  const replies = p.replies.map((r) => `<div class="box pad reply ${r.admin ? 'a' : ''}"><div class="mute"><b>${r.admin ? '운영자' : esc(p.name)}</b> · ${when(r.at, 1)}</div><div class="body">${text(r.body, r.admin)}</div>${c.admin ? `<form method="post" action="/board/${p.id}/unreply" style="margin-top:10px"><input type="hidden" name="r" value="${r.id}"><button class="btn sub">이 답글 지우기</button></form>` : ''}</div>`).join('');
  const canEdit = notice ? c.admin : !c.admin;
  page(c, p.title, `<h1>${esc(p.title)}</h1><div class="mute">${notice ? '<span class="tag n">공지</span> ' : ''}${p.secret ? '<span class="tag">비밀</span> ' : ''}${esc(p.name)} · ${when(p.at, 1)}${p.edited ? ' (고침)' : ''}</div>
<div class="box pad" style="margin-top:14px"><div class="body">${text(p.body, notice)}</div></div>${replies}${errBox(err)}
${!notice && (c.admin || mine) ? `<form class="box pad" method="post" action="/board/${p.id}/reply"><label>${c.admin ? '답글' : '이어서 쓰기'}<textarea name="body" required maxlength="${LIM.body}" style="min-height:110px">
${esc(draft || '')}</textarea></label><button class="btn">올리기</button></form>` : ''}
<div class="bar"><a class="btn sub" href="/board">목록으로</a><span>${!notice && !c.admin && !mine ? `<a class="btn sub" href="/board/${p.id}/mine">내 글이에요</a> ` : ''}${canEdit && (notice || mine) ? `<a class="btn sub" href="/board/${p.id}/edit">고치기</a> ` : ''}${c.admin || (!notice && mine) ? `<a class="btn sub" href="/board/${p.id}/delete">지우기</a>` : ''}</span></div>`, { code: err ? 400 : 200, hide: p.secret });
}

/* ---------- 요청 처리 ---------- */
const clean = (s, max, multi) => String(s || '').replace(/\r\n?/g, '\n').replace(multi ? /[\u0000-\u0009\u000b-\u001f\u007f\u202a-\u202e\u2066-\u2069]/g : /[\u0000-\u001f\u007f\u202a-\u202e\u2066-\u2069]/g, ' ').trim().slice(0, max);
const BUSY = '너무 자주 올렸어요. 잠시 뒤에 다시 해 주세요.';
const MANY = '비밀번호를 여러 번 틀렸어요. 10분 뒤에 다시 해 주세요.';
const tooMany = (c) => !c.admin && (over('gap:' + c.ip, 3, 60e3) || over('day:' + c.ip, 20, 24 * HOUR) || over('all', 500, 24 * HOUR));

function post(c, parts, f) {
  const p = parts[0] && /^\d+$/.test(parts[0]) ? find(Number(parts[0])) : null, act = parts[1];
  if (parts[0] === 'admin' && !act) {
    if (over('adm:' + c.ip, 8, 600e3)) return adminForm(c, MANY);
    if (!isAdminPw(f.get('pw') || '')) return adminForm(c, '비밀번호가 맞지 않아요.');
    hits.delete('adm:' + c.ip);
    grant(c, (s) => { s.admin = true; });
    return go(c, '/board');
  }
  if (parts[0] === 'logout' && !act) { sessions.delete(c.sid); c.cookie = `${COOKIE}=; Path=/board; Max-Age=0; HttpOnly; SameSite=Strict${process.env.BOARD_INSECURE ? '' : '; Secure'}`; return go(c, '/board'); }
  const title = clean(f.get('title'), LIM.title), body = clean(f.get('body'), LIM.body, true);
  if (parts[0] === 'new' && !act) {
    const v = { name: clean(f.get('name'), LIM.name), title, body, secret: !!f.get('secret') }, pw = String(f.get('pw') || '');
    if (!title || !body || (!c.admin && !v.name)) return form(c, v, '빈칸을 모두 채워 주세요.');
    if (!c.admin) {
      if (f.get('site')) return stop(c, 400, '글을 올리지 못했어요.'); // 사람에게는 안 보이는 칸을 채운 자동 글
      if (pw.length < 4 || pw.length > LIM.pw) return form(c, v, '글 비밀번호는 4자 이상이어야 해요.');
      if (/^(1달러\s*데스크|운영자|관리자|admin(istrator)?)$/i.test(v.name.replace(/\s+/g, ' '))) return form(c, v, '이 이름은 쓸 수 없어요. 다른 이름을 적어 주세요.');
    }
    if (tooMany(c)) return form(c, v, BUSY);
    if (db.posts.length >= MAX_POSTS) return form(c, v, '게시판이 가득 찼어요.');
    const n = { id: db.next++, kind: c.admin ? 'notice' : 'ask', name: c.admin ? '운영자' : v.name, title, body, secret: !c.admin && v.secret, pw: c.admin ? '' : hashPw(pw), at: Date.now(), replies: [] };
    db.posts.push(n); save();
    if (!c.admin) grant(c, (s) => { s.posts.add(n.id); });
    return go(c, '/board/' + n.id);
  }
  if (!p || parts.length > 2) return stop(c, 404, '없는 글이에요. 지워졌을 수 있어요.');
  if (act === 'unlock') {
    const next = ['edit', 'delete'].includes(f.get('next')) ? '/' + f.get('next') : '';
    if (p.kind === 'notice') return go(c, '/board/' + p.id);
    if (over('pw:' + c.ip, 10, 600e3) || over('post:' + p.id, 50, HOUR)) return askPw(c, p, next.slice(1), MANY);
    if (!checkPw(String(f.get('pw') || '').slice(0, LIM.pw), p.pw)) return askPw(c, p, next.slice(1), '비밀번호가 맞지 않아요.');
    grant(c, (s) => { s.posts.add(p.id); });
    return go(c, '/board/' + p.id + next);
  }
  const notice = p.kind === 'notice', mine = owns(c, p);
  if (act === 'edit' && (notice ? c.admin : mine)) {
    const secret = !notice && !!f.get('secret');
    if (!title || !body) return form(c, { title, body, secret }, '빈칸을 모두 채워 주세요.', p);
    Object.assign(p, { title, body, secret, edited: Date.now() }); save();
    return go(c, '/board/' + p.id);
  }
  if (act === 'delete' && (c.admin || (!notice && mine))) { db.posts.splice(db.posts.indexOf(p), 1); save(); return go(c, '/board'); }
  if (act === 'reply' && !notice && (c.admin || mine)) {
    if (!body) return view(c, p, '내용을 적어 주세요.');
    if (p.replies.length >= MAX_REPLIES) return view(c, p, '답글이 너무 많아요. 새 글로 올려 주세요.', body);
    if (tooMany(c)) return view(c, p, BUSY, body);
    p.replies.push({ id: crypto.randomBytes(6).toString('hex'), admin: c.admin, body, at: Date.now() }); save();
    return go(c, '/board/' + p.id);
  }
  if (act === 'unreply' && c.admin) { p.replies = p.replies.filter((r) => r.id !== f.get('r')); save(); return go(c, '/board/' + p.id); }
  stop(c, 403, '이 글을 바꿀 수 없어요. 비밀번호를 다시 확인해 주세요.');
}
const adminForm = (c, err) => page(c, '운영자', `<h1>운영자 로그인</h1>${errBox(err)}<form class="box pad" method="post" action="/board/admin"><label>운영자 비밀번호<input type="password" name="pw" required autocomplete="current-password" autofocus></label><button class="btn">로그인</button></form>`, { code: err ? 403 : 200, hide: true });

function get(c, parts, q) {
  if (!parts.length) return list(c, q);
  if (parts.length === 1 && parts[0] === 'new') return form(c, {});
  if (parts.length === 1 && parts[0] === 'admin') return c.admin ? go(c, '/board') : adminForm(c);
  const p = /^\d+$/.test(parts[0]) ? find(Number(parts[0])) : null, act = parts[1];
  if (!p || parts.length > 2) return stop(c, 404, '없는 글이에요. 지워졌을 수 있어요.');
  if (!act) return view(c, p);
  const notice = p.kind === 'notice', mine = owns(c, p);
  if (act === 'mine' && !notice) return mine ? go(c, '/board/' + p.id) : askPw(c, p, '');
  if (act === 'edit' && (notice ? c.admin : !c.admin)) return notice || mine ? form(c, p, '', p) : askPw(c, p, 'edit');
  if (act === 'delete' && (c.admin || !notice)) {
    if (!c.admin && !mine) return askPw(c, p, 'delete');
    return page(c, '글 지우기', `<h1>글 지우기</h1><form class="box pad" method="post"><p style="margin-top:0"><b>${esc(p.title)}</b><br>글과 답글을 모두 지울까요? 되돌릴 수 없어요.</p><button class="btn red">지우기</button> <a class="btn sub" href="/board/${p.id}">취소</a></form>`, { hide: true });
  }
  stop(c, 404, '없는 화면이에요.');
}

const server = http.createServer((req, res) => {
  const u = new URL(req.url.replace(/^\/+/, '/'), 'http://x'), parts = u.pathname.split('/').filter(Boolean);
  const m = (req.headers.cookie || '').match(new RegExp('(?:^|; )' + COOKIE + '=([a-f0-9]{48})'));
  let s = m && sessions.get(m[1]);
  if (s && s.until < Date.now()) s = null;
  // Caddy 만 이 서버에 접속하므로, Caddy 가 붙인 마지막 주소를 믿음
  const c = { req, res, sid: s ? m[1] : '', s: s || null, admin: !!s && s.admin, ip: String(req.headers['x-forwarded-for'] || '').split(',').pop().trim() || req.socket.remoteAddress };
  if (c.ip.includes(':') && !c.ip.includes('.')) c.ip = c.ip.split(':').slice(0, 4).join(':'); // IPv6 는 한 집(/64)을 하나로 셈
  const run = (fn) => { try { fn(); } catch (e) { console.error(e); if (!res.headersSent) stop(c, 500, '문제가 생겼어요. 잠시 뒤에 다시 해 주세요.'); else res.end(); } };
  if (parts.shift() !== 'board') return stop(c, 404, '없는 화면이에요.');
  if (req.method === 'GET' || req.method === 'HEAD') return run(() => get(c, parts, u.searchParams));
  if (req.method !== 'POST') return stop(c, 405, '없는 화면이에요.');
  if (['cross-site', 'same-site'].includes(req.headers['sec-fetch-site'])) return stop(c, 403, '다른 사이트에서 보낸 요청은 받지 않아요.');
  const chunks = []; let size = 0;
  req.on('data', (d) => { size += d.length; if (size > 100000) req.destroy(); else chunks.push(d); });
  req.on('end', () => run(() => post(c, parts, new URLSearchParams(Buffer.concat(chunks).toString('utf8')))));
});
server.on('clientError', (e, sock) => sock.destroy());
server.requestTimeout = 20000;
server.listen(PORT, HOST, () => console.log(`[board] listening on ${HOST}:${server.address().port} (admin ${ADMIN_PW ? 'on' : 'off'}, posts ${db.posts.length})`));
BOARDJS
chmod 644 "$DEST/board.js"
NEWPW=""
if [ -n "$BOARD_ADMIN_PW" ] || [ ! -f "$ENVF" ]; then
  NEWPW="${BOARD_ADMIN_PW:-$(head -c 9 /dev/urandom | od -An -tx1 | tr -d ' \n')}"
  ( umask 077; echo "BOARD_ADMIN_PW=$NEWPW" > "$ENVF" )
fi
chmod 600 "$ENVF"
if [ "$DEST" != /opt/1dollar-desk/board ] && [ -f /opt/1dollar-desk/board/board.js ]; then rm -f /opt/1dollar-desk/board/board.js; rmdir /opt/1dollar-desk/board 2>/dev/null || true; fi # 첫 판이 두던 곳

if [ -z "$SKIP_SYSTEMD" ]; then
cat > "$UNIT" <<UNITEOF
[Unit]
Description=1dollardesk board
After=network.target

[Service]
WorkingDirectory=$DEST
Environment=BOARD_PORT=18490 BOARD_HOST=127.0.0.1 NODE_ENV=production
EnvironmentFile=$ENVF
StateDirectory=1dollar-board
StateDirectoryMode=0700
ExecStart=$NODE $DEST/board.js
Restart=always
RestartSec=2
DynamicUser=yes
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true

[Install]
WantedBy=multi-user.target
UNITEOF
systemctl daemon-reload
systemctl enable -q 1dollar-board
systemctl restart 1dollar-board
OK=""
for i in $(seq 20); do if curl -fs http://127.0.0.1:18490/board | grep -q "1달러데스크 게시판"; then OK=1; break; fi; sleep 1; done
if [ -z "$OK" ]; then
  echo "ERROR: board server did not start. Homepage was not changed. (게시판 서버가 켜지지 않았습니다. 홈페이지는 그대로입니다)"
  echo "----- send this part to Claude -----"
  echo "node: $NODE $("$NODE" -v 2>&1 | head -1)"
  systemctl show 1dollar-board -p ActiveState -p SubState -p Result -p ExecMainStatus 2>&1 || true
  ss -ltnp 2>/dev/null | grep ':18490 ' || echo "port 18490: nobody is listening"
  journalctl -u 1dollar-board -n 15 --no-pager -o cat 2>&1 || true
  exit 1
fi
fi

# 웹서버 설정: 1dollardesk.com 의 /board 를 게시판 서버로 보내고, 홈페이지 화면은 브라우저가 늘 새것인지 확인하게 함 (옛 화면이 남지 않게)
if ! grep -q 'reverse_proxy @board 127.0.0.1:18490' "$CADDYFILE"; then NEWPW=$(sed -n 's/^BOARD_ADMIN_PW=//p' "$ENVF"); fi # 처음 열리는 때에는 비밀번호를 꼭 보여 줌 (앞선 실행이 중간에 멈췄을 수 있음)
python3 - "$CADDYFILE" > "$CADDYFILE.new" <<'PY' || { rm -f "$CADDYFILE.new"; exit 1; }
import re, sys
t = open(sys.argv[1], encoding="utf-8-sig").read()
sys.stdout.reconfigure(encoding="utf-8")
add = ""
if "reverse_proxy @board 127.0.0.1:18490" not in t: add += "\t@board path /board /board/*\n\treverse_proxy @board 127.0.0.1:18490\n"
if "header @html Cache-Control" not in t: add += "\t@html path / *.html\n\theader @html Cache-Control no-cache\n"
if add:
    t, n = re.subn(r"(?m)^((?:https://)?1dollardesk\.com[ \t]*\{[ \t]*\r?\n)", lambda m: m[1] + add, t)
    if n != 1: sys.exit("ERROR: 1dollardesk.com block not found in the web server config. It was not changed. (웹서버 설정에서 1dollardesk.com 부분을 찾지 못해 바꾸지 않았습니다)")
sys.stdout.write(t)
PY
if cmp -s "$CADDYFILE" "$CADDYFILE.new"; then rm -f "$CADDYFILE.new"
else
  if [ -z "$SKIP_CADDY" ] && ! caddy validate --config "$CADDYFILE.new" --adapter caddyfile; then
    rm -f "$CADDYFILE.new"; echo "ERROR: the new web server config is not valid, so the old one was kept. (새 웹서버 설정이 검사를 통과하지 못해 원래 설정을 그대로 두었습니다)"; exit 1
  fi
  BAK="$CADDYFILE.bak.$(date +%Y%m%d-%H%M%S)"; cp -p "$CADDYFILE" "$BAK"; echo "Backup of the old web server config (이전 웹서버 설정 백업): $BAK"
  chmod --reference="$CADDYFILE" "$CADDYFILE.new"; chown --reference="$CADDYFILE" "$CADDYFILE.new"
  mv "$CADDYFILE.new" "$CADDYFILE"
  if [ -z "$SKIP_CADDY" ] && ! systemctl reload caddy; then
    cp -p "$BAK" "$CADDYFILE"; echo "ERROR: the web server refused the new config, so the old one was restored. (웹서버가 새 설정을 받아들이지 않아 원래 설정으로 되돌렸습니다) Check: sudo journalctl -u caddy -n 30"; exit 1
  fi
fi

# 첫 화면 위쪽에 "게시판" 버튼 (한국어, 영어 페이지). 예전 모양의 링크가 있으면 새 버튼으로 바꿈
button() {
  [ -f "$1" ] || return 0
  sed -i -e '/href="\/board"/d' -e 's|^\( *\)\(.*<nav class="lang"\)|\1<style>.right{flex-wrap:wrap}.lang a,.tag{white-space:nowrap}</style><a href="/board" style="display:inline-block;background:#e3e7ee;color:#3a4a63;border:1px solid #c3cad5;font-weight:600;font-size:14px;line-height:1.4;text-decoration:none;padding:6px 16px;border-radius:6px;white-space:nowrap">'"$2"'</a>\n\1\2|' "$1"
  grep -q 'href="/board"' "$1" || echo "WARNING: could not add the board button to $1. https://1dollardesk.com/board still works. (화면에 버튼을 넣지 못했습니다)"
}
button "$ROOT/index.html" 게시판
button "$ROOT/en.html" Board
echo "== BOARD DONE: https://1dollardesk.com/board =="
echo "Admin login (운영자 로그인): https://1dollardesk.com/board/admin"
if [ -n "$NEWPW" ]; then echo "Admin password (운영자 비밀번호): $NEWPW"; else echo "Admin password: see it with  sudo cat $ENVF  (운영자 비밀번호는 전과 같음)"; fi
