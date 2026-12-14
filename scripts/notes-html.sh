#!/bin/bash
# Turns release notes (one line per note) into the HTML that Sparkle's update window shows.
# Usage: scripts/notes-html.sh notes.txt > notes.html
set -euo pipefail
cat <<'STYLE'
<style>
  :root { color-scheme: light dark; }
  body { font: 13px/1.45 -apple-system, sans-serif; margin: 0; padding: 2px 4px; }
  ul { margin: 6px 0; padding-left: 20px; }
  li { margin: 5px 0; }
</style>
STYLE
echo "<ul>"
grep -v '^[[:space:]]*$' "$1" | sed -e 's/&/\&amp;/g; s/</\&lt;/g; s/^/  <li>/; s/$/<\/li>/'
echo "</ul>"
