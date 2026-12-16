#!/bin/bash
# Builds a signed, notarized and stapled DMG of Slate in build/release/, plus the signed
# appcast.xml that Sparkle reads to offer the update to existing copies.
#
# Usage: scripts/release.sh <version> [notes.txt]    e.g. scripts/release.sh 0.2.0 notes.txt
#   notes.txt: one release-note line per line, shown in the update window.
#
# Requirements:
#   - A "Developer ID Application" certificate for the project's team in the login keychain.
#   - Notary credentials, either a notarytool keychain profile:
#       NOTARY_PROFILE=<profile name>
#     or an App Store Connect API key:
#       NOTARY_KEY=<path to .p8>  NOTARY_KEY_ID=<key id>  NOTARY_ISSUER=<issuer id>
#   - The Sparkle signing key in the login keychain, under the account "slate"
#     (created once with Sparkle's generate_keys --account slate).
set -euo pipefail

VERSION=${1:?usage: scripts/release.sh <version> [notes.txt]}
NOTES=${2:-}
cd "$(dirname "$0")/.."
[ -z "$NOTES" ] || NOTES=$(cd "$(dirname "$NOTES")" && pwd)/$(basename "$NOTES")

# Sparkle compares build numbers, so every release needs a higher one. The commit count on main
# only grows.
BUILD=${BUILD:-$(git rev-list --count HEAD)}
REPO_URL=$(git remote get-url origin | sed -E 's#(git@github.com:|https://github.com/)#https://github.com/#; s#\.git$##')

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

echo "==> Archiving $VERSION ($BUILD)"
xcodegen generate --quiet
xcodebuild -project Slate.xcodeproj -scheme Slate -configuration Release \
  -archivePath "$ARCHIVE" -derivedDataPath build/release-derived archive \
  MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD" \
  DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$IDENTITY" \
  PROVISIONING_PROFILE_SPECIFIER="" OTHER_CODE_SIGN_FLAGS="--timestamp" \
  | grep -E "error:|warning: .*(sign|entitle)|ARCHIVE" || true
APP="$ARCHIVE/Products/Applications/Slate.app"
test -d "$APP" || { echo "Archive failed"; exit 1; }

echo "==> Signing Sparkle's helpers"
# Sparkle ships its updater, installer and downloader as separate programs inside its framework.
# Notarization needs each one signed with our Developer ID, hardened runtime and a timestamp.
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
SIGN=(codesign --force --sign "$IDENTITY" --options runtime --timestamp)
"${SIGN[@]}" "$SPARKLE/Versions/B/XPCServices/Installer.xpc"
"${SIGN[@]}" --preserve-metadata=entitlements "$SPARKLE/Versions/B/XPCServices/Downloader.xpc"
"${SIGN[@]}" "$SPARKLE/Versions/B/Autoupdate"
"${SIGN[@]}" "$SPARKLE/Versions/B/Updater.app"
"${SIGN[@]}" "$SPARKLE"
codesign -d --entitlements - --xml "$APP" > "$OUT/entitlements.plist"
"${SIGN[@]}" --entitlements "$OUT/entitlements.plist" "$APP"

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

echo "==> Writing the appcast"
SPARKLE_BIN=$(find build/release-derived/SourcePackages/artifacts -type d -path "*Sparkle/bin" | head -1)
FEED=$OUT/feed
mkdir -p "$FEED"
cp "$DMG" "$FEED/"
if [ -n "$NOTES" ]; then
  scripts/notes-html.sh "$NOTES" > "$FEED/Slate-$VERSION.html"
fi
"$SPARKLE_BIN/generate_appcast" --account slate --embed-release-notes \
  --download-url-prefix "$REPO_URL/releases/download/v$VERSION/" --link "$REPO_URL" \
  -o "$OUT/appcast.xml" "$FEED"
grep -q "sparkle:edSignature" "$OUT/appcast.xml" || { echo "The appcast is not signed"; exit 1; }

echo "Done: $DMG and $OUT/appcast.xml"
echo "Publish both with:"
echo "  gh release create v$VERSION $DMG $OUT/appcast.xml --title \"Slate $VERSION\" --notes-file <notes>"
echo "Then update the Homebrew cask:"
echo "  scripts/update-homebrew.sh $VERSION"
