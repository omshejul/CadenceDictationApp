#!/bin/zsh
set -euo pipefail

app="${1:-DerivedData/Build/Products/Release/Cadence.app}"
info_plist="${app}/Contents/Info.plist"

fail() {
  print -u2 "Release verification failed: $1"
  exit 1
}

[[ -d "${app}" ]] || fail "app bundle not found at ${app}"
[[ -f "${info_plist}" ]] || fail "Info.plist not found at ${info_plist}"

platform="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleSupportedPlatforms:0' "${info_plist}" 2>/dev/null || true)"
[[ "${platform}" == "MacOSX" ]] || fail "expected CFBundleSupportedPlatforms[0] to be MacOSX, found ${platform:-missing}"

sdk_platform="$(/usr/libexec/PlistBuddy -c 'Print :DTPlatformName' "${info_plist}" 2>/dev/null || true)"
[[ "${sdk_platform}" == "macosx" ]] || fail "expected DTPlatformName to be macosx, found ${sdk_platform:-missing}"

if /usr/libexec/PlistBuddy -c 'Print :UIBackgroundModes' "${info_plist}" >/dev/null 2>&1; then
  fail "UIBackgroundModes is present; Cadence does not require persistent background audio"
fi

if /usr/libexec/PlistBuddy -c 'Print :UIDeviceFamily' "${info_plist}" >/dev/null 2>&1; then
  fail "UIDeviceFamily is present in the macOS app"
fi

bundle_identifier="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "${info_plist}" 2>/dev/null || true)"
[[ "${bundle_identifier}" == "com.omshejul.cadence" ]] || fail "unexpected bundle identifier ${bundle_identifier:-missing}"

version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "${info_plist}" 2>/dev/null || true)"
build="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "${info_plist}" 2>/dev/null || true)"

print "Verified native macOS app ${bundle_identifier} ${version} (${build}); no background-audio declaration."
