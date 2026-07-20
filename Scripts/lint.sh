#!/bin/zsh
set -euo pipefail
Scripts/check-secrets.sh
xcrun swift-format lint --recursive Cadence CadenceTests CadenceUITests

