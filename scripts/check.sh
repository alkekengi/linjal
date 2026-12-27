#!/bin/bash
# Quick checks that need no Mac: texts, links and syntax. CI runs them on every pull request.
set -euo pipefail
cd "$(dirname "$0")/.."

python3 scripts/check.py
for file in site/*.js web/demo/*.js; do node --check "$file"; done
shellcheck --severity=warning scripts/*.sh
echo "All good."
