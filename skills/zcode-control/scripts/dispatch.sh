#!/usr/bin/env bash
# Dispatch a one-shot ZCode task with a hard timeout, live progress, reliable
# session-id capture, and failure classification. Parallel-safe.
#
# usage: dispatch.sh [-m plan|edit|build|yolo] [-d dir] [-t seconds] [-r retries] [-R sess_id] [-j] "task description"
#   -m  permission mode           (default: plan — see WRITE-BLOCK note below)
#   -d  working directory         (default: current dir)
#   -t  timeout in seconds        (default: 900)
#   -r  auto-retries on transient server failure (default: 1)
#   -R  resume this session id instead of starting a new session
#   -j  pass --json to zcode
#
# Output contract (stable, parse-friendly):
#   line 1:            log: <path>          — tail -f this for live progress
#   on exit:           status: <OK|TIMEOUT|WRITE_BLOCKED|TRANSIENT_FAILURE|EXIT_N>
#                      session: <sess_id or none>
# Exit codes: 0 ok, 2 timeout, 3 transient failure (retries exhausted),
#             4 write-blocked (mutating tools rejected), else zcode's own code.
#
# WRITE-BLOCK note: in headless runs, modes `edit` and `build` gate mutating
# tools behind a permission client that does not exist headlessly, so every
# write fails with "No permission client configured". For tasks that must
# change files, either use the author→apply pattern (plan mode + FILE protocol
# + apply-files.sh — see SKILL.md) or, with explicit user authorization, yolo.
set -uo pipefail

MODE="plan"
DIR="$PWD"
TIMEOUT=900
RETRIES=1
RESUME=""
JSON=""

usage() {
  grep '^# ' "$0" | sed 's/^# //' >&2
  exit 1
}

while getopts "m:d:t:r:R:jh" opt; do
  case "$opt" in
    m) MODE="$OPTARG" ;;
    d) DIR="$OPTARG" ;;
    t) TIMEOUT="$OPTARG" ;;
    r) RETRIES="$OPTARG" ;;
    R) RESUME="$OPTARG" ;;
    j) JSON="--json" ;;
    *) usage ;;
  esac
done
shift $((OPTIND - 1))
[[ $# -ge 1 ]] || usage
TASK="$*"

command -v zcode >/dev/null || { echo "error: zcode not on PATH — run setup.sh first" >&2; exit 1; }
case "$MODE" in plan|edit|build|yolo) ;; *) echo "error: invalid mode '$MODE'" >&2; exit 1 ;; esac
[[ -d "$DIR" ]] || { echo "error: no such directory: $DIR" >&2; exit 1; }

if [[ "$MODE" == "edit" || "$MODE" == "build" ]]; then
  echo "warning: mode '$MODE' cannot write files in headless runs (no permission client)." >&2
  echo "warning: expect WRITE_BLOCKED — prefer plan + apply-files.sh, or yolo with user authorization." >&2
fi

LOG_DIR="$HOME/.zcode/cli/dispatch-logs"
mkdir -p "$LOG_DIR"
DB="$HOME/.zcode/cli/db/db.sqlite"

# Session lookup via ZCode's sqlite db: sessions created after start_ms whose
# directory matches the dispatch cwd. The exec-dir diff used in v0.2.0 misses
# sessions (headless runs don't always create sess_* dirs there), which led an
# orchestrator to resume a WRONG, unrelated session — never trust "latest for
# cwd" without a time floor.
find_session() {
  local start_ms=$1
  [[ -r "$DB" ]] && command -v sqlite3 >/dev/null || return 0
  sqlite3 -readonly "$DB" \
    "SELECT id FROM session WHERE directory = '$(printf '%s' "$DIR" | sed "s/'/''/g")' \
     AND time_created >= $start_ms AND id NOT LIKE 'sess_subagent_%' \
     ORDER BY time_created ASC LIMIT 1" 2>/dev/null
}

