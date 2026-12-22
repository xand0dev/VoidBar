#!/bin/bash
# Re-records the README walkthrough and Usage tour, the panel stills, and the
# link previews
# from the real panel views, filled with invented demo content.
#
# Needs ffmpeg. The capture runs a debug build with VOIDBAR_CAPTURE_DIR set;
# see Sources/VoidBar/App/DemoCapture.swift. Nothing is read from this Mac's
# media, clipboard, or settings.
#
# Usage: Scripts/capture-demo.sh [en|uk]   (default: en)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LANGUAGE="${1:-en}"
case "$LANGUAGE" in
  en) SUFFIX="" ;;
  uk) SUFFIX=".uk" ;;
  *) echo "usage: capture-demo.sh [en|uk]" >&2; exit 1 ;;
esac
command -v ffmpeg >/dev/null || { echo "ffmpeg is required" >&2; exit 1; }

# VOIDBAR_ASSETS_OUT sends the README media elsewhere, for recordings that
# must not replace the committed ones.
ASSETS="${VOIDBAR_ASSETS_OUT:-$ROOT/docs/assets}"
mkdir -p "$ASSETS"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

"$ROOT/Scripts/bundle.sh" debug

echo "==> capturing ($LANGUAGE)"
VOIDBAR_CAPTURE_DIR="$WORK" \
    "$ROOT/build/VoidBar.app/Contents/MacOS/VoidBar" \
    -AppleLanguages "($LANGUAGE)" -AppleShowScrollBars WhenScrolling

# Optional: keep the per-tab stills for design reviews.
if [ -n "${VOIDBAR_GALLERY_OUT:-}" ]; then
    mkdir -p "$VOIDBAR_GALLERY_OUT"
    cp "$WORK"/gallery/*.png "$VOIDBAR_GALLERY_OUT"/
    echo "==> gallery: $(ls "$WORK"/gallery | wc -l | tr -d ' ') stills"
fi

echo "==> encoding"
# GIFs for the README: only the changed rectangle of each frame is stored,
# which is what keeps a mostly still panel small. MP4s at full resolution go to
# build/media for posts and launch pages; they are not committed.
MEDIA="$ROOT/build/media"
mkdir -p "$MEDIA"
for scene in panel-tour limits-tour; do
    ffmpeg -v error -y -f concat -i "$WORK/$scene.ffconcat" \
        -vf "fps=30,scale=trunc(iw/2)*2:trunc(ih/2)*2,format=yuv420p" \
        -c:v libx264 -preset slow -crf 14 -tune animation -movflags +faststart -an \
        "$MEDIA/$scene$SUFFIX.mp4"
    # The GIF is made from the MP4: video encoding smooths the aurora's
    # gradients, which the GIF palette then needs far fewer bytes to hold.
    # It starts with the panel already open, so the first frame says something
    # while the GIF loads or where autoplay is off; the loop is unchanged.
    ffmpeg -v error -y -i "$MEDIA/$scene$SUFFIX.mp4" -filter_complex "\
[0:v]split[x][y];[x]trim=start=2.4,setpts=PTS-STARTPTS[x1];[y]trim=end=2.4,setpts=PTS-STARTPTS[y1];\
[x1][y1]concat=n=2:v=1,fps=12,scale=800:-1:flags=lanczos,split[a][b];\
[a]palettegen=max_colors=96:stats_mode=diff:reserve_transparent=0[p];\
[b][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle" \
        -loop 0 "$ASSETS/$scene$SUFFIX.gif"
done

# Stills of the panel for the README and website, cropped to the panel.
if [ "$LANGUAGE" = en ]; then
    crop() { ffmpeg -v error -y -i "$1" -vf "crop=1400:524:${3:-160}:0" -q:v 2 "$ASSETS/$2.jpg"; }
    for pair in 92-home-calm:overview 16-agents:agents 91-agent-journey:agent-journey \
        15-usage:usage 02-media:media 03-sound:sound 04-shelf:shelf 05-clipboard:clipboard \
        06-snippets:snippets 07-calendar:calendar 08-timer:timer 09-translate:translate \
        10-notes:notes 11-teleprompter:teleprompter 12-monitor:monitor 13-weather:weather 14-tasks:tasks; do
        crop "$WORK/gallery/${pair%%:*}.png" "${pair##*:}"
    done
    ffmpeg -v error -y -i "$WORK/gallery/00-collapsed.png" -vf "crop=860:90:430:0" -q:v 2 "$ASSETS/island.jpg"
    # Link previews are rendered from docs/assets/src/social-card.html.
    "$ROOT/Scripts/render-social-card.sh"
fi

for file in "$ASSETS"/panel-tour$SUFFIX.gif "$ASSETS"/limits-tour$SUFFIX.gif "$MEDIA"/*$SUFFIX.mp4; do
    echo "    $(basename "$file") $(( $(stat -f %z "$file") / 1024 )) KB"
done
