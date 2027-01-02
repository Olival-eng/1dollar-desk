#!/bin/bash
# 1달러데스크 홈페이지 설치/갱신 (서버에서 실행)
#   sudo bash site-setup.sh               GitHub 의 최신 릴리스 설치 파일을 자동으로 받아 올림
#   sudo bash site-setup.sh <exe 주소>     특정 설치 파일을 받아 올림
# 새 버전을 낼 때는 GitHub 릴리스에 1dollar-desk-setup-<버전>.exe (Windows 10/11) 와 1dollar-desk-setup-win7-<버전>.exe (Windows 7·임베디드) 를 올린 뒤 이 스크립트를 다시 실행하면 된다.
# 버전, 크기, SHA-256 은 받은 파일에서 자동으로 계산해 페이지에 넣는다 (스크립트를 고칠 필요 없음).
set -e
URL="$1"
REPO="${REPO:-Olival-eng/1dollar-desk}"
ROOT="${SITE_ROOT:-/var/www/1dollardesk}"
CADDYFILE="${CADDYFILE:-/etc/caddy/Caddyfile}"
SRC="${SRC_EXE:-/tmp/1dollar-desk-setup.exe}"
WANT=""
NAME=""
# Windows 7·임베디드용 설치 파일 (릴리스에 1dollar-desk-setup-win7-<버전>.exe 가 있으면 함께 올림)
URL7="${URL7:-}"
WANT7=""
SRC7="${SRC7_EXE:-/tmp/1dollar-desk-setup-win7.exe}"

