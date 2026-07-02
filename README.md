# zcode-control

A Claude Code plugin that lets Claude drive **ZCode** (Z.ai's GLM-powered coding
agent desktop app) headlessly: set it up in one command, dispatch one-shot coding
tasks, resume sessions, and run tasks in parallel.

ZCode ships a complete headless CLI *inside* its app bundle — it just isn't on
PATH and needs its own model config. This plugin wires both up and teaches
Claude how to use it.

## What you get

- **`zcode-control` skill** — everything Claude needs to know: setup, permission
  modes, session resume, parallel dispatch, config schema, troubleshooting.
- **`/zcode <task>`** — slash command that dispatches a one-shot task to ZCode
  from the current project and reports the result + session id.
- **`scripts/setup.sh`** — idempotent bootstrap: creates the `~/.local/bin/zcode`
  shim and generates `~/.zcode/cli/config.json` from the model provider you
  already configured in the ZCode desktop app. **No secrets ship with this
  plugin** — the API key is copied locally from your own app config.

## Requirements

- macOS with **ZCode.app** installed in `/Applications`
- Signed in to Z.AI in the ZCode app (or via `zcode login`)
- Claude Code

## Install

From a marketplace clone of this repo:

```
/plugin marketplace add <github-user>/zcode-control
/plugin install zcode-control@zcode-control
```

Or from a local checkout:

```
/plugin marketplace add /path/to/zcode-control
/plugin install zcode-control@zcode-control
```

Then either run `/zcode <task>`, or just ask Claude to "run this in ZCode" —
the skill handles first-time setup automatically.

## Manual usage (no Claude)

```bash
bash skills/zcode-control/scripts/setup.sh
zcode --prompt "Fix the failing test in api/" --cwd ~/dev/myproject --mode build
zcode -c                      # resume latest session in cwd
```

## Security notes

- `--prompt` defaults to **yolo** mode (no permission gating). The skill and
  `/zcode` command always pass an explicit mode (`plan`/`edit`/`build`) and
  never use yolo unless you ask for it.
- `~/.zcode/cli/config.json` contains your Z.ai API key; setup chmods it `600`.
  Don't commit or share it.
- Errors like `[1310] Weekly/Monthly Limit Exhausted` are your Z.ai plan quota,
  not a bug — the error includes the reset time.

## License

MIT
