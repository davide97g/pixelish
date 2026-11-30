#!/usr/bin/env bash
# Screenshot di controllo (titolo + punti dei livelli giocati dal replay), senza finestre. Uscita: build/shots/
set -uo pipefail
cd "$(dirname "$0")/.."
CAPTURE_EXPORT=1 tools/capture.sh "shot=build/shots/titolo.png&shot-at=4&mute&fresh"
for spec in "0:4" "0:12" "0:18" "1:16" "1:28" "2:22" "2:28"; do
  L="${spec%%:*}"; B="${spec##*:}"
  tools/capture.sh "start&replay&level=$L&skip=$B&shot=build/shots/l$L-b$B.png&shot-at=2.5&mute&fresh"
done
