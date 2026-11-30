#!/usr/bin/env bash
# Catture senza aprire finestre: build web + Chrome senza finestra (agent-browser) + server che salva le immagini.
# Uso: tools/capture.sh "<parametri URL>" [timeout s]   es. tools/capture.sh "shot=build/shots/titolo.png&mute&fresh"
# Esporta la build solo se manca o se CAPTURE_EXPORT=1.
set -uo pipefail
cd "$(dirname "$0")/.."
Q="$1"; T="${2:-90}"; PORT=5261; SES=pixelish-capture
if [ ! -f build/web/index.html ] || [ "${CAPTURE_EXPORT:-0}" = 1 ]; then
  mkdir -p build/web && godot --headless --path . --export-release Web build/web/index.html >/dev/null 2>&1
fi
unset AGENT_BROWSER_HEADED
python3 tools/capture_server.py $PORT &
SRV=$!
trap 'kill $SRV 2>/dev/null; agent-browser --session $SES close >/dev/null 2>&1 || true' EXIT
until curl -s -o /dev/null localhost:$PORT/; do sleep 0.3; done
rm -f build/.capture_done
agent-browser --session $SES set viewport 960 540 1 >/dev/null
agent-browser --session $SES open "http://localhost:$PORT/?$Q" >/dev/null
for i in $(seq 1 "$T"); do [ -f build/.capture_done ] && break; sleep 1; done
sleep 1
if [ -f build/.capture_done ]; then echo "ok ($Q)"; else echo "TIMEOUT ($Q)"; agent-browser --session $SES console 2>&1 | tail -5; fi
