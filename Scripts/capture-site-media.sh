#!/bin/bash
# Records the website's media from the real panel with invented demo content:
# re-runs capture-demo.sh (README stills, GIFs, link previews), then trims the
# stills to the panel's edges for site/media/panel. Needs ffmpeg and Chrome.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/site/media"
mkdir -p "$OUT/panel"

"$ROOT/Scripts/capture-demo.sh" en >/dev/null

for name in overview agents agent-journey:journey usage media:music sound shelf \
    clipboard snippets calendar timer translate notes teleprompter monitor weather tasks; do
    ffmpeg -v error -y -i "$ROOT/docs/assets/${name%%:*}.jpg" \
        -vf "crop=1396:520:2:0" -q:v 3 "$OUT/panel/${name##*:}.jpg"
done
swift "$ROOT/Scripts/make-icon.swift" "$ROOT/Resources/AppIcon.icns" "$OUT/icon.png" "$OUT/icon-small.png"
cp "$OUT/icon.png" "$ROOT/docs/assets/icon.png"

for file in "$OUT"/*.png "$OUT"/panel/*.jpg; do
    echo "    $(basename "$file") $(( $(stat -f %z "$file") / 1024 )) KB"
done

# The link previews show the still that was just replaced.
"$ROOT/Scripts/render-social-card.sh"
