#!/bin/bash
# Renders the README banner and the art for social channels from
# docs/assets/src/channel-art.html with headless Chrome. The banner is
# committed; the channel art goes to build/promo/channels.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CHROME="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
OUT="$ROOT/build/promo/channels"
mkdir -p "$OUT"

render() { # width height output options
    "$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
        --allow-file-access-from-files --virtual-time-budget=1500 \
        --window-size="$1,$2" --screenshot="$3" \
        "file://$ROOT/docs/assets/src/channel-art.html#$4" >/dev/null 2>&1
    echo "    $(basename "$3") $1×$2"
}
render 1600 520 "$ROOT/docs/assets/banner.png" "u=430px&shift=40px 0 0 0"
render 1024 1024 "$OUT/avatar-1024.png" "class=plain&shift=60px 0 0 0"
# YouTube crops to the middle 1546×423 on phones; the notch would be cut off.
render 2560 1440 "$OUT/youtube-banner-2560x1440.png" "u=400px&class=nonotch"
# The profile picture covers the lower left corner on X and LinkedIn.
render 1500 500 "$OUT/x-header-1500x500.png" "u=330px&shift=0 0 20px 180px"
render 1128 191 "$OUT/linkedin-cover-1128x191.png" "u=150px&class=nonotch&shift=0 0 0 220px"
