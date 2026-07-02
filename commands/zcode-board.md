---
description: Render a live status board of ZCode dispatches and sessions (widget if available, terminal fallback)
argument-hint: [refresh]
---

Render a ZCode status board for the user.

1. Gather data:
   `bash "${CLAUDE_PLUGIN_ROOT}/skills/zcode-control/scripts/status.sh" --json`
   Fields: `dispatches[]` (log path, state LIVE/RECENT/settled, result
   OK/TIMEOUT/TRANSIENT_FAILURE/WRITE_BLOCKED if finished, bytes, age_seconds,
   last_line) and `sessions[]` (id, directory, created, title = first prompt).

2. Derive a display state per session by joining what you know from the
   conversation and the data: `running` (a LIVE/RECENT dispatch matches it),
   `applied`/`done` (work verified or session concluded), `failed` (result
   TRANSIENT_FAILURE or an error-only log), `blocked` (WRITE_BLOCKED),
   `stale` (old, no outcome recorded).

3. If a widget/visualization tool is available in this session (e.g. a
   `show_widget` tool), render an HTML board; otherwise print the terminal
   fallback (step 4).

   Widget layout (keep it flat, use the host's CSS variables, no emoji):
   - Header row: title "ZCode control", snapshot time, and a Refresh button:
     `sendPrompt('/zcode-board refresh')`.
   - If any dispatch is LIVE/RECENT: a highlighted card with a short task
     name, state chip, and three small metric tiles — elapsed (tick it live
     with JS from `generated_at`), output bytes ("0 B — model working" is
     normal: ZCode buffers until it flushes), mode. Include session id,
     directory, and a "Tail log" button:
     `sendPrompt('Tail the ZCode dispatch log <log path> and summarize progress')`.
   - Below: recent sessions as bordered rows (not cards): state chip, short
     session id, one-line title, time, and for resumable sessions a Resume
     button: `sendPrompt('Resume ZCode session <full id> — continue: <ask me what to do>')`.
   - Status chip colors by role: running=accent, applied/done=success,
     failed=danger, blocked=warning, stale=neutral.

4. Terminal fallback: a compact markdown table — one row per dispatch/session
   with state, id, title, age — plus the exact resume command
   (`zcode --resume <id> --cwd <dir>`) under it.

5. If the user passed "refresh", skip commentary and just re-render with
   fresh data.

Never print API keys or config contents on the board.
