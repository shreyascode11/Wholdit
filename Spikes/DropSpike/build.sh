#!/bin/sh
# Builds DropSpike.app next to this script. Then: open Spikes/DropSpike/DropSpike.app
set -e
cd "$(dirname "$0")"
APP=DropSpike.app
mkdir -p "$APP/Contents/MacOS"
swiftc -swift-version 5 main.swift -o "$APP/Contents/MacOS/DropSpike"
cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>DropSpike</string>
<key>CFBundleIdentifier</key><string>dev.unstick.dropspike</string>
<key>CFBundleName</key><string>DropSpike</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSRemovableVolumesUsageDescription</key><string>To test reading a drive that you drop here.</string>
</dict></plist>
P
codesign --force --sign - "$APP"
echo "built $APP"
