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
H4sIAAAAAAAC/+1cW3Mbx5V+569oQ7EAeHGbKy4k6PVFtVZV5KSirF0bx1ENgQExqyEGNRiQlCBW
UQqtpSUmpiLSomRSpstyKHnpXYiibbpWeslPySNn8B/2nO6ewQwAilCSl63alEXO5fTpc/nOpZs9
mXqtalWcK02d1J05c3piCn8RU2vMlmOXrRg+0LUq/JrTHY1U6prd0p1yrO3U0oWY/7ihzenl2Lyh
LzQt24mRitVw9AaQLRhVp16u6vNGRU/Tm5TRMBxDM9OtimbqZQF5OIZj6tOCe3vf/XLf/UPXu/Wo
d32fpIl7+5H7zRH55TvuN8+Je+MQrryDLffL51NZNiYyf1VvVWyj6RhWIySCt/LI+2mrt7l1/GyX
nH/Xu79M3J9W3O6ye7Da2zpy99aI9/ATd/cbIHGfHBK3u+F+tU28e93jg667vuXe2iDH3RX39uPe
Jjz+Yv344AkJhOzdfEp6Gysw4vjHI/fhY1THNBqXia2b5ZhmOrrd0Bw9Ruq2XgusSu/KsbrjNFul
bFaoWqap2SD/5UzFmsuOwURvnMZEb2TQlVFeRsUKBlY1RysZc9qsnm3Nz/7T4pyZel16By4JXDZa
5ThyBsYLCwuZBSlj2bNZMZfLIXGcoK/fthbL8RzJEUmE/+KvS+dgvK1XHMLcHoeHpK4bs3WHXdtA
r8ZJzTDNcvx1URJmRFmS4lk2sqk5dVItxy+oRFQ/EOS6Oi+IVy8IEt7m6/l5oXj1gijQl0JdmReU
qyFeekGv1IZ5CQoRcnVpXqynpav0TgnuCkTI18V58b1CmFFNnFFk2WeE2sIVWpGBa3oi+wbxPj/y
Pj8sEYAU4tPbve7tHAKMVr3t54ghwAKnSQGQbvKn7tGau/Pce9D1dpf56+PuMgFYHX//Hb/xNgFp
68TdBFRuXYeHpPfHLWDu7S0jKhPHB8ve7z8lcO0e/oe3AwN2t737R8kMkH8RmcG7t+6tbLufrRAA
8fHBGjl3UaHjEPAby+SN7ESi1m5UMFxIIkk6E4TMazYxSZk02qY5CfdGjSSyH7159mMKustWNuPo
LSdhWhUNh2VaumZX6kkYTBz7CvzEN+ZFx7IBVfDWOe/oc4k4jo6nSPyyFU9OkiUCoyt1ktBh3BLg
0mnbDXgM83EmIEGE0WyE0RALLuhrJjl7lryWnbGcaxVbWzCvtZpGVbevtcy23bx2RXeMa1WtPZc1
mBYNbd6Y1WCKTLul22/NQrYATXDy7O9A1SEqnLwN4pBr10h07M9Db6iS5E36m5RIXG/EfUsC63KZ
PkmSwIS23jS1ip6I83gF9SaWkgn4OZX1ETfVcq5gsivZluV00umm1tTt0hm9ous1cTKdhvAunREU
CCeV3YlwS2MLbluOrpulM5Imayrea5UKaFo6w3AePIAhek4TxNok8jd1IFCrckGDW0gfcFuVqgU9
B7dzbQdulZo6k69S4gbyr9H/LU280ZmxFtMt46rRmC3NWJCP7DQ8WZpA5TqgEWSp9IxeBwNadqk1
BxrVlyZmrOqVzpxmzxqNUm6yYpnwzteI3QE0E1S35OSMVrk8a1vtRjWwQegRSqvZ6VlbqxqgV0Io
5Kr6bIqNp5ZLktzrqTPVmi7pGmSH3OtJiP5FvTpZg5pREtTmYlbIqAqJXdRnLZ386/lYKnZBM2fb
DfIvIK1Rgfu3mk1TJxff5U/I+7oVS7WugLHn0m0j1dIarTQgwwCLaJ2wBtQdyaWJzIKtNUHlRVYW
S0U111yc9E1AtLZjTTa1ahXNmCMivAQTQiXW7U7VaAFmrpRqpr44qZnGbCNtwLytEvpRtyf/vd1y
jNqVNC+BpVYTAAY2dxZ0vREwFcXmIsmBIKY1a53Kc1ZrlgSUEG2UXqBJvZTP5dg9uFsvCQV4beoO
kKdxSpwknRFRcDoHgVTaYcpKyIlVBnoNFI422wnxgmGBpBIISh9wOKFn262SHDwpCUDRskyjSpiR
EQMRnPjeB6gmI4BCMCcHpc5IVKS6blud05F1JqcLspijoGJRR1QRrkVNUpQcA5gPaValBhQR5JCy
CsCPSPhDUEKIKKCziIgmblotA1NHCSo65JB5fdKa1+2aaS2U6ka1qje46CRTMZwrnYBcmwETgbqg
bc2BKLOp+XMgjONYc3DBfIPy+r4R8iiCj40ZSFqXOfPpN0oNy0nQKZKdYZGuQqhW9cWSAKgVQo6t
mNpcM4F6pJT5hZQMbgXzg2HT/pQZUemHAZhPHoUqJXAQCQeRIkaCiBuM236mUBGrUhiwecplxmkE
8DcaVBaqaSTP8Gw5BCmWPAP/CrKgifJQkDj6opOu6hUoZ9RMDauhBx4XQBloaobwXfCjLRB2kqbW
ulYFV+cIYgT1JfbsjJYQZTElFISUWkiBBZNMr1IdodEZEQimzknE8FvHhrzV1GxQaSRiwTtKEGpn
CtViUauGhaJ6MfOnKcoKvoXFYVGY2IqS8v9lcoUk9arZDBwyaxtVlnxE7nKzSTIAPZ06njpapbGB
qWxBsxudiNtqNVXPDaeJM7VcVSnUfItTWUOaVYuKJNdG+CPwmW9830xQXiVFXJr45zm9amgkMYDJ
ZIfZmkuMmZSKzN1UsyrtVnreaBkzpp7Sovcdq+3QEiyFxK/VJvnjtFWrQadVYjkLl0N8lrRjNVlu
CaFI6ovM3Adj0MYDBocfaUj/8MTRoY6Y7blGC4K7qWtOQkoJNTvJnCJHww3zFjCswDKkc1L2fXnK
ZhZHyaUBAmxrki9xiSgGc5O61AlJpQ4Fkk/XHOw5wkUhNISmm7oYymM4m6+5zLw5OlNRt1hmh4uZ
5snXNFrACds6FjQVMBQOxKIbDiMgPSEULFilG3+XlUfhWsbCg8WGXmExGq43fO7SjF6zbL3jtxma
49gJXFSmG8nJE6oOxs0kxSXajwUIzdE8+9PrEWV+UEsGhrDP/EQ8mHoj1qOtdrSxCXlZpsDA3PJ3
mXUgmUTF+xtSCst2M53BPnhpomJV9Q5rWjFa3rEaMKXWSsXe0VoVDfPQBasBfekc/KRNYLR1lvS8
3i9D2A6qI62/AE/SM7auXS7Rn2nNNJcmatC5Q0L3Y4A1KJIYyH9CKGECouWQNpncC6PyZp7nTZqd
RickyENLrEvzlaChSDtbgfaV4UbIbzDoCzAr7X/GbnyxiYVl3mCnQIe9QrChPQfatRP71Gg7zAUg
WmeoLx42+KiGI2DwkWYbWrrStrHOf9x5aXCdoYs6PnB0XUoPhyEMH6hOaZoHT6yOfGWD1kzjwqiE
P/rJDiRo2kZFH8jqSyyL83dD68SBBM7IIJBCWfzElM04t82gYousYofWZLQ7LQzG61DZgGU8W71P
ZflOKi524VfVmCfQDrda5RhqG5ueIGSKGQIv4SZEgQuoGHsML3CTzt+BiwU7cDFCHctQVY45dluP
TU+FNuRiSMM35Oi1DcPVGNv7ivHFSyw7PcW3z2KvsBUXcGENY4TLmJtwF0QxA+9kvK2nxT5L1nwj
S9yO860wuF/MbJYFow2bj8Z6334NrW9YQDY3nKnN4B6pv5sDttP4Vmkm+ybfAYv1t8ZJOIzKsSYd
EmzmTWW1/nh/L5YEm7fT5xqz0APUKVkW5On7FqLfFw4WxcDykzVU8NYRcQ9WvN0VcunSB+d+dfH8
L96/dAkMAuTTUdUZ0BBFeNPS2RYfZ4kJkRuCwog/xgwZi2KqqAK+87kYadp6S7fn9bdaTeD1K8wo
5djiBaP6bxc0yHgmRNVo6M36DhQrkqYoPhiRf4xcKceKQsxHppLrIzNfRFf7pIpEaYVcnxhAGhCr
EeKiyBgXAlpVDjEWw7SCUuCcpT51PsQ5H6YWxSKnVgNqOSyHHKHOM0GUfF/DEGtBkMLUEuddLPZZ
KyGxhQhxflhs5USxZVlgrJW+jmqItRIxdY6xlnIBcT7kF0HORagLTEcpP9IxghTRURV8+8l9sUNK
glRhahCM8u5bJJy7BClikrzAMJLvW0Qq9KmLEYvkFZkSyyE8FUOsxQig8kXOWhhpv2KEuKAy4mLf
IjhLYOyIQYrc2AV1JOcCy3ezoSgSREET86EoSgssjtS+v2Q1jLKIv2RmUkEcDQU5AgVBYFYqqqMh
GUG7oIqcdd8B+ZDicsQBAvKkSOgLEvZtIRJIEke7GNIx5C4loqKoCpy1OAbrIiNW+2IUQskCxQuH
XYGZT5VG+lbIRcMux0E2hoqyJAxlOFU5KcPJ3NYF6XTOSo67PBzQIeMNxDNPnvl+zKkh4mIk5FSV
+UVRRxIjfMJRBAigxhsd+5hTw2EkcBXzI+1RiIRRocDrgzDaekq0PijDESoPRmgk6HjvQSxsDx0Y
mimEC1maI1/oAy4cJtEK8sqkcu5UUp4CBEU+ldSvpJJyOldJHqp2J9IG0hZOp5XV8WnzXDU5f7rB
cur4tAHf000mKaxqFYqnk4rScF0+iZbHw1i0Eg9iIT8+31ehlYTxZZCV8WmV020m8wSVl8YmFZTT
VZMVYajUnUgr8b5EkcbnOwatIuXHjuGAdowgVnO5cRGp+nl0DFJJfVWu42DMZzsWrc93DDwGfMeh
zeXGxq4qyuPT+jKMQysXxo6JPLeDenrmzXNxxyBV80za4hgIKxTGJfVlHYeUyzqOAFxWWljGFHYc
2ryPhHFofTSOI4Mvr6SOL8MYtIFuyukpJK+yFFI4va7m88WxSRVlqJ8+je0r0Qrq2JqFm9hT5R2j
tAcyKKfboSCJg23jiaSyPHbtCWil4tgijFN7irnxO70CXwUJcnF8vuPQFvzlpjA+7RjyFtVXkDf/
N8j7ElpcGPR3IKfqwnT4gOrUjD0dPaMKBIyyOf33nUL97Ln3YCNDevc34J23s0LcZ4fAKEXcvVU8
7XfrETLs3XgEz92723ha1rvbpRS9tTVv5zkeA/S+fo7nFbtfIANvdYueV/z8EDlPZZtcUs3fEJxx
GjFiVMuxqhkcGLUWGqalVf2jpmk8a5pu6U67mdEX9RjxCaY/NBpw3fIePMEjvN6DQzx3eHeb74n2
ZyD4R3E2zVWjOc48lCyY5zfnf4lnK8FQoNbxURcn4BYPttaNBgQt3YIvx/zNfH5iANZxr6XTH55/
P59O9zdrXzJ9GrlFdfVZ+38uoYfmYr4FSJ785Ucw9Ip7sOtubIANRtmEJCQR0NC7dZQiqsyuyPGz
74E22XdNk9qpZjhD6sj8bxMDMvSHhnbC8YBAbHp4J5nKufkCHl08/5tzly68fQn+4UNfEyFHskQQ
SMKXMIlvew/WvBv77o0t0tu8f/z9Ojt1GtEQj7W6e5/2Hq4isCMu8zYplL2VI0BhaP+a71mP3MDG
PwVGN+wB2DCcgP/dW9/EhlXGP+WANerSNAsgGj1HXQwZPD2Le/XwDoOUHe6GAN7ZigYbXqFao8MN
lMHT32v0iK73Vdd7eKe3GQTWCX+S6EvlXl/DOAT+LFiJt/VfIB/FMxOMpxUU2BeRgNm9HTxf7D9x
rz93/7yPkc7YUNEpa/AGcW/ePX7aRUe5AKwb+yggavTDfe/evrvyNT+jjFMfPPZ2j8aWHod/uY8S
4fl4SGcAgcCgD9fBOZiL8BQ9O8aPlvr6J44BPKf88BuWFkGV59swM+YlIPf2lkOW57OgjTG5dV8Q
TJQ3trwNCKfP7nu3t2Fa7s5Rth/AVF2cxkPVEItAeXy0CgKLlKwZjS16EgXzxMw0JHVvZ41IOWpa
kO3bx+7dXY46PP7t7h+6X695W6ts8plp4h0c9u5t0XfXd0BYij2/YjB573g3/4Ca3PLxyyrBLjqh
n5jDlqf4f5lDjrvb3s4Rd4H/mv7tk+lxr0t+JggoILVQc5r67fY+CuT/TQ3LxeYq8QuPt3cHJE4R
CGXvq6f+9xjPnrNz6ne7LICZxdvm9JRpTEdUY/gF7mvLU1l4iQTu3afuVzu9zV2/FiGh9/vrQIO0
UpiWqQS+egKS+WfYAf8PnjCSLE56OlA/ARe93C5KLmQXd2udyvTFBryA6rv1HPBMwP1cK5Tg3ieI
cQzMh3focXxIhvuHHqQ/sKa79xAy3D/cMrkwMdOKgokaBH0EMHoFu/S2ViAGT8FL8STDCMUM6PkI
OADOaR2g7EDsb7DBwYA/XIa85NsMDHZw+GrGUSL6BnaAX9Q+u9v0w5x7NyE8/waz9C+a0VoeOk8R
8ysHSzCpoUSdwuinEKXyh/IDyy84jlVG7+7RQPPlk8AYMPfJ+cH79gX6ALEPhmEj+WwrWEx5isVM
8mwFHkcTEoE+EqQAwifuwSZOdvxsD4MceEHCJFjH/vzCvb0KArC04+dJZj82LsiTlskhZRqEnfmC
1jk2zfpVhK57Z50rgYaAm/BXUrQD9TviIHmAa4Z4ijEOCd63RmozMocSsPUIlQbbnX8XDYTRiIYM
tdfUbgDF3n3Q/Oi0OaVYAMNdpgM6Dr/pGdG4YzXyG3fs7TFi6GAqCnpmFaLg8KUTyiElmRf5nMCs
d2+VprkwM4rE8MrAZzuVRb/4juMG3mVZenMNvy26s+43W9yR4VMomt0Y6C3T/HA4Hn+h2QAEoJ8p
7a6gD7Cb2D+CDEhrue9QdwcXGqT3OWKJynpjH/utcGXcWe59/ikUlIMXXreLv5fZb4iD7e+Pu+vu
Z59AY5PCL6yOuzveyvPeSpflHNrtsDiMYIrPTx0CAfU9ZhzsIbzNWzzPhCCHvcXeOkrJNcF6dv0W
jds/PYI2V6Thd3sXSMJw8VNFyGp4Oi8WtOgndQ8x+oHY5lPaDMBCoLuB/cetR6yQLoMd0HBY3HYI
czlOe3v7+GCXpYk3Y9j10OHbj8Go1IwItq1VH93u6hr2SNgOM3mDHERDGNxEXddPQHy+8No06CcZ
vtAKPWo9zLH+UgByAdrs4AUXlfacm4+P/wfgwGvXwLKySW3gLwshgjF/PzuEADpJrR82GM42gYz8
9eafwBmPADL9QBjUFZ28d514L3CVRfDTt28/4ZnRhwF4d/AwDRYtTOSsuRsIGXj3ZZfnSLqKwWSz
f+LauTk6dgAACH1YbgVTkuOfNtzdR5wLmi+0fgjCCLtFvwGjfbK7vk0N9+0TsPExtF9Iu0uTuXvj
caia9ssazwUj12P0M8NRiQAP2Y9oMRnSMQmEPjNEbjHe54dncdf96MOwZfUyxqztPumiANQ5KMBM
cPapGRGUK8pzYVBybyI+/nr7vylU3Ccb7qeHNOjvHfr5d3sXpsbXid71ffer/SThHUvwkiKK5o0t
2uv2R3j3vobL5Mh4esl6KLANWxD/5Ue2HCbuCoLN+2INJDlhbUwb7fXdYVswxHPFE7jtkKQ22/uU
Nkd+ENLg2ftjkOS2VzDAQJTh3RFwHd7dOATw8eW3t7np/bCJfHt3ntPkx6alPYG/NM+EbNVfyve2
DwGzvc+6EPz/iVG19iXGv7/EwUoLSXvlx5AQdAWailiF94cIoXvr+J3qFB5rnh74nHkqS5/yhEP7
hwcb3sF3KOarOcjtPoW8nvhASrGa+CLVz2ugLzrj7tMkGrW/jAZEANr99fMJ0D25NNEApdPSKvBV
14PVFuT+L1+gvmiurx/Tvg2cCdPQ+Oz7E6r2wy1y8b230qKiQh/7J4z8vg8xqXFBIa9078MDBLjf
6myjT1PB9BQYWG3vfefdXEuAwGB78N93EGtJH6DPvgddULlQTwMZ7P5RgCA/y59k+2j24aHLRBpe
ag8fX46Wz4iuLD0OBAXuW+zjluk3R2HdqfDe7R/8NoRZ0rfgTysQoEFxJwlu4WRmcI9qKxgfDhWc
2t9dBcrB1hKSF3SFPzEc7MNPBDzv6iiUK7rttB3DJOm61qrXDFPv+9H98wplDyKBRD72uUz+TLuj
CxHWWkp/6RIbjqdE6YOgq2dH96f/8mToDC3dBfRxjB3pMI6fHcHsNDzurbo7L7hbaMvaX5aHeyY+
2wTHRHjLlX/gHHyHnqglO/gNers84uPsVHXU03ehh540aomsH8Tv/5oklN9mrqm/zST59+rt5LVr
YYLg8dmzr+FjVb724S8+hJ+L8O+tX13wv/1uJ5PJTi2RnGTfqC/BNNWzZ6sZ/AqhZtlz5XI5zrnG
8fms7rxnzNbPNRzbal75QDPbeis5+nHio7jP5QPdboHu8VR8xnAaeqsFVwvWgirHP05mnLre6Jtn
PtlBVX+XS4CCP/PVm88MsEJ15zOcGwopiSDfa/MZyjaZBJWWkh/F6Tf08Y/77JOdJXgRvkdnzJSr
VqU9B7ZGTc6ZOl6+feV8NRGv4ufqMxm6bx4fZ988DtRGo6Hb7/36ws8D4w3vkuO9vyc+uGMenzxR
nqtGM57M0LSS4R9qlOP47cNLxtQMB8aEhEJs85Xr3sN+84IoH1deXBGylXR8KTkZ+pAfsP/+L/4f
/f9H0P9S3L8izP6x0KQN4N7DoQ67D7woVsPYxCL6aBnu4dedE5Ga5V+pZNn/LdD/AvtJLAInSAAA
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
# 웹서버(Caddy) 설정: 이 서버에 있는 다른 주소(예: pos.1dollardesk.com)의 설정은 그대로 두고 아래 우리 주소만 갱신한다
if [ -L "$CADDYFILE" ]; then CADDYFILE=$(readlink -f "$CADDYFILE"); fi
base64 -d <<'B64' | gunzip > "$CADDYFILE.site"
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
