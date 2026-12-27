#!/bin/bash
# Compiles the vector icon LinjalApp/Linjal.icon (open it with Icon Composer to edit it) into Icon/.
# Needs Xcode 26 or later. The result is kept in the repository, so building the app does not need Xcode.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
mkdir -p "$ROOT/Icon"
xcrun actool "$ROOT/LinjalApp/Linjal.icon" --compile "$ROOT/Icon" --app-icon Linjal --platform macosx \
  --minimum-deployment-target 13.0 --output-partial-info-plist /dev/null --errors --warnings > /dev/null
echo "$ROOT/Icon"
