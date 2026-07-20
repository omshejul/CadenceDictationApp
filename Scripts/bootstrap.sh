#!/bin/zsh
set -euo pipefail
for tool in xcodebuild xcodegen xcrun; do
  command -v "$tool" >/dev/null || { echo "Missing required tool: $tool" >&2; exit 1; }
done
xcodegen generate >/dev/null
echo "Cadence project generated."

