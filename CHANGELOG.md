# Changelog

## 0.4.0 — 2026-07-03

- **New `/zcode-board`**: a status board of live dispatches and recent
  sessions. Renders as an interactive HTML widget in sessions that have a
  widget tool (Claude desktop app) — live elapsed ticker, state chips,
  refresh / tail-log / resume actions via `sendPrompt` — with a terminal
  table fallback everywhere else.
- **`status.sh --json`**: machine-readable state (`dispatches[]` +
  `sessions[]`) powering the board and any external orchestrator.
- **`dispatch.sh -R <sess_id>`**: resume a session with the same timeout,
  live log, heartbeat, and failure classification as a fresh dispatch
  (previously resumes bypassed all monitoring).
- **Liveness vs. silence fixed**: ZCode buffers output while reasoning, so an
  empty log for 10+ minutes is normal. dispatch.sh now touches its log on
  every heartbeat (status.sh's LIVE state means "alive", not "chatty"),
  reports "awaiting first output (model working)" instead of the alarming
  "no growth", and tracks real mid-stream stalls separately. New RECENT state
  (<10 min) between LIVE and settled.
- Resumed dispatches report the resumed session id instead of "none".

## 0.3.0 — 2026-07-03

Lessons from a real multi-round orchestration session (a full app-UI overhaul
driven end-to-end through this plugin) baked into the tooling:

- **Headless write-block documented and detected.** `edit`/`build` modes cannot
  write in headless runs ("No permission client configured"). The mode table
  now tells the truth; `dispatch.sh` warns up front and classifies the outcome
  as `WRITE_BLOCKED` (exit 4).
- **New author→apply pattern + `apply-files.sh`.** The reliable way to get file
  changes without yolo: plan-mode run emits files via a strict
  `===FILE: path=== / ===END FILE===` protocol; `apply-files.sh` extracts and
  writes them (dry-run flag, path-traversal guards, auto fence-stripping).
- **Live progress.** `dispatch.sh` prints its log path as the first output
  line for `tail -f`, and heartbeats elapsed time + log size (flagging
  no-growth stalls) every 30s. New `status.sh` shows LIVE vs settled dispatch
  logs and recent sessions.
- **Reliable session capture.** Session ids now come from ZCode's sqlite db
  (`~/.zcode/cli/db/db.sqlite`, matched by directory + start time, subagent
  sessions excluded) instead of diffing `exec/` — which missed headless
  sessions and once led to resuming a wrong, unrelated session. Docs now warn
  to verify a session's title before `--resume`.
- **Failure classification + auto-retry.** Transient server errors ("Turn
  execution failed") are detected and retried once by default (`-r N`);
  distinct exit codes for OK/timeout/transient/write-blocked so orchestrators
  can branch instead of guessing.
- **Operator agent rewritten** around the above: author→apply by default for
  mutating tasks, bounded polling instead of trusting single background
  wake-ups (they die silently), failure-class-specific recovery, session-title
  verification, and a "verify against the running app, not just the diff"
  reporting bar.
- `/zcode` and `/zcode-status` commands updated to match.

## 0.2.0 — 2026-07-02

- New `dispatch.sh` helper: hard timeout, parallel-safe session-id capture,
  resume hint in output.
- New `uninstall.sh` (removes the shim; `--purge-cli-config` for full cleanup).
- New commands: `/zcode-setup`, `/zcode-status`, `/zcode-resume`.
- New `zcode-operator` agent for fire-and-forget delegation with verification.
- `setup.sh`: multi-location app discovery (`/Applications`, `~/Applications`,
  `ZCODE_APP` override), clearer errors, shim provenance marker.
- Expanded skill: dispatch helper, parallel-delegation rules, custom
  (Anthropic/OpenAI-compatible) providers, fuller troubleshooting.
- Manifest: repository/homepage metadata.

## 0.1.0 — 2026-07-02

- Initial release: `zcode-control` skill, `/zcode` command, `setup.sh`
  (PATH shim + model-config bootstrap from the ZCode desktop app).
