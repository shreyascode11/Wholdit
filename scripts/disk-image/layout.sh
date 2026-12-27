#!/bin/sh
# Only after a change to background.html or settings.py: draws the background again, and has the places of the
# icons written down in DS_Store. scripts/disk-image.sh then uses both, and needs nothing but macOS.
#   scripts/disk-image/layout.sh <any Wholdit.app>
# Needs Google Chrome, and dmgbuild (python3 -m venv <folder>, then <folder>/bin/pip install dmgbuild) in $DMGBUILD.
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
APP=$(cd "$1" && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
for scale in 1 2; do
  "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --user-data-dir="$WORK/chrome$scale" --no-first-run --hide-scrollbars --allow-file-access-from-files \
    --force-color-profile=srgb --force-device-scale-factor=$scale --window-size=640,420 --screenshot="$WORK/$scale.png" "file://$HERE/background.html" 2>/dev/null
done
tiffutil -cathidpicheck "$WORK/1.png" "$WORK/2.png" -out "$HERE/background.tiff"
"${DMGBUILD:-dmgbuild}" -s "$HERE/settings.py" -D here="$HERE" -D app="$APP" Wholdit "$WORK/Wholdit.dmg"
mkdir "$WORK/disk"
hdiutil attach "$WORK/Wholdit.dmg" -mountpoint "$WORK/disk" -nobrowse -readonly -quiet
cp "$WORK/disk/.DS_Store" "$HERE/DS_Store"
hdiutil detach "$WORK/disk" -quiet
