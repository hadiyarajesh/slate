#!/bin/bash
# Shows Sparkle's "new version available" window in a debug build, without publishing anything.
# A local server offers a made-up newer version, and a demo copy of Slate checks it on launch.
#
# Usage: scripts/preview-update.sh [notes.txt] [version]   e.g. scripts/preview-update.sh notes.txt 0.2.0
#   notes.txt: release notes, one line per note (same format as scripts/release.sh).
#   version:   the version the window offers. Defaults to 0.2.0.
#
# The window is real, but no build stands behind it, so Install Update ends in an error. Quit the
# demo Slate to finish. Your running Slate, your tabs and your update settings are left as they were.
set -euo pipefail
cd "$(dirname "$0")/.."

NOTES=${1:-}
VERSION=${2:-0.2.0}
DOMAIN=com.hadiyarajesh.slate
APP=build/Build/Products/Debug/Slate.app
CONTAINER=~/Library/Containers/$DOMAIN/Data/Library/Application\ Support/Slate

if [ ! -d "$APP" ]; then
  echo "==> Building the debug app"
  xcodebuild -project Slate.xcodeproj -scheme Slate -configuration Debug -derivedDataPath build build \
    | grep -E "error:|BUILD" || true
fi

WORK=$(mktemp -d)
if [ -z "$NOTES" ]; then
  NOTES=$WORK/notes.txt
  printf '%s\n' "Syntax coloring, plus JSON and Markdown previews" \
    "Split view, find in all open tabs, and pinned tabs" \
    "Faster opening for large files and automatic updates" \
    "Bug fixes and performance improvements" > "$NOTES"
fi

# Sparkle remembers skipped versions and check times in the app's preferences, which the demo
# copy shares with your real one. Put them back afterwards.
defaults export "$DOMAIN" "$WORK/prefs.plist"
SERVER=""
cleanup() {
  [ -z "$SERVER" ] || kill "$SERVER" 2>/dev/null || true
  # Import only merges, so first delete the keys the demo added.
  python3 - "$DOMAIN" "$WORK/prefs.plist" <<'PY'
import plistlib, subprocess, sys
domain, backup = sys.argv[1:]
with open(backup, "rb") as file:
    before = plistlib.load(file)
now = plistlib.loads(subprocess.run(["defaults", "export", domain, "-"], capture_output=True, check=True).stdout)
for key in now.keys() - before.keys():
    subprocess.run(["defaults", "delete", domain, key], check=True)
PY
  defaults import "$DOMAIN" "$WORK/prefs.plist"
  rm -rf "$CONTAINER/DemoSession" "$WORK"
}
trap cleanup EXIT

PORT=$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
FEED="http://127.0.0.1:$PORT"
NOTES_HTML=$(scripts/notes-html.sh "$NOTES")
cat > "$WORK/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Slate</title>
    <item>
      <title>$VERSION</title>
      <pubDate>$(date -R)</pubDate>
      <sparkle:version>999999</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <description><![CDATA[$NOTES_HTML]]></description>
      <enclosure url="$FEED/Slate-$VERSION.dmg" length="1" type="application/octet-stream" sparkle:edSignature="preview"/>
    </item>
  </channel>
</rss>
XML

python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$WORK" >/dev/null 2>&1 &
disown
SERVER=$!
sleep 0.5

echo "==> Offering Slate $VERSION from $FEED. Quit the demo Slate to finish."
open -n -W --env SLATE_DEMO=1 --env SLATE_UPDATE_FEED="$FEED/appcast.xml" "$APP"
