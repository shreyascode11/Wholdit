#!/bin/sh
# Makes the files people download: build/release/Wholdit.dmg, and Wholdit.zip with the same app
#   scripts/release.sh --check   build and check only. Needs no Apple account
#   scripts/release.sh --free    also needs none: signs with this Mac's own certificate, so Apple doesn't know the app,
#                              and people have to allow it once under System Settings, Privacy & Security
#   scripts/release.sh           also signs and notarizes. One-time setup: a Developer ID certificate, and
#                              xcrun notarytool store-credentials wholdit-notary
set -e
case "$1" in ""|--check|--free) ;; *) echo "Unknown option: $1" >&2; exit 1 ;; esac
cd "$(dirname "$0")/.."
OUT=$PWD/build/release
APP=$OUT/Wholdit.app
PROFILE=wholdit-notary
fail() { echo "✗ $1" >&2; exit 1; }

IDENTITY=-
if [ "$1" != "--check" ]; then
  [ -z "$(git status --porcelain)" ] || fail "There are uncommitted changes. Commit them first, so the release matches the source."
fi
if [ -z "$1" ]; then
  IDENTITY=$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: .*\)"/\1/p' | head -1)
  [ -n "$IDENTITY" ] || fail "No Developer ID certificate on this Mac. It comes with the Apple Developer Program. To release without Apple, use --free. To only build and check, use --check."
fi

rm -rf "$OUT" && mkdir -p "$OUT"
echo "Testing the release version…"
scripts/test.sh -c release -Xswiftc -enable-testing > "$OUT/tests.txt" 2>&1 || { grep -E 'error:|✘' "$OUT/tests.txt" | head -20; fail "The tests don't pass. All of it is in $OUT/tests.txt"; }

echo "Building…"
xcodegen generate --quiet
xcodebuild -quiet -project Wholdit.xcodeproj -scheme Wholdit -configuration Release -destination 'generic/platform=macOS' \
  -derivedDataPath build/release-work build
ditto build/release-work/Build/Products/Release/Wholdit.app "$APP"
BIN=$APP/Contents/MacOS/Wholdit
strip -S -x "$BIN" 2>/dev/null # leaves out where the source was on this Mac. Has to come before signing
if [ "$IDENTITY" = "-" ]; then codesign --force --options runtime --sign - "$APP" 2>/dev/null
else codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP"; fi
# The same certificate every time, so that a permission stays valid when people update.
if [ "$1" = "--free" ]; then scripts/sign-local.sh "$APP"; fi

echo "Checking…"
for arch in arm64 x86_64; do lipo -archs "$BIN" | grep -qw $arch || fail "Doesn't run on $arch"; done
codesign --verify --deep --strict "$APP" || fail "The signature is broken"
codesign -dv "$APP" 2>&1 | grep -q 'flags=.*runtime' || fail "Hardened Runtime is off"
if codesign -d --entitlements - "$APP" 2>/dev/null | grep -q 'get-task-allow'; then fail "Has the get-task-allow entitlement"; fi
# Every byte, because `strings` skips the part with the symbols.
if grep -qa -- '--snapshots' "$BIN"; then fail "Contains debug code"; fi
if grep -rqaF "$HOME" "$APP"; then fail "Contains a private path"; fi
# CFNetwork is needed to ask the website for the newest version. A test checks that only UpdateCheck.swift uses it.
if otool -L "$BIN" | grep -qE '/Network\.framework|WebKit'; then fail "Links a networking framework it doesn't need"; fi
[ -f "$APP/Contents/Resources/LICENSE" ] || fail "The license is missing"
VERSION=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")
grep -q "^## $VERSION" CHANGELOG.md || fail "CHANGELOG.md says nothing about $VERSION"
echo "✓ Wholdit $VERSION runs on Apple Silicon and Intel, and passed every check"

if [ "$1" = "--check" ]; then scripts/disk-image.sh "$APP" "$OUT/Wholdit.dmg"; echo "✓ The disk image has the same app"; echo "Not signed for other Macs, so don't share this build."; exit 0; fi

if [ "$1" = "--free" ]; then
  ditto -c -k --keepParent "$APP" "$OUT/Wholdit.zip"
  scripts/disk-image.sh "$APP" "$OUT/Wholdit.dmg"
  echo "✓ $OUT"
  shasum -a 256 "$OUT/Wholdit.dmg" "$OUT/Wholdit.zip"
  exit 0
fi

echo "Asking Apple to notarize it. This can take a few minutes…"
ditto -c -k --keepParent "$APP" "$OUT/upload.zip"
xcrun notarytool submit "$OUT/upload.zip" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
spctl --assess --type execute --verbose "$APP"
rm "$OUT/upload.zip"
ditto -c -k --keepParent "$APP" "$OUT/Wholdit.zip" # again, now with Apple's ticket inside
scripts/disk-image.sh "$APP" "$OUT/Wholdit.dmg"
echo "✓ $OUT"
shasum -a 256 "$OUT/Wholdit.dmg" "$OUT/Wholdit.zip"
