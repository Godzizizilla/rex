#!/bin/sh
# Builds build/Vouch.app: the SwiftUI app with vouchd bundled in Contents/MacOS
# and the vouch CLI in Contents/Helpers (not next to "Vouch": the file system is
# case-insensitive). Ad-hoc signed so it runs on this machine.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUT=${OUT:-"$ROOT/build"}
APP="$OUT/Vouch.app"

mkdir -p "$OUT"
echo "==> go build vouch, vouchd"
(cd "$ROOT" && go build -o "$OUT/vouch" ./cmd/vouch && go build -o "$OUT/vouchd" ./cmd/vouchd)

echo "==> swift build Vouch"
swift build -c release --package-path "$ROOT/app"
BIN=$(swift build -c release --package-path "$ROOT/app" --show-bin-path)

echo "==> bundle $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Helpers" "$APP/Contents/Resources"
cp "$BIN/Vouch" "$APP/Contents/MacOS/Vouch"
cp "$OUT/vouchd" "$APP/Contents/MacOS/vouchd"
cp "$OUT/vouch" "$APP/Contents/Helpers/vouch"
cp "$ROOT/app/Resources/Info.plist" "$APP/Contents/Info.plist"

codesign --force --sign - "$APP/Contents/MacOS/vouchd" "$APP/Contents/Helpers/vouch"
codesign --force --sign - "$APP"
echo "==> done: $APP"
