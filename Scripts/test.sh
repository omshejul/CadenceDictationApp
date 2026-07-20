#!/bin/zsh
set -euo pipefail
mode="${1:-all}"
args=(-project Cadence.xcodeproj -scheme Cadence -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath DerivedData test)
if [[ "$mode" == ui ]]; then
  args+=(CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO -only-testing:CadenceUITests)
else
  args+=(CODE_SIGNING_ALLOWED=NO -skip-testing:CadenceUITests)
fi
if [[ "$mode" == fast ]]; then
  args+=(-skip-testing:CadenceUITests)
fi
xcodebuild "${args[@]}"
