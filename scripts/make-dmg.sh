#!/bin/bash
# Builds dist/Linjal.dmg: open it and drag Linjal onto Applications. Installer/ holds the look of its window.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TARGET="${1:-$ROOT/dist/Linjal.dmg}"
WORK="$(mktemp -d)"
STAGE="$WORK/stage"; MOUNT="$WORK/mount"
trap 'hdiutil detach -quiet "$MOUNT" 2>/dev/null || true; rm -rf "$WORK"' EXIT

mkdir -p "$STAGE/.background" "$MOUNT" "$(dirname "$TARGET")"
"$ROOT/scripts/build-app.sh" "$STAGE/Linjal.app" > /dev/null
ln -s /Applications "$STAGE/Applications"
cp "$ROOT/Installer/background.tiff" "$STAGE/.background/"
[ ! -f "$ROOT/Installer/DS_Store" ] || cp "$ROOT/Installer/DS_Store" "$STAGE/.DS_Store"
cp "$ROOT/Icon/Linjal.icns" "$STAGE/.VolumeIcon.icns"

hdiutil create -quiet -format UDRW -fs HFS+ -volname Linjal -srcfolder "$STAGE" "$WORK/draft.dmg"
# The disk shows the app icon only if this flag is set on the disk itself.
hdiutil attach -quiet -nobrowse -noautoopen -mountpoint "$MOUNT" "$WORK/draft.dmg"
SetFile -a C "$MOUNT"
hdiutil detach -quiet "$MOUNT"
hdiutil convert -quiet -ov -format ULFO "$WORK/draft.dmg" -o "$TARGET"
echo "$TARGET"
