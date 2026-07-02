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

## 1. Preflight

```bash
command -v zcode && zcode version
```

If that fails, run the setup script bundled with this skill:

```bash
bash "<this skill's directory>/scripts/setup.sh"
```

It is idempotent and does three things:

1. Creates the PATH shim `~/.local/bin/zcode`:
   ```sh
   #!/bin/sh
   export ELECTRON_RUN_AS_NODE=1
   exec "/Applications/ZCode.app/Contents/MacOS/ZCode" \
        "/Applications/ZCode.app/Contents/Resources/glm/zcode.cjs" "$@"
   ```
2. Bootstraps `~/.zcode/cli/config.json` by copying the enabled model provider
   (API key included) out of the desktop app's own config at
   `~/.zcode/v2/config.json`. Prefers `zai-coding-plan`, falls back to any
   enabled provider with a key. Existing CLI config keys (e.g. `mcp`) are preserved.
3. Smoke-tests `zcode version`.

Requirements: macOS, ZCode.app installed in `/Applications`, and the user signed
in (in the app, or via `zcode login`). If setup reports no usable provider, ask
the user to sign in first, then rerun it.

## 2. Run a one-shot task

```bash
zcode --prompt "<task>" --cwd <project-dir> --mode build
```

**IMPORTANT — permission modes:** with `--prompt`, ZCode defaults to `yolo`
(fully unattended, no gating). Always pass an explicit `--mode`:

| mode | meaning |
|---|---|
| `plan` | read/analyze only — safe default for untrusted or exploratory work |
| `edit` | may edit files |
| `build` | may edit files and run commands — the usual choice for real tasks |
| `yolo` | everything, no gating — only when the user explicitly asks |

Useful flags: `--json` (machine-readable output), `--attach <path>` (include a
file with the prompt, repeatable), `--locale en-US`.

Tasks can take minutes: use a generous Bash timeout, or run in the background
and poll. For parallel dispatch, launch several `zcode --prompt` runs in
background shells — each gets its own persistent session. Never point two
concurrent tasks at the same working tree; give each its own git worktree.

## 3. Sessions

Sessions persist under `~/.zcode/cli/exec/` as `sess_<uuid>` directories.

```bash
zcode -c                      # resume the latest session for the current cwd
zcode --resume sess_<id>      # resume a specific session
zcode --target "<goal>"       # set/replace the session goal headlessly (--target-replace to overwrite)
```

When reporting results back, include the session id so the run can be continued later.

## 4. Other subcommands

- `zcode doctor` — runtime/packaging diagnostics
- `zcode skills list`, `zcode plugins list`, `zcode commands list`
- `zcode app-server` — ZCode Protocol stdio server, for embedding ZCode
  programmatically instead of shelling out per task
- `zcode login` / `zcode logout` — shared Z.AI OAuth credentials

## 5. CLI config schema (`~/.zcode/cli/config.json`)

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
  "Model config is missing").
- API keys may instead come from env: `ZCODE_API_KEY` or `<PROVIDER>_API_KEY`.
- This file is separate from the desktop app's `~/.zcode/v2/config.json`.
- It contains an API key: keep it mode 600 and never echo it into chat or logs.

## 6. Troubleshooting

| symptom | cause | fix |
|---|---|---|
| `Model config is missing` | no valid `model` key in CLI config | run `scripts/setup.sh` |
| `Model provider X is missing baseURL` | model ref without a matching `provider` block | add the provider entry (see schema above) |
| `[1310][Weekly/Monthly Limit Exhausted...]` | Z.ai coding-plan quota, NOT a config problem | wait for the reset time printed in the error, or switch `model.main` to another configured provider |
| auth / 401 errors | stale API key or logged out | re-sign-in in the app or `zcode login`, rerun setup.sh |
| shim fails to exec | ZCode.app missing or moved | verify `/Applications/ZCode.app` exists |
