#!/usr/bin/env bash
# Show what ZCode dispatches are doing right now.
#
# usage: status.sh            — recent dispatch logs (LIVE/settled) + recent sessions
#        status.sh --json     — same data as machine-readable JSON (for boards/widgets)
#        status.sh <log>      — tail the given dispatch log
#        status.sh -f <log>   — follow the given dispatch log
#
# A log is considered LIVE if it grew within the last 60 seconds; RECENT if
# within 10 minutes (a run may legitimately emit nothing while the model
# works). Older logs are settled.
set -uo pipefail

LOG_DIR="$HOME/.zcode/cli/dispatch-logs"
DB="$HOME/.zcode/cli/db/db.sqlite"

fsize() { stat -f%z "$1" 2>/dev/null || stat -c%s "$1" 2>/dev/null || echo 0; }
fmtime() { stat -f%m "$1" 2>/dev/null || stat -c%Y "$1" 2>/dev/null || echo 0; }

log_state() { # age_seconds size -> state
  local age=$1
  if (( age < 60 )); then echo "LIVE"
  elif (( age < 600 )); then echo "RECENT"
  else echo "settled"; fi
}

if [[ $# -ge 1 && "$1" == "--json" ]]; then
  now=$(date +%s)
  printf '{"generated_at":%s,"dispatches":[' "$now"
  first=1
  if [[ -d "$LOG_DIR" ]]; then
    while read -r f; do
      [[ -n "$f" ]] || continue
      p="$LOG_DIR/$f"
      size=$(fsize "$p"); mtime=$(fmtime "$p"); age=$(( now - mtime ))
      state=$(log_state "$age")
      # classify from the trailer if present
      result=$(grep -m1 '^status: ' "$p" 2>/dev/null | sed 's/^status: //' | tr -d '"')
      last=$(tail -c 2000 "$p" 2>/dev/null | tail -n 1 | tr -d '\000' | sed 's/"/\\"/g; s/\\/\\\\/g' | cut -c1-120)
      [[ $first -eq 1 ]] || printf ','
      first=0
      printf '{"log":"%s","state":"%s","result":"%s","bytes":%s,"age_seconds":%s,"last_line":"%s"}' \
        "$p" "$state" "${result:-}" "$size" "$age" "$last"
    done < <(ls -t "$LOG_DIR" 2>/dev/null | head -10)
  fi
  printf '],"sessions":['
  if [[ -r "$DB" ]] && command -v sqlite3 >/dev/null; then
    sqlite3 -readonly "$DB" \
      "SELECT '{\"id\":\"' || id || '\",\"directory\":\"' || directory || '\",\"created\":\"' \
       || datetime(time_created/1000,'unixepoch','localtime') || '\",\"created_ms\":' || time_created \
       || ',\"title\":\"' || substr(replace(replace(replace(title, char(92), ''), '\"', ''), char(10), ' '), 1, 90) || '\"}' \
       FROM session WHERE id NOT LIKE 'sess_subagent_%' \
       ORDER BY time_created DESC LIMIT 10" 2>/dev/null | paste -sd, -
  fi
  printf ']}\n'
  exit 0
fi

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
    size=$(fsize "$p"); mtime=$(fmtime "$p"); age=$(( now - mtime ))
    state=$(log_state "$age")
    last=$(tail -c 2000 "$p" 2>/dev/null | tail -n 1 | cut -c1-90)
    printf "%-8s %8sB  %5ss ago  %s\n         └ %s\n" "$state" "$size" "$age" "$f" "${last:-<empty>}"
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
