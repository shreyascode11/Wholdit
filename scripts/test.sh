#!/bin/sh
# Runs the WholditKit tests. With only the Command Line Tools installed (no full
# Xcode), Swift can't find its testing plugin by itself, so point it there.
set -e
cd "$(dirname "$0")/.."
# GitHub's computers have few processors. With all tests at once, those that measure time fail there.
if [ -n "$CI" ]; then set -- --no-parallel "$@"; fi
TOOLS=$(xcode-select -p)
PLUGINS="$TOOLS/usr/lib/swift/host/plugins/testing"
case "$TOOLS" in
  */CommandLineTools) exec swift test --package-path WholditKit -Xswiftc -plugin-path -Xswiftc "$PLUGINS" "$@" ;;
  *) exec swift test --package-path WholditKit "$@" ;;
esac
