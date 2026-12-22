#!/bin/bash
# Renders the link preview card (docs/assets/src/social-card.html) with
# headless Chrome: 1200×630 for the website's Open Graph / Twitter image and
# 1280×640 for the GitHub repository's social preview.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CHROME="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
SRC="file://$ROOT/docs/assets/src/social-card.html"

render() { # width height output
    "$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
        --window-size="$1,$2" --screenshot="$3" "$SRC" >/dev/null 2>&1
    echo "    $(basename "$3") $1×$2"
}
render 1200 630 "$ROOT/site/media/og.png"
render 1280 640 "$ROOT/docs/assets/social-preview.png"
