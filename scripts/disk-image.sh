#!/bin/sh
# Packs an app into a disk image: a window with the app, an arrow, and the Applications folder.
#   scripts/disk-image.sh <app> <file.dmg>
set -e
APP=$(cd "$1" && pwd)
OUT=$2
LAYOUT=$(cd "$(dirname "$0")/disk-image" && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/disk" "$WORK/look"
ditto "$APP" "$WORK/disk/Wholdit.app"
ln -s /Applications "$WORK/disk/Applications"
cp "$LAYOUT/DS_Store" "$WORK/disk/.DS_Store"
cp "$LAYOUT/background.tiff" "$WORK/disk/.background.tiff"
# The name of the disk has to stay the same, or the background isn't found.
hdiutil create -quiet -volname Wholdit -srcfolder "$WORK/disk" -fs HFS+ -format UDZO -ov "$OUT"
# What people get has to be the same app, byte for byte.
hdiutil attach "$OUT" -mountpoint "$WORK/look" -nobrowse -readonly -quiet
trap 'hdiutil detach "$WORK/look" -quiet; rm -rf "$WORK"' EXIT
diff -r "$APP" "$WORK/look/Wholdit.app" && codesign --verify --deep --strict "$WORK/look/Wholdit.app"
[ "$(readlink "$WORK/look/Applications")" = /Applications ]
