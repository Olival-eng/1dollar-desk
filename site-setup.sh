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
H4sIAAAAAAAC/6VcS5PjRnK+z68oY6QguSZIvPnobq7ntVbHqqUJtaTVru2YKAIFEm4QgACQbA6j
r7745gj75D/gg8MXO3zfn7JHh/0fnFlVAAt8TGO0ComNR1ZW5pfPKhZ1/RdB6pe7jJFluYpnL67x
D4lpsrjRWKLhA0YD+LNiJSX+kuYFK2+0dRnqY616nNAVu9E2EdtmaV5qxE+TkiVAto2CcnkTsE3k
M53f9KMkKiMa64VPY3ZjIo8yKmM2M9+mcUzzt6x4IDr5oWCEJjvy/g2hBYlCEpVky3JGduk6L66H
Ykxj/oAVfh5lZZQmigivSBGtspiRnK3SkhGgeijTjGR5usjpakqipChpHMMEfQIjWA7zktu38BmQ
jBbFNs2DPr+DqQkFEYB3wvySBSh8HCUPwDu+0WgMgxNaMo0scxYKDB9ScXejLcsyK6bDoRlwPVGO
gZ+uhi2YgCGeYcKSARquySvy03pgQEs6jVZ0wYbFZvGXj6u4/6X9Bi4JXCbFTQc5A+PtdjvY2oM0
XwwtwzCQuEPQsq/Tx5uOQQxiW/Bv50v7HYzPAQYijNyBh2TJosWyFNc50HsdEkZxfNP50rLNueXY
dmcoRma0XJLgpnPnEcv70XSW3sa0Pt6ZNt6OlqONOfl4Z5n8pbl0N6b7UeHFxswPT3mZLjGNpb2x
lrr9kd+59d2YmKOltbG+GquMQmvuOk7FCLWFK0RRuNKszHdkT+IUnPW+THOAbwD+f1uyVbeDtun0
SYclnd4VeSI+Lf0l6bIe2T9dDyUD4FTu0FOneZqWe13PaMby6UvmMxZaV7oO1pq+NF1AxxN3Ftxy
qOC2KBmLpy9t6lAP76nvg4tOXwqx6wcwhBnUtMIr5B8zIPACZ0zhFrwBbgM7GDMDblfrEm7d0JuP
Ak6cIP+Q//P04lf7efqoF9HHKFlM5+D3LNfhydML9K09aAROp8/Zkm6iNJ8WK9Bo+fRinga7/Yrm
iyiZGld+GsO7SiNxt6F5l+vWu5pT/2GRp+skqDFQHqG0NNchMIMI9OqaYyNgi74Yz5HrEePL/ssg
ZDajYGzjyx4Y85EFVyEE/NT0ssehOfBcot2zRcrID7daX7uj8WKdkL8GaSMf7l9lmA/u38on5BuW
av1iB2Cv9HXUL2hS6AXLI0CE7lUNuDl6Ty8G25xmoPKjyGnTiWdkj1cVBISuy/Qqo0GAMBrEgpcA
IaRRlu+DqMhiupuGMXu8onG0SPQI5i2mPs89V3+/Lsoo3Okyf02LjELqnLNyy1hSM7Ws7JEYIEic
LtJneS5oNjVRQsRI3/IYnY4MQ9yDudnUHMPrmJVAruOUOIk+sFBwPgeByNgLZW3kJAKdXwNFSRd7
hRcMqyW1QVD+QLoTWnZdTJ36ydQEiiKNo4AIkNEHGn5SWR9ctddwKHTm3rHUA5uLtGR5un/es14a
zHQsgzuViDriWXBtUdt1DeFglUuLpHOkiOkoyrrgfsTGD9NVPGKMxiIWQpylRYQFagoJmpbRhl2l
G5aHcbqdLqMgYIkUnQz8qNzta3I6B4hAXdA2LCHKcg6/AcKUZbqCC2EblLeyjTlCESrfmEMOe5DM
Z7+aJmnZ5VP09qcifYRQDdjj1ASvNRXD+jFdZV3Uo+9utn0HzArwA7B6NeXAcg9hAPA557zKrQ1E
1CByrUYQScAk9vOxbwW26rAjzmVeJrX7RwmXhWvayDMyW564lEietX1Nx6SWcxIkJXss9YD5kP05
TEmasNriJigDNerEv8dVtNXCXvHUuqQBmNog6COoL8kXc9q1HKtvjs2+N+4Dgj2h13SJrrE/Ewgx
kySW+rbMIW9l0J8k5VmPBeu4dai9HAeTCQ1UobheAn6de9m4Qtg6FUWI7br96r+BMe5xq8ZZbZBF
HgUi+VjS5HFGBgl2YVlVMDweG5jKtjRP9g2zhaHHjNM08TI0AnccVohzWRXNgolrO+EZe9Q2q8Cv
YILyarvW04u/WrEgoqR75JO9vcBaSoyZlIsszRSm/rrQN1ERzWPWp837fboueQm2FfHD8Eo+1tMw
hH5iKnIW9rJyFh1aVJFbFC+yDyIL88EYxPgIcPjQIf3Dk5JBHYnXq6SA4M4YLbt23wzznjCK0ww3
zFvA0Ieucn8p+346ZQvEUXL7iADbmt4nTGJZ9dxkae8VqbyTQKrosuOeQy0KyhCebpaWksdwtkpz
R1jzfKbiZknjvRRTl8k3jgrghG2dCBofgMKBWHTVMALSC6GQwhIr+rNQPufXDhYeLDb8CovRab2R
c0/nLExztq/aDFqWeRfXCHrSu7pQdTBurrhfIn4iQHiOltmfX58p88daCmdQbVYl4uPU20APrqAT
ajQ2ipUd7hiYW/4sWI+SSVO8X5BSRLab74/74KcXfhqwvWhaMVrepAlMSYu+9obC0hjz0F2aQF+6
gk/eBDZbZ5uN2KEMYTvonUUfV6/6PGf0Yco/dVjqPr0IoXOHhF7FgGhQbKuW/0IoYQLi5ZA3mdIK
5/LmSOZNnp3OJyTIQ0+iS6uU4KHIO1uT95VqI1Q1GPwFwMr7n9aNLzaxsFg77hT4sM8INsTzqF27
2Kc222EpAKH7k774FPBzDUfN4G9oHlHdX+dY5/9u/8ngeskXdXLg+bqkn4YhDD+qTjrPgxero1zZ
IJo6Loym+HFIdiBBlkc+O8rqTyKLy3cn68SjBC7IIJCULH4xZQvO67iu2Jao2MqajHen4+N4PSkb
sIwXq/frodwGw8Uu/AmiDYF2uChuNNRWm70g5FoAgZdwo1DgAkoTj+EF7rlUGypavaGiEW5Y4VU3
WpmvmTa7VvZXNKSR+yv8Oofhnia2MjS5eNGGs2u5G6J9xs5KzUU0jA0uLfdU7ixrAO8cvF3q1oGl
aL6RJe6uVCgom30CriHgdYocD/MDdAk9YApOLTGL6Rx3u76GJ2u6QNio3PQaDH/NN9BwE67ejpv9
3z//6//817//77/85/WQHmirHbTD3idRQ+1Gyzjvd8kCyv+SDx2CPAezQuBXwsF6WJt9z4qSQLYo
IIbJhw8/vvvu/vbbbz58AByAdNZUW/gXOg/eFGB2HCXZYR6UIHDvkY8xMWpNV5p44NYjQyNZzgqW
b9irIgNe32EiudEe76Lg93cUEl0MwXTe4xaV3Szfpq5b+SDy18juRpuYWuWQrnFwyNEELVyRujan
NY0DMfhmTew1iCeWYDyuaT1HYWyptKY7lpztA/VI4TxSqS1rIqm9mtpR5XAa1CMhiDs6aKiwNk1b
pbYl78nkwNpVxDYbxKNTsd2LYjuOKVi7Bx09hbXbgNoQrG2jJh4pdjEdo0E9Fjrao7OGMe2Gjp5Z
4eccxFaUBKlUahCM8z4goqYs025AMjKFj4wOiNjjA/WkgcjIdTixo/jTRGFtNRxqNJGszbP4TRrE
Y08QTw6I4Cw12A1AJhLssXeW81ikuYUSRaZlUmukRJFuijjyDvZyPNXLGvZyBKSmdd4VnIYrmKZA
aeKdd8mGt5ueJVkfDDBSFHcaBjCRJ/eEgyCqbceNQLKlt1uKjoq53IaKlmdK1lYL1hNB7B3EGCvJ
AsVTw24s4PPss7Y1jWbYGdLJWqjo2OZJhvPcSxnOkViP7ec5u4Y0uRrQCnhH8SyT5+gQc55CPGmE
nOcJu7jeWWJ0HzWKwAM4eOdjH3OqGkamVHF0Fo9xI4zGY1kfzPPouc364J5GqHMcoY2gky0HSbEr
LGHoYKwWMl16vnlwODVMmhXks0kd41lSmQJM13mWtKqktvs8V9s5qXYXaWtpx8/TOl572pFUzRk9
D5jhtaet+T4Pme2KqjWePE9q2ad1+RKtjIdWtLYMYnPUnu/n0Npmexkctz2t+zxmjkxQI7s1qek+
r5rjmiel7iKtLfsS127PtwWta49ax3BN2yKIPcNo65FelUdbkNre53Jt42MV21a0Fd8W/ljzbUNr
GK1917Oc9rSVDG1onXHrmBhJHLznM+9IituC1BsJaSctPGw8bktaydqGVMraRgApKy8sLYVtQzuq
PKENbeWNbWSo5LW99jK0oK11c59PISNPpJDx83V1NJq0JnXdk376ObafRWt6rTVTm9hn5W1R2msZ
3OdxGNvWcdt4kdRxWteemtaetBahTe2ZGO07vbFcBZnOpD3fNrTjarlptqdtIe/E+wx5R79A3k/Q
4sLgsPF4vTRnh5OF1/N8dvZwIVAJ8mx2+8tPBw7IPWOkXDJS+DljSZ+sC3G/StdciIA8sN08pRWL
gsEHLGJYQeZpuSRbuisG18NMSkOrnb95mWgkCm60IK7P96XbJE5pUJ0M1PFooO5nmV6wcp0N2CPT
SEU0eysvSJjm5HdRAi8KuRt6mILgt95ino9R1nYiTno6EeD8h9v3OIdEtt4+jxKIUL7NfqNVG/by
VICylXt+Wj6l/nikXsWt+haEn4XTzipNfuIykS7C//7b++8YDXbEMowJ+eN/Ex9snSbxjswVs5Iy
xXd0nq5L8uHDT+8/3L3+8IHcve4dLJVx1MKoPNHMkV9FHMl2GKrsfuN5AG324+kWsjr//e0f3lUS
4PNKsREZEtPAD5N0bUufg4+jkp6Dlz0kvQ25wxPw4QcCmBT+Mk1jkrCSP+EHaQrusBWyfYIHIvEJ
N2a9eS03rM/uXuPXf82d+jsaJSRktFznrNBO9cavbwCSpT37MWJbLjV+T52nMYSmPYOorAJLnukV
8cUJhS4Jj+gIQogrCNKfiTkeWRe+eDiI8DanCxmT1M/Toqhk4C+QX5CnGcLnp9muygsglIxjcXJP
yIGHmeE9reR+/6aPA8M8XYHM7PAYfYwmkAJY3k7Ke7ZhOY1hKIhZAjOf1VjRjQAL32GSQhzAAPi1
YVb0Iekwsl1G/pJnr5R/NdpXQQcKwRwY82xGV8AwWgEVozAsQrQLDvKWO19T5CPvWFqz93mE39aB
gBYnyJpBwk+QYOzPZ+9g4l3lKiQqACqQFuMXBQmjvCiJbZBA5Mn5jPxuCVjjuxL8LYaMHYCGPIRl
/MK8CC6HliMCTNHPWVAlWhVg7rufwv09BGea0MoxKwL+bSXX4AsIvwym2jGao4Qcmmz2NSswsiC/
fGGCP6wA6eWA/AYU446yTFfCV0O6imKsVaIOXK/j2XUczd4IZYTnmFjKhvAU3/yQoXr2wZWK+lUl
K3cAxES8GSLP5/zr9boAt6id/4yernFOz29z8oXLXygqFmmMBsLvuwpR91ZYYtMwBG6fqahxTtNK
Wq4psE63LPgMZe+jkn3CoJOLmpqTY1X9dJXRJGLc2CV4WvpAaIhtRLEUWSOMWBwQ9vM6ylbQYFzW
3m2o+APE6SrCcvTL9T9cZM2SqZxG0Gb3IrnKZNDneY3ww4Yh74YCsk5oWUKogTB4hADmxUwCaYHx
8M1imgzItxiEgB/PIFHABCAyKotGTPJIzjCmeYRyQuj5WLSpyzCkEzELjbFJ4nkBqOkOMSQBFM4o
LmQ7tsKYL9I0EREuk9BX6RYn5cmwrFNRGkvHiCMijkNBe6nVXSAKL384gkWGN2kiNgHck4GWNvs2
kamXZ94tBeFg0hzzZl94wzrj2ROQuX3LFUdE4a5qLvHZBf52zb+CrupROWRHXapI6XHkPyB76Vqf
4O5oszcV9Sv0IVlVQMS01mrOEFyuD7vYB1f8r4cIr8T/NT+AxqnlL3BqI6iHK2ieHPVQujzzjKc6
eERCG1NAvsQC6gMb8EKsD+wRg4MLk2DPFosbQD+qjRlBcYBGAUoAhR6CrkQNeU2TB3jBbZ3iN+V9
ssBjPwn3LbpgiY8BzeFcFyAKRvM6w58+Qe+0waAoHo4nk1Fal9Q0LEE38Nm3KYFCr/wKaUC+wgM7
4Bc4Q84434j7zUEk0jVNC0PstwAi7Q0OoayAh2fPtLojvVRjRRfI2wANhFH9lKcOjhOhGc+3K/rA
8FdgyYLxmOXVSvy+69dan8NXu9jvGY/kAfleiRpgJVVlohFHpSEI80J4D6pYtbC/iXK25eCtIeUk
jAVyzAHMOhegiEHAu/NUWTJlxxpWvEGeUrTzsjM7lv4u5TksTMmf/uGfyHdrbC93kGsqlWDCUj3h
AfdoRzzWpxfRIkHODBaNRVrrs6I7TPsS0UMHg72UGgjoBOdVoHHOFyjVQhK8GtytEqFrDKyeUAOJ
cfWi+jog+MjNij6GNgF/XkPV5ZwSaLQrG/GBK+53VduKR15Vmc6HpHCo7xUT/vS+kk6ge2FBNSC3
Jb4UCIqip1YEWEp/qgpV7Wq2w2xUteC81UOVcU1Qd3ciUGQSug0byxs04lx0g+eSEZ5fP9MNijCr
jZSTeQ6qY1LAyiTMDMJqUZF0UL3VikNQTcoCDbGpzhHhlkNDqIKDD11sJltbmOlP//gfHE9uwcqs
9UwcDFjKFZz2t4xlnLj7Zgl9BOthepTPuW/zi4Nzk+67YMF6n1p3qBpDZgpSJpy/xpGWR4vKpoZ3
uP8SyuiWkNfeJ9ZNXVzS9wb8d6Aw0ck+AhbKOWTlPnQfHyOsoSJdrhPu3tywtFQMiolB7MDIhZWS
PiB94/IHy0C2xDqyTMsiS0u+OpPJPK/XxTSAjgJMktMSC02VJq8x9GdHP8y8HvKnbcHk80DyjTZR
vi4gscYMkgxKoSzGEaAmnq/qERJE0fpAjcGQoWvQEd6JHYOLhejNkoEVOGpcDO5KK/xNIxPz3n/1
Srdcj2xovGYQwaA0r5IJGghW8iXPmLJb/XlNc1QkYXVTA/mZmwlLJw5hjz7jv9aVTUh20pnKKBWS
1UKdrhtPz9A2q9z3snAVuIpEVaoSlEs/4/nyEJDoNlDm13wlzFt4oRnfUcDxCgSkK3HpDeSGispI
bpUAF4kuIzghCoA9MHfVhLyBnMA3oAC5DLwOvVi4k8/yEswXE31JiyU3CX7gD545H5gbpla9jAMz
O7MLhLudgumHD2IYnkXkD07H/fReJf/p/dkROEScJJ/98d/UI524uYSBK31NLgoqVxMVAKKu2pBY
4g4FLJxWUcHrmGjLQRvJ/IV0h+pHud1wnfC47fb2UdgdVkJ/8z1x/3YwHGBd7iZ0Ey0wQgfYXbxa
4An+3h58hMxvgtRf88XWgpXvYoaXr3e3QbcTxJ3e1XzAtxw7z285doA2giSSf/X93dc3nQsbjJ2r
i/NB5ur0BtyLB/Jw+k0Hz3t/YkwYlTBGmZb3IlCjsUEqGg3UofoOFIY/r2FVdg+pxQd0uh3+s6ML
Ujw99bq9K+XHzEN5/nko/m8B/w9sF6agPkAAAA==
B64
base64 -d <<'B64' | gunzip | fill > "$ROOT/old.html"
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
fctAKicew+tuZvBX7j9tDPXW2w0AAA==
B64
# 게시판(board-setup.sh) 연결은 지금 웹서버 설정에 있는 포트 그대로 둔다. 아직 게시판이 없으면 링크와 연결을 빼고, 나중에 board-setup.sh 가 넣는다
BOARD=$(grep -Eo 'reverse_proxy[[:space:]]+@board[[:space:]]+[^[:space:]]+' "$CADDYFILE" 2>/dev/null | awk 'NR==1{print $3}' || true)
[ -n "$BOARD" ] || sed -i '/href="\/board"/d' "$ROOT/index.html"
chmod 755 "$ROOT" "$D"; chmod 644 "$ROOT"/*.html "$D"/1dollar-desk-cpp-setup.*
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
