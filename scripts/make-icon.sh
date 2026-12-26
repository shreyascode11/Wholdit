#!/bin/sh
# Draws the app icon from Plunk's shapes and saves it as Wholdit/Resources/AppIcon.icns.
# Run it after changing PlunkShapes.swift or AppIcon.swift.
set -e
cd "$(dirname "$0")/.."
SET=$(mktemp -d)/AppIcon.iconset
mkdir -p "$SET"
APP=$(scripts/build-app.sh | tail -1)
"$APP/Contents/MacOS/Wholdit" --icon "$SET"
iconutil --convert icns --output Wholdit/Resources/AppIcon.icns "$SET"
echo "Wholdit/Resources/AppIcon.icns"
