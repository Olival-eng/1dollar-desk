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
base64 -d <<'B64' | gunzip > "$ROOT/index.html"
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
B64
chmod 755 "$ROOT" "$ROOT/download"; chmod 644 "$ROOT/index.html" "$ROOT/download/1dollar-desk-setup.exe"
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
