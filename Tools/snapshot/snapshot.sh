#!/bin/sh
# Redraws the README pictures in docs/ (panel-dark.png and panel-light.png) from the app's
# own views with made-up servers. Run it after changing how the panel or the meerkats look.
set -e
cd "$(dirname "$0")/../.."
B=$(mktemp -d)
trap 'rm -rf "$B"' EXIT
for f in Sources/*.swift; do [ "$(basename "$f")" = main.swift ] || cp "$f" "$B/"; done
cp Tools/snapshot/main.swift "$B/main.swift"
swiftc -swift-version 5 -D SNAPSHOT "$B"/*.swift -o "$B/snapshot" 2>&1 | grep -v warning || true
"$B/snapshot" docs
echo "drew docs/panel-dark.png and docs/panel-light.png"
