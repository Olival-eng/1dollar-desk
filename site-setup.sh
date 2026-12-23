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
PKJ3KX8W+v/37V0qJzoAAA==
B64
# 옛 Windows(XP, 7) 브라우저에 http 로 보여 주는 간단한 페이지
base64 -d <<'B64' | gunzip | sed -e "s/__VERSION__/$VER/g" -e "s/__WIN7_MB__/$MB7/g" -e "s/__WIN7_SHA256__/$GOT7/g" -e "/<!--$HIDE-->/d" > "$ROOT/old.html"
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
Q01cko+5bPwvyj90RO/WswwAAA==
B64
chmod 755 "$ROOT" "$ROOT/download"; chmod 644 "$ROOT/index.html" "$ROOT/en.html" "$ROOT/old.html" "$ROOT/download/1dollar-desk-setup.exe" "$ROOT/download/1dollar-desk-setup.zip"
if [ -f "$CADDYFILE" ] && [ -z "$SKIP_CADDY" ]; then cp "$CADDYFILE" "$CADDYFILE.bak"; fi
base64 -d <<'B64' | gunzip > "$CADDYFILE.new"
H4sIAAAAAAAC/42TUW8SQRDHn+8+xaR9aat3BzXahicM1fhUiWKssYZsuAUuHreXvbWUIEmrxJCC
BqO1pILWBFNieLhUEnnoJ2KX7+DeFRS1WnPJPsz+5z8785ubBwOzjJFBplkyEsGZtWwMsBDl9T7/
2OcvfbHXHe/2YyDq7dG3Ia82+fEuiGqbn1ThEogXjZHfNni9Kw4H/FObv2nD+FVLdAbieGdR9ayc
g2w9ahLbRtTE3mM9QwpQVhWKtzD1cNqlZLsE0eUVPSK/aGw1shpRK6paLBbPTzMtCnnGXC9mGL8J
yk+oVQEX0wJysMMCm/MsCGGwBMYWooasMmuiKkH7aQ9T+ThVyWNkYhrkKBtagjhMmmqpkou12y6z
iOOBQzzHymal4A7OYkox1ZLEtjIleaPRSShMv0lR4Wfe2o31B6pSUZW45XgM2bYs4yKWB8MkRccm
yDSWftSf0UwfsWZ5LvGswAwQYyiTL0wanof7liNNPNhIGisgOi0QrffAhw3eORWHvjja4Xtv4VYq
lbwL4sAfnfgSFoj9GvDmEYia1H+oiXeDcMggkcLIr/J6b7w/Q5Z/PgX+dSAO+iC6DR34sxbvDYML
6c2/9Pjr5hmk0EAq+fOqGgT+hHYZJvG/EI8T24SzSaQpzuFtF+5JQNr1nOwY5qbdrqdg4eqm/vTa
pv4wEn20OCfHhxxTLnNoEDD8J3gl7qIcltjYOSDk2hWpxaRXKDKko55nBVve/LIwU2IXbstEl5Dg
cKilxA5WxmOE4nAxJo8vXyz+n3/iSmQ5cK2o3wFCRY8L8QMAAA==
B64
mv "$CADDYFILE.new" "$CADDYFILE"
if command -v caddy >/dev/null && [ -z "$SKIP_CADDY" ]; then caddy validate --config "$CADDYFILE" --adapter caddyfile && systemctl reload caddy; fi
echo "== SITE DONE: 버전 $VER, 약 ${SIZE_MB}MB, SHA-256 $GOT =="
