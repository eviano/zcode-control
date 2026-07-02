---
name: zcode-control
description: >-
  Drive ZCode (Z.ai's GLM-powered coding agent desktop app) headlessly from the
  terminal: set up the zcode CLI (PATH shim + model config), dispatch one-shot
  coding tasks with --prompt, resume persisted sessions, run tasks in parallel,
  and diagnose config/auth/quota errors. Use when the user asks to run, dispatch,
  or delegate a task to ZCode or GLM, to control ZCode, or to set up the zcode
  CLI. NOT for using the ZCode GUI or for calling the Z.ai API directly.
---

# ZCode headless control

ZCode is Z.ai's GLM coding agent (macOS Electron app, bundle id `dev.zcode.app`).
The app bundles a complete headless CLI — it just isn't on PATH and keeps its
own config, separate from the desktop app's. This skill wires it up and drives it.

Bundled scripts (in this skill's `scripts/` directory):

| script | purpose |
|---|---|
| `setup.sh` | create the PATH shim + bootstrap the CLI model config (idempotent) |
| `dispatch.sh` | run a one-shot task (or resume one with `-R sess_id`): hard timeout, live log + heartbeat, db-backed session-id capture, failure classification, auto-retry on transient errors |
| `apply-files.sh` | write files emitted by a plan-mode run via the FILE protocol (the author→apply pattern) |
| `status.sh` | show LIVE/RECENT/settled dispatch logs and recent sessions; `--json` for boards/orchestrators; tail/follow a log |
| `uninstall.sh` | remove the shim (`--purge-cli-config` also removes the CLI config) |

## 1. Preflight

```bash
command -v zcode && zcode version
```

If that fails, run `bash scripts/setup.sh` (from this skill's directory). It:

1. Creates the PATH shim `~/.local/bin/zcode`:
   ```sh
   #!/bin/sh
   export ELECTRON_RUN_AS_NODE=1
   exec "/Applications/ZCode.app/Contents/MacOS/ZCode" \
        "/Applications/ZCode.app/Contents/Resources/glm/zcode.cjs" "$@"
   ```
   (Non-standard install location? `ZCODE_APP=/path/to/ZCode.app setup.sh`.)
2. Bootstraps `~/.zcode/cli/config.json` by copying the enabled model provider
   (API key included) out of the desktop app's own config at
   `~/.zcode/v2/config.json`. Prefers `zai-coding-plan`, falls back to any
   enabled provider with a key. Existing CLI config keys (e.g. `mcp`) are preserved.
3. Smoke-tests `zcode version`.

Requirements: macOS, ZCode.app installed, and the user signed in (in the app,
or via `zcode login`). If setup reports no usable provider, ask the user to
sign in first, then rerun it. You cannot complete the OAuth flow yourself.

## 2. Run a one-shot task

Prefer the dispatch helper:

```bash
bash scripts/dispatch.sh -m plan -d <project-dir> -t 900 "<task>"
```

It prints `log: <path>` on its first line (tail -f it for live progress),
heartbeats elapsed/log-size to stderr every 30s, resolves the session id from
ZCode's sqlite db (directory + start-time — immune to the exec-dir race), and
classifies the outcome: exit 0 OK, 2 TIMEOUT (session usually resumable),
3 TRANSIENT_FAILURE (server-side "Turn execution failed"; auto-retried `-r`
times, default 1), 4 WRITE_BLOCKED (see below).

Or raw:

```bash
zcode --prompt "<task>" --cwd <project-dir> --mode plan
```

**IMPORTANT — permission modes vs headless reality:** with `--prompt`, ZCode
defaults to `yolo` (fully unattended). Always pass an explicit mode — but know
what actually works headlessly:

| mode | nominal meaning | headless reality |
|---|---|---|
| `plan` | read/analyze only | works — the workhorse (see author→apply below) |
| `edit` | may edit files | **broken**: every write fails with "No permission client configured" |
| `build` | edits + commands | **broken**: same — gated tools have no client to approve them |
| `yolo` | everything, ungated | works — only with explicit user authorization |

The gate ZCode uses for `edit`/`build` requires an interactive permission
client that headless runs don't have. dispatch.sh warns when you pick them and
reports `WRITE_BLOCKED` when it happens.

### The author→apply pattern (mutating tasks without yolo)

1. Add the FILE protocol to the task prompt:
   > For every file you change, output exactly:
   > `===FILE: relative/path===`, the complete file contents, `===END FILE===`.
   > Full files, no truncation.
2. Dispatch with `-m plan`.
3. Apply: `bash scripts/apply-files.sh -d <project-dir> <dispatch-log>`
   (`-n` = dry-run preview; rejects absolute/`..` paths; strips one enclosing
   markdown fence). Then run the project's own lint/build/tests yourself.

This keeps the write authority (and blame) on the orchestrating side, works
today, and produces reviewable logs of exactly what was applied.

## 2b. Progress & monitoring

- `bash scripts/status.sh` — dispatch logs marked LIVE (touched <60s ago) /
  RECENT (<10 min) / settled, with last output line, plus recent sessions
  from the db. dispatch.sh touches its log on every heartbeat, so LIVE means
  "the run is alive" even when zcode has produced zero output yet.
- `bash scripts/status.sh --json` — the same as machine-readable JSON
  (`dispatches[]` + `sessions[]`) for boards, widgets, and orchestrators.
- `bash scripts/status.sh -f <log>` — follow a run live.
- **An empty log is not a stall.** ZCode buffers heavily while reasoning and
  often flushes output only near the end — 10+ quiet minutes on a big task is
  normal. Trust the heartbeat/mtime for liveness, the trailer
  (`--- dispatch result ---`) for completion.
- Orchestrators: poll on a bounded loop (≤120s) instead of trusting one
  background wake-up; a log untouched for 5+ minutes with no trailer is a
  dead run — investigate it.
- Don't watch for a `zcode` process (`pgrep zcode.cjs` misses it); the log
  file is the reliable signal.
- `/zcode-board` renders all of this as a status board (HTML widget where a
  widget tool is available, terminal table otherwise).

## 3. Parallel delegation

- Launch several `dispatch.sh` runs in background shells — each gets its own
  persistent session and detects its own session id safely.
- **Never point two concurrent tasks at the same working tree.** Give each its
  own directory or git worktree.
- For fire-and-forget delegation with verification, use the plugin's
  `zcode-operator` agent instead of managing dispatches inline.

## 4. Sessions

The source of truth is ZCode's sqlite db at `~/.zcode/cli/db/db.sqlite`
(table `session`: `id`, `directory`, `title` = first prompt, `time_created`
in ms; subagent sessions are prefixed `sess_subagent_`). Some state also
lands under `~/.zcode/cli/exec/`, but headless runs don't reliably create
`sess_*` dirs there — query the db, not the directory listing.

```bash
zcode -c                                          # resume latest session for this cwd
zcode --resume sess_<id> --prompt "<follow-up>"   # continue a session headlessly
bash scripts/dispatch.sh -R sess_<id> -m plan -d <dir> "<follow-up>"  # resume with timeout+log+classification
zcode --target "<goal>"                           # set the session goal (--target-replace to overwrite)
```

Prefer the `-R` form for anything longer than a one-line question — it gets
the same monitoring and failure classification as a fresh dispatch.

**Resume the right session:** before `--resume`, confirm the session's `title`
(first prompt) matches the task you dispatched — `status.sh` shows it.
Blind `zcode -c` / "latest for cwd" has resumed unrelated sessions when
multiple agents share a directory.

When reporting results, always include the session id so the run can be continued.

## 5. Other subcommands

- `zcode doctor` — runtime/packaging diagnostics
- `zcode skills list`, `zcode plugins list`, `zcode commands list` — ZCode's own
  skills/plugins (it has its own ecosystem, incl. iOS-simulator and
  android-emulator plugins bundled with the app)
- `zcode app-server` — ZCode Protocol stdio server, for embedding ZCode
  programmatically instead of shelling out per task
- `zcode login` / `zcode logout` — shared Z.AI OAuth credentials

## 6. CLI config schema (`~/.zcode/cli/config.json`)

```json
{
  "model": {
    "main": "builtin:zai-coding-plan/GLM-5.2",
    "lite": "builtin:zai-coding-plan/GLM-5-Turbo"
  },
  "provider": {
    "builtin:zai-coding-plan": {
      "kind": "anthropic",
      "name": "Z.ai - Coding Plan",
      "options": {
        "apiKey": "<key>",
        "baseURL": "https://api.z.ai/api/anthropic",
        "apiKeyRequired": true
      },
      "models": { "GLM-5.2": {}, "GLM-5-Turbo": {} }
    }
  },
  "mcp": { "servers": {} }
}
```

- Model refs MUST be `"provider/model"` strings (a bare object fails as
  "Model config is missing"). `main` is the working model; `lite` handles cheap
  auxiliary calls.
- API keys may instead come from env: `ZCODE_API_KEY` or `<PROVIDER>_API_KEY`.
- Any Anthropic-compatible or OpenAI-compatible endpoint can be a provider
  (`kind`: `anthropic` | `openai` | `openai-compatible` + `options.baseURL`) —
  ZCode is not locked to Z.ai models.
- This file is separate from the desktop app's `~/.zcode/v2/config.json`.
- It contains an API key: keep it mode 600 and never echo it into chat or logs.

## 7. Troubleshooting

| symptom | cause | fix |
|---|---|---|
| `Model config is missing` | no valid `model` key in CLI config | run `scripts/setup.sh` |
| `Model provider X is missing baseURL` | model ref without a matching `provider` block | add the provider entry (see schema above) |
| `[1310][Weekly/Monthly Limit Exhausted...]` | Z.ai coding-plan quota, NOT a config problem | wait for the reset time printed in the error, or switch `model.main` to another configured provider |
| auth / 401 errors | stale API key or logged out | re-sign-in in the app or `zcode login`, rerun setup.sh |
| shim fails to exec | ZCode.app missing or moved | rerun setup.sh (it re-resolves the app path; `ZCODE_APP=` for custom locations) |
| app update changed things | bundle layout is stable across updates | rerun setup.sh to regenerate the shim |
| `No permission client configured` on every Write/Edit | headless `edit`/`build` mode — gated tools have no client to approve them | use the author→apply pattern (§2) or, with explicit user authorization, yolo |
| `Error: Turn execution failed (traceId: ...)` and a near-empty log | transient Z.ai server-side failure | retry (dispatch.sh does once automatically); persistent → `zcode doctor` + check quota |
| dispatch reports `session: none` | headless runs don't always create `exec/sess_*` dirs | query the db (`status.sh` does): `~/.zcode/cli/db/db.sqlite`, table `session`, filter by `directory` + `time_created` |
| resumed session has wrong context | resumed "latest for cwd" while several agents share the dir | always verify the session `title` matches your dispatched task before `--resume` |
| plan-mode run "finished" but no files changed | plan mode is read-only by design | that's the author→apply flow: extract with `apply-files.sh`, files are also in the ExitPlanMode payload |
