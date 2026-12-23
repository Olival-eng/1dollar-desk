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
if [ -z "$GOT7" ]; then echo "주의: 최신 릴리스에 1dollar-desk-setup-win7-<버전>.exe 가 없어 Windows 7·32비트용 다운로드를 숨겼습니다. 같은 릴리스에 올린 뒤 다시 실행하세요."; fi
echo "== SITE DONE: 버전 $VER, 약 ${SIZE_MB}MB, SHA-256 $GOT =="
