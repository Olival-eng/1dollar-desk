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
d05Eapa/x5Nl/3DS/wL653tWSUkAAA==
B64
# 영어 페이지 (index.html 과 내용이 같아야 함. 한쪽을 고치면 다른 쪽도 고칠 것)
base64 -d <<'B64' | gunzip | sed -e "s/__VERSION__/$VER/g" -e "s/__SIZE_MB__/$SIZE_MB/g" -e "s/__SHA256__/$GOT/g" -e "/<!--$HIDE-->/d" > "$ROOT/en.html"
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
RAAA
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
