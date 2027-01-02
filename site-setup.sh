#!/bin/bash
# 1달러데스크 홈페이지 설치/갱신 (서버에서 실행). C++ 판 (Windows 7/10/11) 과 XP 용을 함께 올림
#   sudo bash site-setup.sh                                  GitHub 릴리스에서 가장 나중에 올린 두 파일을 받아 올림
#   sudo SRC_EXE=<C++ 설치파일> SRC_XP=<XP 설치파일> bash site-setup.sh   서버에 둔 파일로 올림
# 파일 이름: 1dollar-desk-cpp-setup-<버전>.exe, 1dollar-desk-setup-xp-<버전>.exe
# 두 파일이 다 있고 검사를 통과해야 바꾼다. 전에 올린 1dollar-desk-setup.exe, -win7.exe, .zip 은 지우지 않는다 (되돌릴 때 사용).
set -e
REPO="${REPO:-Olival-eng/1dollar-desk}"
ROOT="${SITE_ROOT:-/var/www/1dollardesk}"
CADDYFILE="${CADDYFILE:-/etc/caddy/Caddyfile}"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
ver() { basename "$1" | sed -n "s/^$2-\([0-9][0-9A-Za-z.\-]*\)\.exe\$/\1/p"; }
mb() { echo $(( ($(stat -c %s "$1") + 524288) / 1048576 )); }
sum() { sha256sum "$1" | cut -d' ' -f1; }

if [ -z "$SRC_EXE" ] && [ -z "$SRC_XP" ]; then
  echo "GitHub 릴리스 확인 중 ($REPO)..."
  curl -fsSL -H "Accept: application/vnd.github+json" "https://api.github.com/repos/$REPO/releases?per_page=100" > "$TMP/rel.json"
  pick() { python3 - "$TMP/rel.json" "$1" <<'PY'
import json, re, sys
rels = [r for r in json.load(open(sys.argv[1], encoding="utf-8")) if not r["draft"] and not r["prerelease"]]
for a in [a for r in sorted(rels, key=lambda r: r["published_at"], reverse=True) for a in r["assets"]]:
    if re.fullmatch(re.escape(sys.argv[2]) + r"-[0-9][0-9A-Za-z.\-]*\.exe", a["name"]):
        print(a["browser_download_url"], (a.get("digest") or "").replace("sha256:", "") or "-", a["name"]); break
PY
  }
  get() {
    local url want name; read -r url want name < <(pick "$1") || true
    if [ -z "$url" ]; then echo "ERROR: GitHub 릴리스에 $1-<버전>.exe 파일이 없습니다. 홈페이지는 바꾸지 않았습니다." >&2; return 1; fi
    echo "받는 중: $name" >&2; curl -fsSL --retry 3 -o "$TMP/$name" "$url"
    if [ "$want" != "-" ] && [ "$(sum "$TMP/$name")" != "$want" ]; then echo "ERROR: $name 이 GitHub 에 올라간 파일과 다릅니다. 홈페이지는 바꾸지 않았습니다." >&2; return 1; fi
    echo "$TMP/$name"
  }
  SRC_EXE=$(get 1dollar-desk-cpp-setup); SRC_XP=$(get 1dollar-desk-setup-xp)
fi
for f in "$SRC_EXE" "$SRC_XP"; do
  if [ ! -f "$f" ] || [ "$(head -c 2 "$f")" != "MZ" ]; then echo "ERROR: 설치 파일이 없거나 잘못됐습니다: ${f:-(지정 안 됨)}. 홈페이지는 바꾸지 않았습니다."; exit 1; fi
done
VER=$(ver "$SRC_EXE" 1dollar-desk-cpp-setup); XVER=$(ver "$SRC_XP" 1dollar-desk-setup-xp)
if [ -z "$VER" ] || [ -z "$XVER" ]; then echo "ERROR: 파일 이름에서 버전을 알 수 없습니다. 이름은 1dollar-desk-cpp-setup-<버전>.exe, 1dollar-desk-setup-xp-<버전>.exe 여야 합니다."; exit 1; fi
SIZE_MB=$(mb "$SRC_EXE"); XMB=$(mb "$SRC_XP"); GOT=$(sum "$SRC_EXE"); XGOT=$(sum "$SRC_XP")
fill() { sed -e "s/__VERSION__/$VER/g" -e "s/__SIZE_MB__/$SIZE_MB/g" -e "s/__SHA256__/$GOT/g" -e "s/__XP_VERSION__/$XVER/g" -e "s/__XP_MB__/$XMB/g" -e "s/__XP_SHA256__/$XGOT/g"; }

