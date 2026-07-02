#!/usr/bin/env bash
# Dispatch a one-shot ZCode task with a hard timeout, and report the session id
# so the run can be resumed later. Designed to be safe to run several times in
# parallel (each dispatch detects its own new session directory).
#
# usage: dispatch.sh [-m plan|edit|build|yolo] [-d dir] [-t seconds] [-j] "task description"
#   -m  permission mode           (default: build)
#   -d  working directory         (default: current dir)
#   -t  timeout in seconds        (default: 900)
#   -j  pass --json to zcode
set -uo pipefail

MODE="build"
DIR="$PWD"
TIMEOUT=900
JSON=""

usage() {
  grep '^# ' "$0" | sed 's/^# //' >&2
  exit 1
}

while getopts "m:d:t:jh" opt; do
  case "$opt" in
    m) MODE="$OPTARG" ;;
    d) DIR="$OPTARG" ;;
    t) TIMEOUT="$OPTARG" ;;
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

EXEC_DIR="$HOME/.zcode/cli/exec"
before=$(ls "$EXEC_DIR" 2>/dev/null | grep '^sess_' | sort || true)

LOG=$(mktemp -t zcode-dispatch)
zcode --prompt "$TASK" --cwd "$DIR" --mode "$MODE" $JSON >"$LOG" 2>&1 &
pid=$!

elapsed=0
timed_out=0
while kill -0 "$pid" 2>/dev/null; do
  if (( elapsed >= TIMEOUT )); then
    kill "$pid" 2>/dev/null
    timed_out=1
    break
  fi
  sleep 5
  elapsed=$((elapsed + 5))
done
wait "$pid" 2>/dev/null
status=$?

after=$(ls "$EXEC_DIR" 2>/dev/null | grep '^sess_' | sort || true)
new_sessions=$(comm -13 <(printf '%s\n' "$before") <(printf '%s\n' "$after") | sed '/^$/d')

echo "--- zcode output (${LOG}) ---"
cat "$LOG"
echo "--- dispatch result ---"
if (( timed_out )); then
  echo "status: TIMEOUT after ${TIMEOUT}s (process killed; session may be resumable)"
else
  echo "status: exit $status"
fi
if [[ -n "$new_sessions" ]]; then
  echo "session(s): $new_sessions"
  echo "resume with: zcode --resume <session-id>"
else
  echo "session(s): none detected"
fi
exit "$status"
