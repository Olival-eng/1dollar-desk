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
YhF9tAz38OvOiUjN8m9esuw/MvS/TwGEYHVIAAA=
B64
# 영어 페이지 (index.html 과 내용이 같아야 함. 한쪽을 고치면 다른 쪽도 고칠 것)
base64 -d <<'B64' | gunzip | sed -e "s/__VERSION__/$VER/g" -e "s/__SIZE_MB__/$SIZE_MB/g" -e "s/__SHA256__/$GOT/g" -e "/<!--$HIDE-->/d" > "$ROOT/en.html"
H4sIAAAAAAAC/+1cS5PjRnK+z68oYSSRXBMk3nx0k+t5rWdi1ZoJjR6h1coTRaJAwg2isABIdg/V
173szRH2yX/AB4cvdvi+P2WPDvs/OLOq8CLZ0xjJF0dYMcMBComszC+fVSzq8hOfL/PbhJF1vonm
jy7xHxLReDXTWKzhAKM+/LNhOSXLNU0zls+0bR7oY60YjumGzbRdyPYJT3ONLHmcsxjI9qGfr2c+
24VLpoubfhiHeUgjPVvSiM1M5JGHecTm5nMeRTR9zrJropNvMkZofEvePCM0I2FAwpzsWcrILd+m
2eVQvtOY32fZMg2TPORxTYQnJAs3ScRIyjY8ZwSornOekCTlq5RupiSMs5xGEUzQJ/AGS2Fe8uo5
fPokoVm256nfF3cwNaEgAvCO2TJnPgofhfE18I5mGo3g5ZjmTCPrlAUSw2su72baOs+TbDocmr7Q
E+UYLPlm2IIJGOIBJiweoOGavMIlL1/0aU6n4Yau2DDbrf7qZhP1P7OfwSWByzibdZAzMN7v94O9
PeDpamgZhoHEHYKWfcpvZh2DGMS24E/nM/sFvJ8CDEQauQODZM3C1TqX1ynQex0ShFE063xm2ebC
cmy7M5RvJjRfE3/WufKI5X1rOmtvZ1rvr0wbb0fr0c6cvL+yTPHQXLs7031f48XGbBmc8jJdYhpr
e2etdfu9uHPLuzExR2trZ70c1xkF1sJ1nIIRagtXiKJ0pXme3pIDiTg469ucpwDfAPz/Vc423Q7a
ptMnHRZ3ehfkjixpvlyTLuuRw93lUDEATvkteuo05Tw/6HpCE5ZOH7MlY4F1oetgrelj0wV0PHln
wa2ACm6znLFo+timDvXwni6X4KLTx1LscgBeYQY1reAC+UcMCDzfGVO4BW+AW9/2x8yA2802h1s3
8BYjXxDHyD8Q/909+tVhwW/0LHwfxqvpAvyepTqM3D1C3zqARuB0+oKt6S7k6TTbgEbru0cL7t8e
NjRdhfHUuFjyCJ4VGsm7HU27QrfexYIur1cp38Z+iUFtCKWlqQ6B6YegV9ccGz5b9eX7ArkeMT7r
P/YDZjMKxjY+64Exb5h/EUDAT00vuRmaA88l2lu24ox880rra1c0Wm1j8jcgbbiE+ycJ5oO3z9UI
+ZJxrZ/dAtgbfRv2MxpnesbSEBChh7oGwhy9u0eDfUoTUPlG5rTpxDOSm4sCAkK3Ob9IqO8jjAax
4CFACGmUpQc/zJKI3k6DiN1c0ChcxXoI82bTpcg9F3+3zfIwuNVV/ppmCYXUuWD5nrG4ZGpZyQ0x
QJCIr/iDPFc0mZooIWKk70WMTkeGIe/B3GxqjuFxxHIg13FKnEQfWCi4mINAZByksjZykoEuroEi
p6tDjRe8Vkpqg6BiQLkTWnabTZ1yZGoCRcaj0CcSZPSBhp8U1gdX7TUcCp25dyz1wBYirVnKDw97
1mODmY5lCKeSUUc8C64taruuIR2scGmZdI4UMZ2asi64H7Hxw3RrHjFGYxELIU54FmKBmkKCpnm4
Yxd8x9Ig4vvpOvR9FivRyWAZ5reHkpwuACJQF7QNcoiyVMBvgDB5zjdwIW2D8ha2MUcoQuEbC8hh
14r5/FfTmOddMUXvcCrSewhVn91MTfBas2bYZUQ3SRf16Lu7fd8BswL8AKxeTDmw3CoMAD7nnFe5
pYFIPYhcqxFECjCF/WK8tHy77rAjwWWRx6X7h7GQRWjayDMqW564lEyepX1Nx6SWcxIkObvJdZ8t
IfsLmGIes9LiJigDNerEv8dFtJXCXojUuqY+mNog6COoL0lXC9q1HKtvjs2+N+4Dgj2p13SNrnE4
EwgRUyRW/WmeQt5KoD+J87MeC9Zxy1B7PPYnE+rXhRJ6Sfh14WXjAmHrVBQptuv2i78DY9wTVo2S
0iCrNPRl8rGUyaOEDGLswpKiYHgiNjCV7WkaHxpmCwKPGadp4nFg+O44KBAXstY08yeu7QRn7FHa
rAC/gAnKq+1ad4/+esP8kJLukU/2DhJrJTFmUiGyMlPAl9tM34VZuIhYnzbvD3ybixJs18QPggs1
rPMggH5iKnMW9rJqFh1aVJlbal5kVyJL88E7iPER4PChQ/qHkZxBHYm2mziD4E4Yzbt23wzSnjSK
0ww3zFvAcAld5eG+7PvhlC0RR8ntIwJsa3ofMIlllXOTtX2oSeWdBFJBlxz3HPWiUHtFpJu1Vctj
OFuhuSOteT5TCbPw6KDE1FXyjcIMOGFbJ4NmCUDhi1h062EEpPeEAoclVviLUD7n1w4WHiw24gqL
0Wm9UXNPFyzgKTsUbQbN87SLawQ97l3cU3Uwbi6EXyJ+MkBEjlbZX1yfKfPHWkpnqNusSMTHqbeB
HlxBJ9RobGpWdoRjYG75RbAeJZOmeD8jpchstzgc98F3j5bcZwfZtGK0POMxTEmzvvaMwtIY89AV
j6Ev3cCnaAKbrbPNRqwqQ9gOemfRx9WrvkgZvZ6KTx2WunePAujcIaEXMSAbFNsq5b8nlDABiXIo
mkxlhXN5c6TypshO5xMS5KE72aUVSohQFJ2tKfrKeiNUNBjiAcAq+p/WjS82sbBYO+4UxGsfEWyI
51G7dm+f2myHlQCEHk764lPAzzUcJYMfaBpSfblNsc7/ePhgcD0Wizr14vm6pJ+GIbx+VJ10kQfv
rY5qZYNo6rgwmuJHlexAgiQNl+woq9/JLK6enawTjxK4JINAqmXxe1O25LyNyoptyYpdW5OJ7nR8
HK8nZQOW8XL1fjlU22C42IV//HBHoB3OspmG2mrzR4RcSiDwEm5qFLiA0uQwPMA9l2JDRSs3VDQi
DCu9aqbl6ZZp88va/oqGNGp/RVyn8Lqnya0MTS1etOH8Uu2GaB+xs1JykQ1jg0vLPZUryxrAMwdv
17pVsZTNN7LE3ZUChdpmn4RrCHidIifCvIIuphWm4NQKs4gucLfrCxjZ0hXCRtWm12D4a7GBhptw
5Xbc/L//4Z/+89//5b/+8d8uh7SiLXbQqr1PUg+1mZYI3i/iFZT/tXh1CPJUZoXAL4SD9bA2/5pl
OYFskUEMk3fvvn3x1dtXr7989w5wANJ5U23pX+g8eJOB2fEtxQ7zoAJBeI8axsSoNV1p4oFbjwyN
JCnLWLpjT7IEeH2FiWSm3VyF/vdXFBJdBMF03uNWhd2spU1dt/BB5K+R25k2MbXCIV2jcsjRBC1c
kLq2oDWNihh8syT2GsQTSzIel7SeU2Ns1WlNd6w42xX1qMZ5VKe2rImi9kpqpy6H06AeSUHcUaVh
jbVp2nVqW/GeTCrWbk1ss0E8OhXbvVdsxzEla7fS0auxdhtQG5K1bZTEo5pdTMdoUI+ljvborGFM
u6GjZxb4OZXYNSVBqjo1CCZ4V4jUU5ZpNyAZmdJHRhUi9riinjQQGbmOIHZq/jSpsbYaDjWaKNbm
WfwmDeKxJ4knFSI4Swl2A5CJAnvsneU8lmluVYsi0zKpNapFkW7KOPIqezle3csa9nIkpKZ13hWc
hiuYpkRp4p13yYa3m56lWFcGGNUUdxoGMJGn8IRKkLptx41AspW3WzUda+ZyGypanqlYWy1YTySx
V4kxriULFK8edmMJn2efta1pNMPOUE7WQkXHNk8ynOfel+EchfXYfpizayiT1wO6Bt5RPKvkOapi
zqsRTxoh53nSLq53lhjdpx5F4AECvPOxjzm1HkamUnF0Fo9xI4zGY1UfzPPouc364J5GqHMcoY2g
Uy0H4dgV5vDqYFwvZLryfLNyuHqYNCvIR5M6xoOkKgWYrvMgaVFJbfdhrrZzUu3upS2lHT9M63jt
aUdKNWf0MGCG15625PswZLYrq9Z48jCpZZ/W5ftoVTy0orVVEJuj9nw/htY228vguO1p3Ycxc1SC
GtmtSU33YdUc1zwpdffS2qovce32fFvQuvaodQyXtC2C2DOMth7pFXm0BantfSzXNj5WsG1FW/Bt
4Y8l3za0htHadz3LaU9byNCG1hm3jomRwsF7OPOOlLgtSL2RlHbSwsPG47akhaxtSJWsbQRQsorC
0lLYNrSjwhPa0Bbe2EaGQl7bay9DC9pSN/fhFDLyZAoZP1xXR6NJa1LXPemnH2L7UbSm11qzehP7
oLwtSnspg/swDmPbOm4b7yV1nNa1p6S1J61FaFN7Jkb7Tm+sVkGmM2nPtw3tuFhumu1pW8g78T5C
3tHPkPcDtLgwqDYeL9fmvDpZeLlI52cPFwKVJE/mr37+6cABecsYydeMZMuUsbhPtpm83/CtEMIn
1+x2wWnBImPwAYsYlpEFz9dkT2+zweUwUdLQYudvkccaCf2Z5kfl+T6+jyNO/eJkoI5HA/WM5dtk
wG6YRgqC+XN1QQKeku/CGB5kaie0Yk/wG285x/swaTOJIDudBPD93as3yF8hWm6bhzFEpthen2nF
Rr06DQCLtU90/btXX450vdqh/cDsOnJr6lmwLr4KEQfitLPak5FAn20WzPcZXPji60+BCunalr4A
/0AKz8HLXmWRRCAUhPmJJo76yuFo+urV2i43fu+vzb893Somf/4PQhd8m8Pg21e/e/Hu6ikMXj3F
8UJ20yBDYpqkq4TDZ68C4ckEnPOagJ7Zcs15RGKWixFxQiYTnlig1Sd40hFHhLXKXWm1E312Wxq/
12tuwV/RMCYBo/k2ZZl2qih+LwMYrO35tyHbC0jxC+iURxBz9hzCrYgYdVhXBo4glLrEIlRDiA2h
IEh/JphEyNzzjUIlwvOUrlSw0WXKs6yQQTxAfn7KE4RvyZPbIuBBKBWg8kielANPKcNzWsj95lkf
XwxSvgGZWTVMcg6UENssbSflW7ZjKY3gVRAzB2ZLVmJFdxIsfIbZB3EAA+D3gUnWh2zCyH4dLtci
LXHxnWe/DjpQSObAWKQpugGG4QaoGIXXQkQ7EyDvhbc1RT7yjrU1f5OG+DUcCGgJgqQZFeJoCAb3
Yv4CJr4tXIWEGUAF0mJMoiBBmGY5sQ3iywS4mJPv1oA1PsvB3yJIxT5oCDrdFvkW5kVwBbQCEWCK
fs78IoPWARa++yHc30A08pgWjlkQiK8hhQafQswlMNUtoylKKKBJ5l+wDCMLisSnJvjDBpBeD8hv
QDHhKGu+kb4a0E0YYRGSCf5yG80vo3D+TCojPcfEGjWEUXzyTYLq2ZUrZeWjQlbhAIiJfDJEng/5
19NtBm5ROv8ZPV3jnJ6vU/KpKx7UVMx4hAbCL7IyWdA2WDt5EAC3j1TUOKdpIa3QFFjzPfM/Qtm3
Yc4+YNDJvZqak2NVl3yT0Dhkwtg5eBq/JjTA/iBby6wRhCyCWvKHbZhsoHO4X3u3oeI3EKcbkNP/
BfpXF0mzDNaOGWjztzK5qmTQF3mNiFOEgWhzfLKNaZ5DqIEweDYA5sVMAmmBifBNIhoPyGsMQsBP
ZJDQZxIQFZVZIyZFJCcY0yJCBSE0cyzclW0T1l0xC42w+xF5AajpLWJIfKiUYZSpPmuDMZ9xHssI
V0noJd/jpCIZ5mUq4pFyjCgk8pwT9I1a2d6h8OoXIVhkRPclYxPAPXnR0uavY5V6RebdUxAOJk0x
b/alN2wTkT0BmVfPheKIKNwVXSOO3cPfLvkX0BXNp4DsqP2UKT0Kl9fIXrnWB7g72vxZQf0EfUhV
FRCRl1otGIIr9GH3NrgF/8shwqvwfypOlglq9dOa0gj1UxM0jY+aJl0dZsbjGiIioY3JIF9iAV0C
G/BCrA/sBoNDCANC5TySN4B+WBozhOIAjQKUAAo9BN3IGvKUxtfwQNia41fgfbLC8zyx8C26YvES
A1rAuc1AFIzmbYK/aYLeaYdBkV0fT6aitCypPMhBN/DZ55xAoa/9vGhAXuJJHPALnCFlgm8o/KYS
iXRN08IQ+y2ASHuDKpRr4OGhMq1sQe+rsbILFG2ABsLU/VSkDoEToYnItxt6zfDnXfGKiZgV1Ur+
cOvXWl/AV7rY90xE8oB8XYsaYKVUZbK5RqUhCNNMeg+qWPSsvwlTthfgbSHlxIz56p0KzDIXoIii
K885r62FkmMNC94gTy68s+jMjqW/4iKHBZz85Y9/T77aYnt5C7mmUAkmzOtHN+Ae7Yjn9fQsXMXI
mcFqMOOlPht6i2lfIVp1MNhL1QMBnaC+eDjr/mC87+GVJbQQxWt8J9ed4OtwoQQbkO9RwQy6QF+2
h2IFmWMnJDPkNUvK+ZQfqRgF4OrdP+q4kM3SuVjFc9tnmiXphaUZUrJIAQyMGUzcEgUwrxZmcQfx
22xEv1ZMynwNIS/Oz+BSuyEUtG9hBjjzRHV+MNNf/vSvwpgQsFvwm5syeMRMInBhpZMJ2t8ylgji
7rM1lFnWw+yhxoXpxUVle9J94a9Y70NteV1jCFyfM+kbJY6QnJtrrqaGV7jvECjnV5CXASSXFV1c
xfYG4vePMNHJOhrryAL8oQ/FGZbcRK1M020sMowwLM1rBsW4kTsPat1Riy7Ibrg6wCyZrDHNrnme
JTwXixeV69Jy2Uh9KLhgkpTmmIeLLHKJkTE/+kHi5VCMtgVTzAO5KdyF6TaDvBMxiEGUorZWRYCa
eD4p31AgSr+HFIx9Dd2CjvBMrqDvzdPP1gysIFATYghX2uBv+Zic9+3LJ7rlemRHoy2DwghKiyIS
o4FgoZuLhKKauT9saYqKxKys+ZC+hJkwQvEVdrNk4leqqkYnJ42bilIpWSnU6bLq9Oxoswh8rfJ6
hossVKXI0KnyM5GcqoBEt4EquBULRdHhSs3Eghvfr0FAugqX3kDtN9QZqZ0E4KLQZQQnRAGwRRSu
GpNnkBMQoTeAXAJeh14s3WnJ0hzMFxF9TbO1MAl+4A99BR+YG6aue9kjWRTEwLt38jkethMDZX8o
Dz7P//zP9ROIuGWC8aZcRLW6hYfIVSYES7HMXuO6G5YDmzATBUI2myCEYv5IWbG+h6V+DdoNtrGI
vG7QO4DdyHYW0124wogaYLF8AvDnff/c6HNo3y7CoDssqs6XX5Ou+/vBT97vB73hAGtWd9v76ac6
QTn8+eef4LDn/PTd6+/g8wb+PvnqahgWBL3eIej2LlIGC/L4DqbxP//cH+CRbajLm9ls1lFcOzi+
YvnLcLV+gbGU3H6LXpH1zg93f+gUXNQOV6ffWYQ5LmPgas/3ntP5sTfAgKrg2fUOqOrfGl1Q8NNC
vd3giBWquxsobiikbYF8n+wGgm2vByrd9X7oiF/mdn6s2PcOd/Cgfo/GWMx8vtyKxRpo8iJiePn0
9pXf7fhRp3exGIiNyE6bjcgOUIeQZ9OXX199Meuc33bsV3uOGAZyp7Fzca8UkPA7vYEI/oE6yz7r
4PHwD7wTAMdeXRTR4UCHj21X1mjLzstT9hudu95F7XfN4N1fvv5///4/4t8f9OyPdKn/PTcUib1s
o4ot3lx6qFxfNPfomy4p2hyxUE1gOQW52j920qE6rz+U/3eL/wGZzNii7kIAAA==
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
H4sIAAAAAAAC/41TXU8TQRR97v6KG3gBtLstfoA8YUDjEzZaI0ZMM3an7cbtzmZ2pDS1CWhjCEWD
UaTBVjGpgZg+NNhEHvhFnel/8O52GypWMZvsbu6cOXPuPWfGwaAibaSJaRaNBf+dsWwKMBGX1Zb8
0pJv2mqr2dtozYGq1rs/T2RlRx5ugKrU5XEFLoF6vd1t1w1Zbar9jvxal+/r0HtbU42OOlyf1Dwr
6xBbj5vMtgk3qfdMT7M8lLQIp6uUezTlcrZWhPj0jB7DJz43G5uNaWVNKxQKo7eZFoecEK43Zxjn
AKXn3CqDS3meONQRPs0IivmnDAvgEpEDo//f/xhT52WF0DN18dmrN2KIYkzAFBirhBsodFiHFvEn
mPIoRyItkqPEpNw/NrIcXWCOQF3RZNGl0buusJjjgcM8x8pkEHCPZijnlEcTzLbSRVyJ8rAUbL/N
Sf5s3+KtpUdapIz9WI4niG3jMf2eTFZwbEaCfsLzhzADEYuW5zLP8smACEHSuXw4s3F4aDlI4sFy
wpgB1aiBqn0CebItG6dqv60O1uXWB7iTTCbug9prd4/b6Deo3U2QOwegNhH/eVN97AQ+AaYCuu2K
rB71dofCIb+dgvzRUXstUM1tHeTLmjw68ReQW34/ku92+j4HBIiUryqaX/jT98sQ1v8Smnlmm9Cf
RIrTLF1z4QEaFL2ZxY5hbNDtUhImrq3oL66v6I9j8SeTYzg+4ph4HwIC38N/Gh+Zd0mWom1ihBGY
rAK3BHIFIAMZ9ZzI27jyW2AGjl2YlhC3gMbRAMuZ7UfGE4zTIBih+NLF4P+5Vldi0z5rWfsFJmoO
DTQEAAA=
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
