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
# 옛 Windows(XP, 7) 브라우저에 http 로 보여 주는 간단한 페이지
base64 -d <<'B64' | gunzip | sed -e "s/__VERSION__/$VER/g" -e "s/__WIN7_MB__/$MB7/g" -e "s/__WIN7_SHA256__/$GOT7/g" -e "/<!--$HIDE-->/d" > "$ROOT/old.html"
H4sIAAAAAAAC/3VV30/bVhR+56+4NS+tFMexCYE5IdLGUNeHAirTuj1F1/ENsXDsyHYWGEKi1J0Y
MDVVCaVtwjKJinbiwcuomm7py/4c3+v/oefmJ5T2Ibq2z4/7ne985yRz49ul+e9/Wl5ARa9kZicy
/EAmtlbnhDVb4B8I1uEoEQ+jfBE7LvHmhIpXEGe51TM8k2Rlun9O/zinvwds7zR6cI5EdN+wdLvq
ohn24g2i+6fsxQX9s0GfNjJSP2Yi43obJkHeRpnMCR5Z96S860JOzdY3NkvYWTUsNZHWcH5t1bEr
lq5OkjwhBSWdt03bUSflaVlTUumCbXmqnCqvS3I8hYS72FytWOi27RWNvBAT6NkT1txG4T8telgX
YrcrplGKudhyRZc4RmFrYlKz1zerhu4V1VQyUV5PD66egmeEK559BUKhUEhrtqMTR5XB7tqmoaNJ
fUqfJYl0Geu6Ya32QrcmivImxya6xi9EVVLjzAmUQHLfRbnkIs+OXbg7eKW4E45rnrWpG27ZxBuq
YZmGRUTNtPNrV5Ep2nQyOSInKWMl2SNHrBJjteipmm3qac6zqJO87WDPsC3Vsi0ywi0n4VYlOYbB
UaLE1kS8ih1r8xMeUlDxdSoKCX16tjBOqYBJ7tURL2K32K+3gEuGuaHO2xZEYTdWsi3bLeM8SV+i
AyLTVcgvVh1cVjWH4DWRv29NmMZQH6k+vozU0xJoShrIlYsIDt34GRn6nAA97mlZviZViJDBUs6O
BIv+f4fYiU/boJhDEOzNoWWhpBFdJzpa8bClY0dHMzG0vLRyD67cQDO3uNLZy1rYBsEP00e//s1O
HtH9XRiBOJpS6Hs/2uuw59solew/I/rXa/qkhph/yt4fR/UWYrvHAGCX7b0dxGWkMkC8IYr37yzO
iGIW0GZgGIE5F0rzLAEVHVKYEySAaZk21iVZt00TO9Bpdw2E7lXKYtWwZuJknQhfrvT6qOJsRnOy
tO2zlo9yuR8W7q3cWVrM5XqR9Q/wiUPK3f0mB78RzMWlMdAre6BfI4oODlizy5o+YqfbnIX6Mczn
52ouD6vkAhQATJbu+mGwjQBP9PyQ7hwjet5hJzUAPGLwmDa7PF90xDPRNxeI7ZyHnWDciIykZRGs
hejotxgK2x9YEPBzu392dlnjbRjU6ONH0M4Y3x1h0GR+N/IDunc47DFrNdjRBYoOfbg8fNehJ68H
EOirLmIvDsO35wCGnQHa+t64sjFObqJnNY5VlhX2DESw34I3bvI7kGHAQlHJDpiDsrlb9LzOmp2R
G2hYAbcK39+mMaL8x2Wus5FAlUTiKwjuVdCHWbsOLiNBgl6Wy8JAy/Oc9PC/Gvgg1m30SG0fs+YB
Yg8fRA8bnH/6+IDVeXfC9kHviladXwEc8c42uhB0kz0NoBMoqvtA5q3YmAv+dVAdcAlNAKpfcYmE
/3ZZvXuFZta8QHTn9WdRPwvCdsAdWH0XwfUc6fI8a4JQdlrsrMEpYfuNMPB7Wc5OgA/OwieUDlNK
PVIvjR4w3ZfvIALdXPnua1GZTt0adOHymA7VyzefkB0MC/iDey43UPioXXICSaADYID5Dd4lmPH+
XBc9r+yq0nCq+VDH83ZJErJfsPDBRf1EiAYvgfsrepJgLfJjsCSl/l//R4/6mikLCAAA
B64
chmod 755 "$ROOT" "$ROOT/download"; chmod 644 "$ROOT/index.html" "$ROOT/old.html" "$ROOT/download/1dollar-desk-setup.exe" "$ROOT/download/1dollar-desk-setup.zip"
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
