#!/usr/bin/env bash
# Show what ZCode dispatches are doing right now.
#
# usage: status.sh            — recent dispatch logs (LIVE/settled) + recent sessions
#        status.sh <log>      — tail the given dispatch log
#        status.sh -f <log>   — follow the given dispatch log
#
# A log is considered LIVE if it grew within the last 60 seconds.
set -uo pipefail

LOG_DIR="$HOME/.zcode/cli/dispatch-logs"
DB="$HOME/.zcode/cli/db/db.sqlite"

if [[ $# -ge 1 ]]; then
  if [[ "$1" == "-f" ]]; then
    exec tail -f "${2:?usage: status.sh -f <log>}"
  fi
  exec tail -n 40 "$1"
fi

echo "=== dispatch logs (newest first) ==="
if [[ -d "$LOG_DIR" ]]; then
  now=$(date +%s)
  ls -t "$LOG_DIR" 2>/dev/null | head -10 | while read -r f; do
    p="$LOG_DIR/$f"
    size=$(stat -f%z "$p" 2>/dev/null || stat -c%s "$p" 2>/dev/null || echo 0)
    mtime=$(stat -f%m "$p" 2>/dev/null || stat -c%Y "$p" 2>/dev/null || echo 0)
    age=$(( now - mtime ))
    state="settled"
    (( age < 60 )) && state="LIVE"
    last=$(tail -c 2000 "$p" 2>/dev/null | tail -n 1 | cut -c1-90)
    printf "%-8s %6sB  %4ss ago  %s\n         └ %s\n" "$state" "$size" "$age" "$f" "${last:-<empty>}"
  done
  [[ -z "$(ls -A "$LOG_DIR" 2>/dev/null)" ]] && echo "(none)"
else
  echo "(no dispatch-logs directory yet)"
fi

echo
echo "=== recent sessions (from ZCode db) ==="
if [[ -r "$DB" ]] && command -v sqlite3 >/dev/null; then
  sqlite3 -readonly -separator ' | ' "$DB" \
    "SELECT id, directory, datetime(time_created/1000,'unixepoch','localtime'), substr(replace(title, char(10), ' '), 1, 60) \
     FROM session WHERE id NOT LIKE 'sess_subagent_%' \
     ORDER BY time_created DESC LIMIT 8" 2>/dev/null || echo "(db query failed)"
else
  echo "(db not readable or sqlite3 missing)"
fi
