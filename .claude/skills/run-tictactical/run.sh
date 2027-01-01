#!/usr/bin/env bash
# run.sh play            open the game for a person (uses their real save)
# run.sh drive STEP...   play the steps in a real window (throwaway save)
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
project="$(cd "$here/../../../tictactoe" && pwd)"

# Godot 4.6: $GODOT if set, then PATH, then the usual Windows download folders.
godot="${GODOT:-$(command -v godot || command -v godot4 || true)}"
if [ -z "$godot" ] && [ -n "${USERPROFILE:-}" ]; then
  home="$(cygpath -u "$USERPROFILE")"
  godot="$(find "$home/Documents" "$home/Downloads" "$home/Desktop" -maxdepth 2 -type f \
    -iname 'Godot_v4.6*_console.exe' 2>/dev/null | sort -V | tail -1 || true)"
fi
[ -n "$godot" ] || { echo "Godot 4.6 not found; set GODOT to its path." >&2; exit 1; }

driver="$here/driver.gd"
if command -v cygpath >/dev/null; then
  project="$(cygpath -m "$project")"; driver="$(cygpath -m "$driver")"
fi

# A fresh clone has no import cache.
[ -d "$project/.godot" ] || "$godot" --headless --path "$project" --import --quit

mode="${1:-play}"; [ $# -gt 0 ] && shift
case "$mode" in
  play)  exec "$godot" --path "$project" "$@" ;;
  drive) # Godot can exit 0 when a script fails to load, so look for the last line too.
    log="$(mktemp)"; trap 'rm -f "$log"' EXIT
    timeout "${DRIVE_TIMEOUT:-90}" "$godot" --path "$project" --script "$driver" -- "$@" 2>&1 | tee "$log"
    grep -q '^DRIVE OK' "$log" ;;
  *) echo "usage: run.sh play | drive STEP..." >&2; exit 2 ;;
esac
