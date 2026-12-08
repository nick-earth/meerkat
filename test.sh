#!/bin/sh
# Runs Meerkat's checks (Tests/main.swift) with the app's own code: ./test.sh
# Needs build/Meerkat.app (./build.sh) for the signature checks. The newest published Meerkat.zip is downloaded from
# GitHub so updates are also checked against a real signed, notarized release; without network those checks are skipped.
set -e
cd "$(dirname "$0")"
[ -d build/Meerkat.app ] || ./build.sh
B="$(mktemp -d)"
trap 'rm -rf "$B"' EXIT
for f in Sources/*.swift; do [ "$(basename "$f")" = main.swift ] || cp "$f" "$B/"; done
cp Tests/main.swift "$B/main.swift"
swiftc -swift-version 5 -target "$(uname -m)-apple-macos15.0" "$B"/*.swift -o build/meerkat-test
ZIP=""
if curl -fsSL --max-time 60 -o build/published.zip https://github.com/nick-earth/meerkat/releases/latest/download/Meerkat.zip; then ZIP=build/published.zip; fi
build/meerkat-test "$B/work" $ZIP
