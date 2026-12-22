#!/bin/bash
# 1달러데스크 홈페이지 설치/갱신 (서버에서 실행)
#   sudo bash site-setup.sh               GitHub 의 최신 릴리스 설치 파일을 자동으로 받아 올림
#   sudo bash site-setup.sh <exe 주소>     특정 설치 파일을 받아 올림
# 새 버전을 낼 때는 GitHub 릴리스에 1dollar-desk-setup-<버전>.exe 를 올린 뒤 이 스크립트를 다시 실행하면 된다.
# 버전, 크기, SHA-256 은 받은 파일에서 자동으로 계산해 페이지에 넣는다 (스크립트를 고칠 필요 없음).
set -e
URL="$1"
REPO="${REPO:-Olival-eng/1dollar-desk}"
ROOT="${SITE_ROOT:-/var/www/1dollardesk}"
CADDYFILE="${CADDYFILE:-/etc/caddy/Caddyfile}"
SRC="${SRC_EXE:-/tmp/1dollar-desk-setup.exe}"
WANT=""
NAME=""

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
SIZE_MB=$(( ($(stat -c %s "$SRC") + 524288) / 1048576 ))

mkdir -p "$ROOT/download"
mv "$SRC" "$ROOT/download/1dollar-desk-setup.exe"
# 회사/학교 방화벽이 .exe 다운로드를 막는 경우를 위한 ZIP 사본 (압축 안에는 같은 exe)
rm -f "$ROOT/download/1dollar-desk-setup.zip"
python3 -m zipfile -c "$ROOT/download/1dollar-desk-setup.zip" "$ROOT/download/1dollar-desk-setup.exe"
base64 -d <<'B64' | gunzip | sed -e "s/__VERSION__/$VER/g" -e "s/__SIZE_MB__/$SIZE_MB/g" -e "s/__SHA256__/$GOT/g" > "$ROOT/index.html"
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
AA==
B64
chmod 755 "$ROOT" "$ROOT/download"; chmod 644 "$ROOT/index.html" "$ROOT/download/1dollar-desk-setup.exe" "$ROOT/download/1dollar-desk-setup.zip"
if [ -f "$CADDYFILE" ] && [ -z "$SKIP_CADDY" ]; then cp "$CADDYFILE" "$CADDYFILE.bak"; fi
base64 -d <<'B64' | gunzip > "$CADDYFILE.new"
H4sIAK36IGsC/22Pz0rDQBDGz9mnGPCilXQbL5aehFaPKuJBT2VJtmYx2Q27a2MoBQvFg1URvIhE
RCj00kORgj5TN30HE/8WKQNzmPm+3zezAphqF7vE8xJcL3qLBRRg1TGDsXkem5tJdjWc98Y1yAbp
7O3d9O/MqAdZPzWvfViH7PJ6NkmxGQyzx6l5Sc19CvPbh+xpmo0u1pBiJ5wEZccTQUCkR9Vp2RUh
dJAlaZtKRZuRFOcJOBub5UpeTq1aqVZQF6E4jpfbPCbB1zpSNYz/CTpnknUhojIknHJdYJYhhNBQ
AtwmEucpixBkFe83FZX5ccjyKfGoLDzWkV0XXOdQ+zCJqL0XaSa4Ai4UZ61WLjigLSollfa+CJib
5Btbfo8+7TuShH++xvbuMbK6yNpiXGkSBHlMRLQP2BMxDwTxcOk3f0Hzc0SDqUgoVsCAaE1cP/x6
+APNE7Q10QEAAA==
B64
mv "$CADDYFILE.new" "$CADDYFILE"
if command -v caddy >/dev/null && [ -z "$SKIP_CADDY" ]; then caddy validate --config "$CADDYFILE" --adapter caddyfile && systemctl reload caddy; fi
echo "== SITE DONE: 버전 $VER, 약 ${SIZE_MB}MB, SHA-256 $GOT =="
