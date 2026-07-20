#!/bin/zsh
set -euo pipefail
Scripts/check-secrets.sh
mkdir -p build
ditto DerivedData/Build/Products/Debug/Cadence.app build/Cadence.app
ditto -c -k --sequesterRsrc --keepParent build/Cadence.app build/Cadence-local.zip
echo "Created build/Cadence-local.zip"

