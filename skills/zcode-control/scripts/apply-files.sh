#!/usr/bin/env bash
# Apply files authored by a read-only (plan-mode) ZCode run to a working tree.
# This is the second half of the author→apply pattern: headless ZCode cannot
# write files, so the task prompt asks it to EMIT files using the FILE
# protocol, and this script extracts and writes them.
#
# FILE protocol (put this in the ZCode task prompt):
#   For every file you change, output exactly:
#     ===FILE: relative/path/from/repo/root===
#     <complete file contents>
#     ===END FILE===
#   Full files, no truncation, no commentary between the markers.
#
# usage: apply-files.sh -d <target-dir> [-n] <log-or-output-file>
#   -d  target directory (required; files are written relative to it)
#   -n  dry run — list files and sizes, write nothing
#
# Safety: rejects absolute paths and paths containing "..". Overwrites
# existing files (rely on git for undo). A fenced code block directly inside
# the markers (```lang ... ```) is stripped automatically.
set -euo pipefail

TARGET=""
DRY=0
while getopts "d:nh" opt; do
  case "$opt" in
    d) TARGET="$OPTARG" ;;
    n) DRY=1 ;;
    *) grep '^# ' "$0" | sed 's/^# //' >&2; exit 1 ;;
  esac
done
shift $((OPTIND - 1))
[[ $# -eq 1 && -n "$TARGET" ]] || { grep '^# ' "$0" | sed 's/^# //' >&2; exit 1; }
SRC="$1"
[[ -r "$SRC" ]] || { echo "error: cannot read $SRC" >&2; exit 1; }
[[ -d "$TARGET" ]] || { echo "error: no such directory: $TARGET" >&2; exit 1; }

TARGET_ABS=$(cd "$TARGET" && pwd -P)

awk -v target="$TARGET_ABS" -v dry="$DRY" '
  function flush(   path, n, i, first, last) {
    if (current == "") return
    path = current
    if (path ~ /^\// || path ~ /(^|\/)\.\.(\/|$)/) {
      printf "SKIP (unsafe path): %s\n", path
      current = ""; nlines = 0
      return
    }
    first = 1; last = nlines
    # strip one enclosing markdown fence pair if present
    if (nlines >= 2 && lines[1] ~ /^```/ && lines[nlines] ~ /^```[[:space:]]*$/) {
      first = 2; last = nlines - 1
    }
    out = target "/" path
    if (dry) {
      size = 0
      for (i = first; i <= last; i++) size += length(lines[i]) + 1
      printf "would write: %s (%d lines, ~%dB)\n", path, last - first + 1, size
    } else {
      cmd = "mkdir -p \"$(dirname \"" out "\")\""
      system(cmd)
      printf "" > out
      for (i = first; i <= last; i++) print lines[i] >> out
      close(out)
      printf "wrote: %s (%d lines)\n", path, last - first + 1
    }
    written++
    current = ""; nlines = 0
  }
  /^===FILE: .+===[[:space:]]*$/ {
    flush()
    current = $0
    sub(/^===FILE: /, "", current)
    sub(/===[[:space:]]*$/, "", current)
    gsub(/^[[:space:]]+|[[:space:]]+$/, "", current)
    nlines = 0
    next
  }
  /^===END FILE===[[:space:]]*$/ { flush(); next }
  { if (current != "") lines[++nlines] = $0 }
  END {
    flush()
    if (written == 0) {
      print "error: no ===FILE: ...=== blocks found in input" > "/dev/stderr"
      exit 1
    }
    printf "%s %d file(s)\n", (dry ? "found" : "applied"), written
  }
' "$SRC"
