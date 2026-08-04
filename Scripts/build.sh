#!/bin/zsh
set -euo pipefail
xcodebuild -project Cadence.xcodeproj -scheme Cadence -configuration Debug \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath DerivedData \
  CODE_SIGNING_ALLOWED=NO build

Scripts/verify-macos-app.sh DerivedData/Build/Products/Debug/Cadence.app
