#!/bin/bash
# Packs Linjal for a GitHub release and updates the Homebrew cask to match.
# The version is CFBundleShortVersionString in LinjalApp/Info.plist.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(plutil -extract CFBundleShortVersionString raw "$ROOT/LinjalApp/Info.plist")"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

"$ROOT/scripts/build-app.sh" "$STAGE/Linjal.app" > /dev/null
[ -d "$STAGE/Linjal.app/Contents/PlugIns/LinjalControls.appex" ] || { echo "A release needs the Control Center buttons: install Xcode." >&2; exit 1; }
mkdir -p "$ROOT/dist"
ZIP="$ROOT/dist/Linjal-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "$STAGE/Linjal.app" "$ZIP"
cp "$ZIP" "$ROOT/dist/Linjal.zip"   # the same file, with the name the website links to
SHA="$(shasum -a 256 "$ZIP" | cut -d' ' -f1)"
sed -i '' -e "s/^  version \".*\"/  version \"$VERSION\"/" -e "s/^  sha256 \".*\"/  sha256 \"$SHA\"/" "$ROOT/Casks/linjal.rb"
echo "$ZIP"
"$ROOT/scripts/make-dmg.sh"
echo "Publish release v$VERSION with exactly these two files and dist/Linjal.zip, and copy Casks/linjal.rb to the Homebrew tap."
