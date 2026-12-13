#!/bin/bash
# Builds a signed, notarized and stapled DMG of Slate in build/release/.
#
# Usage: scripts/release.sh <version>    e.g. scripts/release.sh 0.2.0
#
# Requirements:
#   - A "Developer ID Application" certificate for the project's team in the login keychain.
#   - Notary credentials, either a notarytool keychain profile:
#       NOTARY_PROFILE=<profile name>
#     or an App Store Connect API key:
#       NOTARY_KEY=<path to .p8>  NOTARY_KEY_ID=<key id>  NOTARY_ISSUER=<issuer id>
set -euo pipefail

VERSION=${1:?usage: scripts/release.sh <version>}
cd "$(dirname "$0")/.."

TEAM=${TEAM:-$(awk '/DEVELOPMENT_TEAM:/ { print $2; exit }' project.yml)}
IDENTITY=$(security find-identity -v -p codesigning | awk -v team="($TEAM)" '/Developer ID Application/ && index($0, team) { print $2; exit }')
[ -n "$IDENTITY" ] || { echo "No Developer ID Application certificate for team $TEAM"; exit 1; }

if [ -n "${NOTARY_PROFILE:-}" ]; then
  NOTARY_ARGS=(--keychain-profile "$NOTARY_PROFILE")
elif [ -n "${NOTARY_KEY:-}" ] && [ -n "${NOTARY_KEY_ID:-}" ] && [ -n "${NOTARY_ISSUER:-}" ]; then
  NOTARY_ARGS=(--key "$NOTARY_KEY" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER")
else
  echo "Set NOTARY_PROFILE, or NOTARY_KEY, NOTARY_KEY_ID and NOTARY_ISSUER"; exit 1
fi

OUT=build/release
ARCHIVE=$OUT/Slate.xcarchive
DMG=$OUT/Slate-$VERSION.dmg

rm -rf "$OUT"
mkdir -p "$OUT"

echo "==> Archiving $VERSION"
xcodegen generate --quiet
xcodebuild -project Slate.xcodeproj -scheme Slate -configuration Release \
  -archivePath "$ARCHIVE" -derivedDataPath build/release-derived archive \
  MARKETING_VERSION="$VERSION" \
  DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$IDENTITY" \
  PROVISIONING_PROFILE_SPECIFIER="" OTHER_CODE_SIGN_FLAGS="--timestamp" \
  | grep -E "error:|warning: .*(sign|entitle)|ARCHIVE" || true
APP="$ARCHIVE/Products/Applications/Slate.app"
test -d "$APP" || { echo "Archive failed"; exit 1; }

echo "==> Checking the signature"
codesign --verify --deep --strict --verbose=2 "$APP"
codesign -dvv "$APP" 2>&1 | grep -E "Authority=Developer ID Application" >/dev/null \
  || { echo "App is not signed with a Developer ID"; exit 1; }
codesign -dvv "$APP" 2>&1 | grep -E "flags=.*runtime" >/dev/null \
  || { echo "App is missing the hardened runtime"; exit 1; }

echo "==> Building the DMG"
STAGE=$OUT/dmg
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Slate" -srcfolder "$STAGE" -ov -format UDZO -fs APFS "$DMG" >/dev/null
codesign --sign "$IDENTITY" --timestamp "$DMG"

echo "==> Notarizing (this takes a few minutes)"
xcrun notarytool submit "$DMG" "${NOTARY_ARGS[@]}" --wait
xcrun stapler staple "$DMG"

echo "==> Verifying"
spctl --assess --type open --context context:primary-signature --verbose "$DMG"
echo "Done: $DMG"
