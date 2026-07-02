# zcode-control

![One model plans. Another executes.](assets/banner.png)

[![license: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)
[![version](https://img.shields.io/badge/version-0.2.0-blue.svg)](CHANGELOG.md)
[![platform](https://img.shields.io/badge/platform-macOS-lightgrey.svg)](#requirements)

A Claude Code plugin that lets Claude drive **ZCode** (Z.ai's GLM-powered coding
agent desktop app) headlessly: one-command setup, one-shot task dispatch,
session resume, parallel delegation, and a background operator agent.

**Why:** ZCode ships a complete headless CLI *inside* its app bundle — it just
isn't on PATH and needs its own model config. This plugin wires both up
(without shipping any secrets) and teaches Claude how to use it, so Claude can
delegate work to a second, independently-billed coding agent.

## What you get

| component | what it does |
|---|---|
| **`zcode-control` skill** | the full playbook: setup, permission modes, sessions, parallel rules, config schema, troubleshooting |
| **`/zcode <task>`** | dispatch a one-shot task from the current project; reports output + session id |
| **`/zcode-setup`** | install/repair the CLI (shim + model config) |
| **`/zcode-status`** | version, configured models (key redacted), recent resumable sessions |
| **`/zcode-resume <sess_id\|latest> [follow-up]`** | continue a persisted session |
| **`/zcode-board`** | status board of live dispatches + recent sessions — renders as an interactive widget where the session has a widget tool (e.g. Claude desktop), terminal table otherwise |
| **`zcode-operator` agent** | fire-and-forget delegation: dispatches, monitors, verifies the result, reports back |
| **`scripts/setup.sh`** | idempotent bootstrap — shim at `~/.local/bin/zcode` + CLI config derived from *your* app sign-in |
| **`scripts/dispatch.sh`** | one-shot run or session resume (`-R`): hard timeout, live log + heartbeat, db-backed session capture, failure classification (`OK`/`TIMEOUT`/`TRANSIENT_FAILURE`/`WRITE_BLOCKED`), auto-retry |
| **`scripts/apply-files.sh`** | apply files emitted by a plan-mode run (the author→apply pattern for mutating tasks) |
| **`scripts/status.sh`** | live view: LIVE/RECENT/settled dispatch logs + recent sessions from the ZCode db; `--json` for boards and orchestrators |
| **`scripts/uninstall.sh`** | clean removal |

## Requirements

- macOS with **ZCode.app** installed (default `/Applications`; custom paths via `ZCODE_APP=`)
- Signed in to Z.AI in the ZCode app (or via `zcode login`)
- Claude Code — CLI, desktop app, IDE extension, or web; the plugin works anywhere Claude Code runs

## Install

In any Claude Code session (terminal CLI or the desktop app):

```
/plugin marketplace add eviano/zcode-control
/plugin install zcode-control@zcode-control
```

From a local checkout instead: `/plugin marketplace add /path/to/zcode-control`.

Then either run `/zcode <task>`, or just ask Claude to "run this in ZCode" —
the skill handles first-time setup automatically (or run `/zcode-setup` yourself).

## Usage examples

```
/zcode Fix the flaky date-parsing test in packages/api and make the suite pass
/zcode-status
/zcode-resume latest Also add a regression test for the fix
```

Parallel delegation (ask Claude): *"Spin up two ZCode tasks in separate
worktrees — one migrating the logger, one updating the docs — and verify both."*
Claude uses the `zcode-operator` agent + `dispatch.sh` for this.

Manual, no Claude involved:

```bash
bash skills/zcode-control/scripts/setup.sh
zcode --prompt "Summarize the failing tests in api/" --cwd ~/dev/myproject --mode plan
zcode -c                                   # resume latest session in cwd
bash skills/zcode-control/scripts/dispatch.sh -m plan -d ~/dev/myproject -t 1200 "task…"
bash skills/zcode-control/scripts/status.sh  # what's running / resumable
```

> **Heads-up on modes:** in headless runs, `edit`/`build` cannot actually write
> (ZCode's permission gate has no client to ask). For tasks that change files,
> the skill uses the **author→apply** pattern: a plan-mode run emits complete
> files via a strict `===FILE:` protocol, and `apply-files.sh` writes them —
> keeping write authority on your side. Details in the skill's §2.

## How it works

1. **Shim** — `~/.local/bin/zcode` runs the CLI bundled inside ZCode.app via
   Electron-as-Node (`ELECTRON_RUN_AS_NODE=1 …/ZCode …/Resources/glm/zcode.cjs`).
2. **Config** — the CLI reads `~/.zcode/cli/config.json` (separate from the
   desktop app's config). `setup.sh` generates it by copying the model provider
   you already signed into in the app — so **no secrets ever ship with this
   plugin**, and nothing is sent anywhere new.
3. **Skill + commands + agent** — teach Claude the CLI's real behavior:
   which permission modes actually work headlessly, session tracking via the
   ZCode sqlite db (`~/.zcode/cli/db/db.sqlite`), quota errors vs config errors
   vs transient server failures, and safe parallelization.

Any Anthropic- or OpenAI-compatible endpoint can be configured as a provider —
ZCode isn't locked to Z.ai models (see the skill's config-schema section).

## FAQ

**Does this work on Windows/Linux?** Setup is macOS-only for now (it relies on
the ZCode.app bundle layout). The skill's manual-config section applies anywhere
the CLI runs; PRs welcome.

**`[1310] Weekly/Monthly Limit Exhausted`?** That's your Z.ai plan quota, not a
bug — the error includes the reset time.

**Does it survive ZCode app updates?** Yes — the shim points at stable bundle
paths; rerun `/zcode-setup` if an update ever moves them.

**Claude Desktop?** Claude Code plugins install per-user (`/plugin` in any
session) and are then available in the desktop app's Claude Code sessions too.

## Security notes

- `--prompt` defaults to **yolo** mode (no permission gating). The skill,
  commands, and agent always pass an explicit mode and never use yolo unless
  you ask for it. Mutating work defaults to author→apply (plan mode +
  `apply-files.sh`), which also guards against path traversal in emitted files.
- `~/.zcode/cli/config.json` contains your Z.ai API key; setup chmods it `600`,
  and the skill instructs Claude to never print it. Don't commit or share it.
- `uninstall.sh` only removes what setup created (it checks the shim's
  provenance marker before deleting).

## License

MIT © [eviano](https://github.com/eviano)