run_once() {
  local attempt=$1
  LOG="$LOG_DIR/zd-$(date +%Y%m%d-%H%M%S)-$$-a${attempt}.log"
  : >"$LOG"
  echo "log: $LOG"

  local start_ms=$(( $(date +%s) * 1000 ))
  if [[ -n "$RESUME" ]]; then
    zcode --resume "$RESUME" --prompt "$TASK" --cwd "$DIR" --mode "$MODE" $JSON >"$LOG" 2>&1 &
  else
    zcode --prompt "$TASK" --cwd "$DIR" --mode "$MODE" $JSON >"$LOG" 2>&1 &
  fi
  local pid=$!

  local elapsed=0 timed_out=0 last_size=0 stall=0
  while kill -0 "$pid" 2>/dev/null; do
    if (( elapsed >= TIMEOUT )); then
      kill "$pid" 2>/dev/null
      timed_out=1
      break
    fi
    sleep 5
    elapsed=$((elapsed + 5))
    if (( elapsed % 30 == 0 )); then
      local size
      size=$(stat -f%z "$LOG" 2>/dev/null || stat -c%s "$LOG" 2>/dev/null || echo 0)
      # keep the log mtime fresh while the process lives, so status.sh can
      # tell "running but quiet" (LIVE) apart from "dead" (settled) even
      # when zcode has produced zero output
      touch "$LOG" 2>/dev/null
      if (( size == 0 )); then
        # ZCode buffers heavily while reasoning: an empty log minutes in is
        # NORMAL, not a stall — don't panic orchestrators.
        echo "[dispatch] ${elapsed}s elapsed, awaiting first output (model working)" >&2
      elif (( size == last_size )); then
        stall=$((stall + 30))
        echo "[dispatch] ${elapsed}s elapsed, log ${size}B (stalled ${stall}s)" >&2
      else
        stall=0
        echo "[dispatch] ${elapsed}s elapsed, log ${size}B" >&2
      fi
      last_size=$size
    fi
  done
  wait "$pid" 2>/dev/null
  local status=$?

  if [[ -n "$RESUME" ]]; then
    SESSION="$RESUME"
  else
    SESSION=$(find_session "$start_ms")
  fi
  LOG_SIZE=$(stat -f%z "$LOG" 2>/dev/null || stat -c%s "$LOG" 2>/dev/null || echo 0)

  if (( timed_out )); then
    RESULT="TIMEOUT"
  elif grep -q "No permission client configured" "$LOG"; then
    RESULT="WRITE_BLOCKED"
  elif (( LOG_SIZE < 400 )) && grep -qE "^Error: (Turn execution failed|Request failed|Connection)" "$LOG"; then
    RESULT="TRANSIENT_FAILURE"
  elif (( status != 0 )); then
    RESULT="EXIT_$status"
  else
    RESULT="OK"
  fi
  return "$status"
}

attempt=0
while :; do
  run_once "$attempt"
  zstatus=$?
  [[ "$RESULT" == "TRANSIENT_FAILURE" ]] && (( attempt < RETRIES )) || break
  attempt=$((attempt + 1))
  echo "[dispatch] transient server failure — retrying (attempt $((attempt + 1)))" >&2
  sleep 5
done

echo "--- zcode output ($LOG) ---"
cat "$LOG"
echo "--- dispatch result ---"
echo "status: $RESULT"
if [[ -n "${SESSION:-}" ]]; then
  echo "session: $SESSION"
  echo "resume with: zcode --resume $SESSION --cwd $DIR"
else
  echo "session: none"
  echo "hint: run status.sh (same directory as this script), or query $DB (table: session, filter by directory+time_created)"
fi
case "$RESULT" in
  OK) exit 0 ;;
  TIMEOUT) echo "hint: session may be resumable — continue it instead of restarting" ; exit 2 ;;
  TRANSIENT_FAILURE) echo "hint: server-side error (not your prompt). If it persists, run 'zcode doctor' and check quota" ; exit 3 ;;
  WRITE_BLOCKED) echo "hint: headless '$MODE' cannot write. Re-run with -m plan + FILE protocol, then apply-files.sh" ; exit 4 ;;
  *) exit "$zstatus" ;;
esac
