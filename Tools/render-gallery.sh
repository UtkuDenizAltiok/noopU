#!/bin/bash
# From app/. Local browser profile, local artwork and synthetic captures only.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
browser=${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}
if [ ! -x "$browser" ]; then
    echo 'Set CHROME to your Chrome or Chromium executable.' >&2
    exit 1
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/noopu-render.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
out="$root/docs/assets/noopu"
for file in today.png sleep.png simple-today.png simple-sleep.png; do test -s "$out/$file"; done
render_gallery_image() {
    local name="$1" scale="$2" template="$3"
    "$browser" --headless --disable-background-networking --disable-component-update --no-first-run \
       --disable-sync --disable-extensions --user-data-dir="$work/profile" --window-size=1280,640 \
       --force-color-profile=srgb --hide-scrollbars --force-device-scale-factor="$scale" \
       --screenshot="$work/$name.png" "file://$root/marketing/$template.html" >"$work/chrome.log" 2>&1 || {
          tail -8 "$work/chrome.log" >&2
          return 1
       }
    test -s "$work/$name.png"
    cp "$work/$name.png" "$out/$name.png"
}
render_gallery_image social 1 preview
render_gallery_image hero 2 readme-cover
test "$(wc -c < "$out/social.png")" -lt 1000000
ls -lh "$out"/{social,hero}.png
