#!/bin/zsh
set -euo pipefail
Scripts/check-secrets.sh

signing_identity="${CADENCE_SIGNING_IDENTITY:-Developer ID Application: Om Shejul (M4K84L4TKR)}"
development_team="${CADENCE_DEVELOPMENT_TEAM:-M4K84L4TKR}"

if ! security find-identity -v -p codesigning | grep -Fq "${signing_identity}"; then
  print -u2 "Missing signing identity: ${signing_identity}"
  exit 1
fi

if ! command -v asc >/dev/null || ! asc auth status >/dev/null 2>&1; then
  print -u2 "Missing authenticated asc notarization access."
  exit 1
fi

xcodebuild -project Cadence.xcodeproj -scheme Cadence -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath DerivedData \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="${signing_identity}" \
  DEVELOPMENT_TEAM="${development_team}" build

app="DerivedData/Build/Products/Release/Cadence.app"
executable="${app}/Contents/MacOS/Cadence"
architectures="$(lipo -archs "$executable")"
if [[ "$architectures" != *arm64* || "$architectures" != *x86_64* ]]; then
  print -u2 "Release package must contain arm64 and x86_64 architectures."
  exit 1
fi

codesign --force --options runtime --timestamp \
  --entitlements Config/Cadence.entitlements --sign "${signing_identity}" "${app}"
codesign --verify --deep --strict --verbose=2 "${app}"
if codesign -d --entitlements :- "${app}" 2>/dev/null | grep -Fq 'com.apple.security.get-task-allow'; then
  print -u2 "Release package must not contain the debugger entitlement."
  exit 1
fi

version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "${app}/Contents/Info.plist")"
staging="$(mktemp -d /tmp/CadencePackage.XXXXXX)"
trap 'rm -rf "${staging}"' EXIT

notary_zip="${staging}/Cadence-${version}-notarization.zip"
ditto -c -k --keepParent "${app}" "${notary_zip}"
ASC_UPLOAD_TIMEOUT=30m asc notarization submit \
  --file "${notary_zip}" \
  --wait \
  --timeout 1h \
  --output table
xcrun stapler staple "${app}"
xcrun stapler validate "${app}"
spctl --assess --type execute --verbose=4 "${app}"

dmg_staging="${staging}/dmg"
mkdir "${dmg_staging}"
ditto "${app}" "${dmg_staging}/Cadence.app"
ln -s /Applications "${dmg_staging}/Applications"

mkdir -p build
dmg="build/Cadence-${version}.dmg"
hdiutil create -volname "Cadence" -srcfolder "${dmg_staging}" -format UDZO \
  -imagekey zlib-level=9 -ov "${dmg}"
codesign --force --sign "${signing_identity}" --timestamp "${dmg}"
codesign --verify --strict --verbose=2 "${dmg}"
ASC_UPLOAD_TIMEOUT=10m asc notarization submit \
  --file "${dmg}" \
  --wait \
  --timeout 1h \
  --output table
xcrun stapler staple "${dmg}"
xcrun stapler validate "${dmg}"
spctl --assess --type open --context context:primary-signature --verbose=4 "${dmg}"

echo "Created signed and notarized universal installer ${dmg} (${architectures})"
