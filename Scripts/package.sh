#!/bin/zsh
set -euo pipefail
Scripts/check-secrets.sh
xcodebuild -project Cadence.xcodeproj -scheme Cadence -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath DerivedData \
  CODE_SIGNING_ALLOWED=NO build

executable="DerivedData/Build/Products/Release/Cadence.app/Contents/MacOS/Cadence"
architectures="$(lipo -archs "$executable")"
if [[ "$architectures" != *arm64* || "$architectures" != *x86_64* ]]; then
  print -u2 "Release package must contain arm64 and x86_64 architectures."
  exit 1
fi

mkdir -p build
ditto DerivedData/Build/Products/Release/Cadence.app build/Cadence.app
ditto -c -k --sequesterRsrc --keepParent build/Cadence.app build/Cadence-local.zip
echo "Created universal build/Cadence-local.zip ($architectures)"
