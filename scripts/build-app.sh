#!/bin/sh
# Builds a debug Wholdit.app and prints where it is.
# With Xcode it uses the real project. Without it, it builds the same sources
# with the Command Line Tools, which is good enough to try the app.
set -e
cd "$(dirname "$0")/.."
xcodegen generate --quiet
if xcodebuild -version >/dev/null 2>&1; then
  xcodebuild -quiet -project Wholdit.xcodeproj -scheme Wholdit -configuration Debug -derivedDataPath build build
  scripts/sign-local.sh build/Build/Products/Debug/Wholdit.app || echo "Not signed with the local certificate, so macOS will ask for permissions again after every build." >&2
  echo "build/Build/Products/Debug/Wholdit.app"
  exit 0
fi
ROOT=$PWD
WORK=build/no-xcode
APP=$WORK/Wholdit.app
mkdir -p "$WORK/Sources" "$APP/Contents/MacOS" "$APP/Contents/Resources"
ln -sfn "$ROOT/Wholdit" "$WORK/Sources/Wholdit"
cat > "$WORK/Package.swift" <<P
// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "WholditApp", platforms: [.macOS(.v12)],
    dependencies: [.package(path: "$ROOT/WholditKit")],
    targets: [.executableTarget(name: "Wholdit", dependencies: ["WholditKit"], exclude: ["Info.plist", "Resources"])])
P
swift build --package-path "$WORK" --product Wholdit
cp "$(swift build --package-path "$WORK" --show-bin-path)/Wholdit" "$APP/Contents/MacOS/Wholdit"
sed -e 's/\$(EXECUTABLE_NAME)/Wholdit/; s/\$(PRODUCT_BUNDLE_IDENTIFIER)/dev.wholdit.Wholdit/; s/\$(PRODUCT_NAME)/Wholdit/; s/\$(PRODUCT_BUNDLE_PACKAGE_TYPE)/APPL/; s/\$(DEVELOPMENT_LANGUAGE)/en/' Wholdit/Info.plist > "$APP/Contents/Info.plist"
cp Wholdit/Resources/AppIcon.icns LICENSE "$APP/Contents/Resources/"
codesign --force --options runtime --sign - "$APP"
scripts/sign-local.sh "$APP" || echo "Not signed with the local certificate, so macOS will ask for permissions again after every build." >&2
echo "$APP"
