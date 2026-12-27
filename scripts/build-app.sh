#!/bin/bash
# Builds dist/Linjal.app with the Swift compiler alone. With Xcode it also adds the Control Center buttons.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TARGET="${1:-$ROOT/dist/Linjal.app}"
BUNDLE_ID="${BUNDLE_ID:-io.github.alkekengi.linjal}"
# macOS remembers Control Center buttons by build number: it must change every time.
BUILD="$(date +%Y%m%d%H%M%S)"
VERSION="$(plutil -extract CFBundleShortVersionString raw "$ROOT/LinjalApp/Info.plist")"
XCODE="${XCODE:-/Applications/Xcode.app}"
WORK="$(mktemp -d)"
APP="$WORK/Linjal.app"
trap 'rm -rf "$WORK"' EXIT

FLAGS=(-O -swift-version 6 -parse-as-library -target "$(uname -m)-apple-macos13.0")
cd "$WORK"
swiftc "${FLAGS[@]}" -emit-module -emit-library -static -module-name LinjalCore \
  "$ROOT"/LinjalCore/Sources/LinjalCore/*.swift -o libLinjalCore.a
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp -R "$ROOT"/Translations/*.lproj "$APP/Contents/Resources/"
cp "$ROOT/Icon/Linjal.icns" "$ROOT/Icon/Assets.car" "$APP/Contents/Resources/"
swiftc "${FLAGS[@]}" -I . -L . -lLinjalCore "$ROOT"/LinjalApp/*.swift -o Linjal
# macOS picks the look of menus from the SDK an app was built with. Declaring 15.5 keeps the classic,
# lighter menus instead of the glass ones.
vtool -set-build-version macos 13.0 15.5 -replace -output "$APP/Contents/MacOS/Linjal" Linjal 2>/dev/null
sed -e 's/$(DEVELOPMENT_LANGUAGE)/en/' -e 's/$(EXECUTABLE_NAME)/Linjal/' \
  -e "s/\$(PRODUCT_BUNDLE_IDENTIFIER)/$BUNDLE_ID/" -e 's/$(PRODUCT_NAME)/Linjal/' -e "s/\$(BUILD_NUMBER)/$BUILD/" \
  "$ROOT/LinjalApp/Info.plist" > "$APP/Contents/Info.plist"
# Control Center buttons: need Xcode to build and macOS 26 to run.
if [ -d "$XCODE" ]; then
  sed "s/io.github.alkekengi.linjal/$BUNDLE_ID/" "$ROOT/Controls/Controls.entitlements" > "$WORK/Controls.entitlements"
  DEVELOPER_DIR="$XCODE/Contents/Developer" xcodebuild -quiet -project "$ROOT/Controls/Controls.xcodeproj" \
    -target LinjalControls -configuration Release ARCHS="$(uname -m)" PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID.controls" \
    CURRENT_PROJECT_VERSION="$BUILD" MARKETING_VERSION="$VERSION" SYMROOT="$WORK/controls" OBJROOT="$WORK/controls/obj"
  mkdir -p "$APP/Contents/PlugIns"
  cp -R "$WORK/controls/Release/LinjalControls.appex" "$APP/Contents/PlugIns/"
  mkdir -p "$APP/Contents/PlugIns/LinjalControls.appex/Contents/Resources"
  cp -R "$ROOT"/Translations/*.lproj "$APP/Contents/PlugIns/LinjalControls.appex/Contents/Resources/"
  codesign --force --sign "${SIGN_ID:--}" --entitlements "$WORK/Controls.entitlements" "$APP/Contents/PlugIns/LinjalControls.appex"
else
  echo "Xcode not found: building without the Control Center buttons." >&2
fi
codesign --force --sign "${SIGN_ID:--}" "$APP"
codesign --verify --strict --deep "$APP"
# Swap the whole bundle: writing into one that is running would crash it.
mkdir -p "$(dirname "$TARGET")"
rm -rf "$TARGET"
mv "$APP" "$TARGET"
echo "$TARGET"
