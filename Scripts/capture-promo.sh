#!/bin/bash
# Records the adverts from the real panel with invented sessions, 1920x1080 and
# 1080x1920, a full and a short cut of each, into build/promo. Needs ffmpeg, Chrome and Python with Pillow.
#
# The recording is DemoScript.promo in DemoCapture.swift; titles, pointer and
# camera are in make-promo.py. The music is synthesised, so it carries no licence.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

"$ROOT/Scripts/bundle.sh" debug >/dev/null
VOIDBAR_CAPTURE_DIR="$WORK" VOIDBAR_CAPTURE_PROMO=1 VOIDBAR_CAPTURE_ACCENT=blood \
    "$ROOT/build/VoidBar.app/Contents/MacOS/VoidBar" -AppleLanguages "(en)"

for cut in full approve; do for shape in wide vertical; do
    python3 "$ROOT/Scripts/make-promo.py" "$WORK" "$ROOT/docs/assets/src/promo-bed.m4a" "$ROOT/build/promo" "$shape" "$cut" &
    pids+=($!)
done; done
for pid in "${pids[@]}"; do wait "$pid"; done