if [ -z "$URL" ] && [ -z "$SRC_EXE" ]; then
  echo "GitHub 최신 릴리스 확인 중 ($REPO)..."
  REL=$(curl -fsSL -H "Accept: application/vnd.github+json" "https://api.github.com/repos/$REPO/releases/latest")
  read -r URL WANT NAME < <(printf '%s' "$REL" | python3 -c '
import json, re, sys
r = json.load(sys.stdin)
for a in r.get("assets", []):
    if re.fullmatch(r"1dollar-desk-setup-[0-9][0-9A-Za-z.\-]*\.exe", a["name"]):
        d = (a.get("digest") or "").replace("sha256:", "") or "-"
        print(a["browser_download_url"], d, a["name"]); break
')
  read -r URL7 WANT7 < <(printf '%s' "$REL" | python3 -c '
import json, re, sys
r = json.load(sys.stdin)
for a in r.get("assets", []):
    if re.fullmatch(r"1dollar-desk-setup-win7-[0-9][0-9A-Za-z.\-]*\.exe", a["name"]):
        print(a["browser_download_url"], (a.get("digest") or "").replace("sha256:", "") or "-"); break
') || true
  if [ -z "$URL" ]; then echo "ERROR: 최신 릴리스에 1dollar-desk-setup-<버전>.exe 파일이 없습니다."; exit 1; fi
  [ "$WANT" = "-" ] && WANT=""
fi
if [ -n "$URL" ]; then
  [ -z "$NAME" ] && NAME=$(basename "${URL%%\?*}")
  echo "받는 중: $URL"
  rm -f "$SRC"; curl -fL --retry 3 -o "$SRC" "$URL"
fi
if [ ! -f "$SRC" ]; then echo "ERROR: 설치 파일이 없습니다. Run: sudo bash site-setup.sh"; exit 1; fi

GOT=$(sha256sum "$SRC" | cut -d' ' -f1)
if [ -n "$WANT" ] && [ "$GOT" != "$WANT" ]; then echo "ERROR: checksum mismatch (받은 파일이 GitHub 에 올라간 파일과 다름)"; exit 1; fi
VER="${VERSION:-$(printf '%s' "$NAME" | sed -n 's/^1dollar-desk-setup-\(.*\)\.exe$/\1/p')}"
if ! printf '%s' "$VER" | grep -Eq '^[0-9][0-9A-Za-z.\-]*$'; then echo "ERROR: 파일 이름에서 버전을 알 수 없습니다 ($NAME). 이름은 1dollar-desk-setup-<버전>.exe 여야 합니다."; exit 1; fi
if [ -n "$URL7" ]; then
  echo "받는 중: $URL7"
  rm -f "$SRC7"; curl -fL --retry 3 -o "$SRC7" "$URL7"
elif [ -z "$SRC7_EXE" ]; then rm -f "$SRC7"
fi
MB7=0; GOT7=""; HIDE="WIN7"
if [ -f "$SRC7" ]; then
  GOT7=$(sha256sum "$SRC7" | cut -d' ' -f1)
  if [ -n "$WANT7" ] && [ "$WANT7" != "-" ] && [ "$GOT7" != "$WANT7" ]; then echo "ERROR: checksum mismatch (Windows 7용 파일이 GitHub 에 올라간 파일과 다름)"; exit 1; fi
  MB7=$(( ($(stat -c %s "$SRC7") + 524288) / 1048576 )); HIDE="NOWIN7"
fi
SIZE_MB=$(( ($(stat -c %s "$SRC") + 524288) / 1048576 ))

mkdir -p "$ROOT/download"
mv "$SRC" "$ROOT/download/1dollar-desk-setup.exe"
if [ -n "$GOT7" ]; then mv "$SRC7" "$ROOT/download/1dollar-desk-setup-win7.exe"; chmod 644 "$ROOT/download/1dollar-desk-setup-win7.exe"
else rm -f "$ROOT/download/1dollar-desk-setup-win7.exe"; fi
# 회사/학교 방화벽이 .exe 다운로드를 막는 경우를 위한 ZIP 사본 (압축 안에는 같은 exe)
rm -f "$ROOT/download/1dollar-desk-setup.zip"
python3 -m zipfile -c "$ROOT/download/1dollar-desk-setup.zip" "$ROOT/download/1dollar-desk-setup.exe"
base64 -d <<'B64' | gunzip | sed -e "s/__VERSION__/$VER/g" -e "s/__SIZE_MB__/$SIZE_MB/g" -e "s/__SHA256__/$GOT/g" -e "/<!--$HIDE-->/d" > "$ROOT/index.html"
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
B64
# 영어 페이지 (index.html 과 내용이 같아야 함. 한쪽을 고치면 다른 쪽도 고칠 것)
base64 -d <<'B64' | gunzip | sed -e "s/__VERSION__/$VER/g" -e "s/__SIZE_MB__/$SIZE_MB/g" -e "s/__SHA256__/$GOT/g" -e "/<!--$HIDE-->/d" > "$ROOT/en.html"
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
vvqZQ1/+T0H+B1Mi+cUlRAAA
B64
# 옛 Windows(XP, 7) 브라우저에 http 로 보여 주는 간단한 페이지
base64 -d <<'B64' | gunzip | sed -e "s/__VERSION__/$VER/g" -e "s/__WIN7_MB__/$MB7/g" -e "s/__WIN7_SHA256__/$GOT7/g" -e "/<!--$HIDE-->/d" > "$ROOT/old.html"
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
Q01cko+5bPwvyj90RO/WswwAAA==
B64
chmod 755 "$ROOT" "$ROOT/download"; chmod 644 "$ROOT/index.html" "$ROOT/en.html" "$ROOT/old.html" "$ROOT/download/1dollar-desk-setup.exe" "$ROOT/download/1dollar-desk-setup.zip"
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
if [ -z "$GOT7" ]; then echo "주의: 최신 릴리스에 1dollar-desk-setup-win7-<버전>.exe 가 없어 Windows 7·32비트용 다운로드를 숨겼습니다. 같은 릴리스에 올린 뒤 다시 실행하세요."; fi
echo "== SITE DONE: 버전 $VER, 약 ${SIZE_MB}MB, SHA-256 $GOT =="