D="$ROOT/download"; mkdir -p "$D"
if [ -f "$ROOT/index.html" ]; then BK="$ROOT.bak.$(date +%Y%m%d-%H%M%S)"; mkdir -p "$BK"; cp -p "$ROOT"/*.html "$BK/"; echo "이전 홈페이지 화면 백업: $BK"; fi
cp "$SRC_EXE" "$D/.cpp.new"; cp "$SRC_XP" "$D/.xp.new"; chmod 644 "$D/.cpp.new" "$D/.xp.new"
mv "$D/.cpp.new" "$D/1dollar-desk-cpp-setup.exe"; mv "$D/.xp.new" "$D/1dollar-desk-setup-xp.exe"
# 회사/학교 방화벽이 .exe 다운로드를 막는 경우를 위한 ZIP 사본 (압축 안에는 같은 exe)
rm -f "$D/1dollar-desk-cpp-setup.zip"; python3 -m zipfile -c "$D/1dollar-desk-cpp-setup.zip" "$D/1dollar-desk-cpp-setup.exe"
base64 -d <<'B64' | gunzip | fill > "$ROOT/index.html"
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
B64
base64 -d <<'B64' | gunzip | fill > "$ROOT/en.html"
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
B64
base64 -d <<'B64' | gunzip | fill > "$ROOT/old.html"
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
fctAKicew+tuZvBX7j9tDPXW2w0AAA==
B64
# 게시판(board-setup.sh) 연결은 지금 웹서버 설정에 있는 포트 그대로 둔다. 아직 게시판이 없으면 링크와 연결을 빼고, 나중에 board-setup.sh 가 넣는다
BOARD=$(grep -Eo 'reverse_proxy[[:space:]]+@board[[:space:]]+[^[:space:]]+' "$CADDYFILE" 2>/dev/null | awk 'NR==1{print $3}' || true)
[ -n "$BOARD" ] || sed -i '/href="\/board"/d' "$ROOT/index.html" "$ROOT/en.html"
printf '{"cpp":"%s","xp":"%s"}\n' "$VER" "$XVER" > "$ROOT/version.json" # 프로그램의 새 버전 알림이 보는 파일
chmod 755 "$ROOT" "$D"; chmod 644 "$ROOT"/*.html "$ROOT/version.json" "$D"/1dollar-desk-cpp-setup.*
# 웹서버(Caddy) 설정: 이 서버에 있는 다른 주소(예: pos.1dollardesk.com)의 설정은 그대로 두고 아래 우리 주소만 갱신한다
if [ -L "$CADDYFILE" ]; then CADDYFILE=$(readlink -f "$CADDYFILE"); fi
base64 -d <<'B64' | gunzip > "$CADDYFILE.site"
H4sIAAAAAAAC/41TXU8TQRR97v6KG3gBtLstflD7hAGNT0i0RowYMnan7cbtzmZ2pDS1CWhjCK2m
RpEGi2KCgZg+NNhEHvhFneE/eHe7tQhVzCb7MXPu2XvuOTMKBhVpI01Ms2jM+PeMZVOAsbistuSX
lnzTVht7J2utJKhqs/vzSFbqcn8NVKUpDytwCdTrWrfdNGR1T2135NemfN+Ek7cNtdNR+6vjmmdl
HWLrcZPZNuEm9Z7paZaHkhbhdJlyjy65nK0UIT45pcfwiicTsURMK2taoVAYXmZaHHJCuF7SMM4A
Ss+5VQaX8jxxqCN8miEU0zmRt8ElIgcGTOj+lxbJUWJSDr29GZLO0egMcwRnNjgsmvYXsPIpQ6qw
tPfeexgTZwWF0IGueOLqjRiiGBMwAcYy4QZKPK1Ai/izX/IoR6LfHWHDkYWgF1QUTRVdGr3rCos5
HjbmOVYmg4B7NEM5pzw6z2wrXfRb5uFSUH6bk/ygbvbW3CMtUkY9luMJYtv4m54mkxUcm5FAT38i
A0y/iVnLc5ln+WRAhMDZ5MNpj8JDy0ESDxbmjSlQOw1QjU8gj2py51htt9Xuqtz4AHdSqfn7oLba
3cM2JgXU5jrI+i6odcR/XlcfO4HDgHmCbrsiqwcnm6diJb8dg/zRUVstUHs1HeTLhjw48jeQW34/
kO/qvYQEBIiUryqav3A+MZchXP9L3KaZbUJvEkucZumKCw/QoOjNLCqGkb7auRSMXVvUX1xf1B/H
4k/GR3B8xDHxJAUEvof/ND4y7ZIsRdvEECMwWQVuCeQKQAYyhqH9MzB9xy5MS4g7l3JPME6DYITN
ly4G/8+BvBKb9FnL2i9ol7wlbgQAAA==
B64
if [ -n "$BOARD" ]; then sed -i "s|\(reverse_proxy @board \).*|\1$BOARD|" "$CADDYFILE.site"; else sed -i '/@board/d' "$CADDYFILE.site"; fi
if ! python3 - "$CADDYFILE" "$CADDYFILE.site" > "$CADDYFILE.new" <<'PY'
import os, re, sys
cur_path, site_path = sys.argv[1:]
sys.stdout.reconfigure(encoding="utf-8")

def die(msg):
    sys.exit("ERROR: " + msg)

def code(line):
    # 주석을 뺀 내용 (Caddy 는 빈칸 뒤의 # 부터 주석으로 봄)
    return re.sub(r"(^|\s)#.*$", "", line).strip()

def parse(text):
    """맨 바깥 줄은 ("text", 줄), { } 블록은 ("block", 머리말, 줄들) 로 나눈다."""
    out, head, block, depth = [], [], None, 0
    for line in text.splitlines():
        c = code(line)
        if block is None:
            if c.endswith("{") and (c == "{" or c[-2].isspace()):
                block, depth = head + [line], 1
                title = " ".join(code(x) for x in block)[:-1].strip()
                head = []
            elif c.endswith(","):
                head.append(line)          # 주소가 여러 줄에 걸친 경우
            else:
                out += [("text", x) for x in head + [line]]
                head = []
        else:
            block.append(line)
            if c == "}":
                depth -= 1
                if depth == 0:
                    out.append(("block", title, block)); block = None
            elif c.endswith("{") and (c == "{" or c[-2].isspace()):
                depth += 1
    if block is not None or head:
        die("웹서버 설정의 { } 짝을 알아볼 수 없어 바꾸지 않았습니다")
    return out

def addrs(title):
    return [a for a in re.split(r"[,\s]+", title) if a]

def norm(a):
    a = a.lower().rstrip("/")
    scheme = "http" if a.startswith("http://") or a.endswith(":80") else "https"
    return scheme, re.sub(r":(80|443)$", "", re.sub(r"^https?://", "", a))

site = open(site_path, encoding="utf-8").read()
items = parse(site)
ours = {norm(a) for it in items if it[0] == "block" for a in addrs(it[1])}
our_text = {it[1].strip() for it in items if it[0] == "text"} - {""}

old = open(cur_path, encoding="utf-8-sig").read() if os.path.exists(cur_path) else ""
keep, names = [], []
for it in parse(old):
    if it[0] == "text":
        if it[1].strip() not in our_text:
            keep.append(it[1])
        continue
    _, title, lines = it
    if not title or title.startswith("("):  # 전역 설정, 스니펫
        keep += lines
        continue
    rest = [a for a in addrs(title) if norm(a) not in ours]
    if not rest:
        continue                            # 우리 주소만 있는 블록: 새것으로 바꿈
    if len(rest) != len(addrs(title)):      # 남의 주소와 섞여 있으면 우리 주소만 뺌
        n = next(i for i, x in enumerate(lines) if code(x).endswith("{"))
        lines = [", ".join(rest) + " {"] + lines[n + 1:]
    keep += lines
    names += rest

kept = re.sub(r"\n{3,}", "\n\n", "\n".join(keep)).strip()
print((kept + "\n\n" if kept else "") + site.strip())
if names:
    print("그대로 둔 다른 주소: " + ", ".join(names), file=sys.stderr)
PY
then rm -f "$CADDYFILE.new" "$CADDYFILE.site"; echo "홈페이지 파일은 올렸지만 웹서버 설정은 건드리지 않았습니다."; exit 1; fi
rm -f "$CADDYFILE.site"
if [ -f "$CADDYFILE" ] && cmp -s "$CADDYFILE" "$CADDYFILE.new"; then
  rm -f "$CADDYFILE.new"
else
  # 새 설정을 먼저 검사하고, 통과했을 때만 바꾼다
  if command -v caddy >/dev/null && [ -z "$SKIP_CADDY" ] && ! caddy validate --config "$CADDYFILE.new" --adapter caddyfile; then
    rm -f "$CADDYFILE.new"
    echo "ERROR: 새 웹서버 설정이 검사를 통과하지 못해 원래 설정을 그대로 두었습니다. (홈페이지 파일은 올렸습니다)"; exit 1
  fi
  BAK=""
  if [ -f "$CADDYFILE" ]; then
    BAK="$CADDYFILE.bak.$(date +%Y%m%d-%H%M%S)"; cp -p "$CADDYFILE" "$BAK"; echo "이전 웹서버 설정 백업: $BAK"
    chmod --reference="$CADDYFILE" "$CADDYFILE.new"; chown --reference="$CADDYFILE" "$CADDYFILE.new"
  fi
  mv "$CADDYFILE.new" "$CADDYFILE"
  if command -v caddy >/dev/null && [ -z "$SKIP_CADDY" ] && ! systemctl reload caddy; then
    if [ -n "$BAK" ]; then cp -p "$BAK" "$CADDYFILE"; fi
    echo "ERROR: 웹서버가 새 설정을 받아들이지 않아 원래 설정으로 되돌렸습니다. 확인: sudo journalctl -u caddy -n 30"; exit 1
  fi
fi
echo "== SITE DONE: C++ $VER (약 ${SIZE_MB}MB, $GOT), XP $XVER (약 ${XMB}MB, $XGOT) =="
