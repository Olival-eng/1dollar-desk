#!/bin/bash
# usage: bash site-setup.sh <installer-download-URL>
set -e
URL="$1"
ROOT="${SITE_ROOT:-/var/www/1dollardesk}"
CADDYFILE="${CADDYFILE:-/etc/caddy/Caddyfile}"
SRC="${SRC_EXE:-/tmp/1dollar-desk-setup.exe}"
WANT="d2fbb6afd207b97f6b8b7ea065a348e4de9bbbbf1383b3242cfb263051e1e5d3"
if [ -n "$URL" ]; then rm -f "$SRC"; curl -fL --retry 3 -o "$SRC" "$URL"; fi
if [ ! -f "$SRC" ]; then echo "ERROR: no installer. Run: bash site-setup.sh <URL>"; exit 1; fi
GOT=$(sha256sum "$SRC" | cut -d' ' -f1)
if [ "$GOT" != "$WANT" ]; then echo "ERROR: checksum mismatch (wrong or incomplete file)"; exit 1; fi
mkdir -p "$ROOT/download"
mv "$SRC" "$ROOT/download/1dollar-desk-setup.exe"
# 회사/학교 방화벽이 .exe 다운로드를 막는 경우를 위한 ZIP 사본 (압축 안에는 같은 exe)
rm -f "$ROOT/download/1dollar-desk-setup.zip"
python3 -m zipfile -c "$ROOT/download/1dollar-desk-setup.zip" "$ROOT/download/1dollar-desk-setup.exe"
base64 -d <<'B64' | gunzip > "$ROOT/index.html"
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
IgAA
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
echo "== SITE DONE =="
