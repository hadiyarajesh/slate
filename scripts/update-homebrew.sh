#!/bin/bash
# Points the Homebrew cask at a published release, so new installs get it.
# Run it after publishing the GitHub release: the cask downloads the DMG from there.
#
# Usage: scripts/update-homebrew.sh <version>    e.g. scripts/update-homebrew.sh 0.2.0
#   TAP_URL: the tap repository, if not hadiyarajesh/homebrew-tap.
set -euo pipefail

VERSION=${1:?usage: scripts/update-homebrew.sh <version>}
cd "$(dirname "$0")/.."
TAP_URL=${TAP_URL:-https://github.com/hadiyarajesh/homebrew-tap.git}

# The checksum must be of the published file, not of a local build that may have been remade.
SHA=$(gh release view "v$VERSION" --json assets -q ".assets[] | select(.name == \"Slate-$VERSION.dmg\") | .digest")
SHA=${SHA#sha256:}
[[ $SHA =~ ^[0-9a-f]{64}$ ]] || { echo "No published Slate-$VERSION.dmg with a checksum"; exit 1; }

TAP=$(mktemp -d)
trap 'rm -rf "$TAP"' EXIT
git clone --quiet --depth 1 "$TAP_URL" "$TAP"
CASK=$TAP/Casks/slate.rb
sed -i '' -E "s/^  version \".*\"/  version \"$VERSION\"/; s/^  sha256 \".*\"/  sha256 \"$SHA\"/" "$CASK"
grep -q "version \"$VERSION\"" "$CASK" && grep -q "$SHA" "$CASK" || { echo "Could not update the cask"; exit 1; }

if git -C "$TAP" diff --quiet; then
  echo "The cask is already at $VERSION"
  exit 0
fi
# A fresh clone has no local identity, so commit as this repository does.
git -C "$TAP" -c user.name="$(git config user.name)" -c user.email="$(git config user.email)" \
  commit --quiet --all --message "Update Slate to $VERSION"
git -C "$TAP" push --quiet
echo "The cask is now at $VERSION"
