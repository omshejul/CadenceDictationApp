#!/bin/zsh
set -euo pipefail
mode="${1:-all}"
args=(-project Cadence.xcodeproj -scheme Cadence -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath DerivedData test)
if [[ "$mode" == ui || "$mode" == insertion ]]; then
  identity_line="$(security find-identity -v -p codesigning | sed -n '/"Apple Development:/{p;q;}')"
  if [[ -z "$identity_line" ]]; then
    print -u2 "Cadence UI tests require an Apple Development signing identity."
    exit 2
  fi

  identity_name="$(print -r -- "$identity_line" | sed -E 's/.*"(Apple Development:[^"]+)".*/\1/')"
  team_id="$({
    security find-certificate -c "$identity_name" -p |
      openssl x509 -noout -subject -nameopt compat
  } | sed -E 's#.*\/OU=([^/]+)\/.*#\1#')"
  if [[ -z "$team_id" || "$team_id" == subject=* ]]; then
    print -u2 "Could not determine the Apple Development team for UI-test signing."
    exit 2
  fi

  args+=(CODE_SIGN_IDENTITY="Apple Development" DEVELOPMENT_TEAM="$team_id")
  if [[ "$mode" == insertion ]]; then
    args+=(
      -only-testing:CadenceUITests/CadenceUITests/testFR006AccessibilityInsertionIntoTextEdit
      -only-testing:CadenceUITests/CadenceUITests/testFR006SystemPasteFallbackIntoTextEdit
    )
  else
    args+=(
      -only-testing:CadenceUITests/CadenceUITests/testNativeMenuBarSceneKeepsAppRunning
      -only-testing:CadenceUITests/CadenceUITests/testClosingHubKeepsMenuBarAppRunning
      -only-testing:CadenceUITests/CadenceUITests/testFR009HomeCombinesShortcutHistoryUsageAndSettingsNavigation
    )
  fi
else
  args+=(CODE_SIGNING_ALLOWED=NO -skip-testing:CadenceUITests)
fi
if [[ "$mode" == fast ]]; then
  args+=(-skip-testing:CadenceUITests)
fi
if [[ "$mode" == audio ]]; then
  args+=("SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG CADENCE_LIVE_AUDIO_TESTS")
  args+=(-only-testing:CadenceTests/AudioCaptureLiveTests)
fi
xcodebuild "${args[@]}"
