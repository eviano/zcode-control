---
description: Show ZCode CLI health — version, model config, and recent sessions
---

Report the current state of the ZCode headless CLI:

1. `zcode version` and `zcode doctor` (if `zcode` is missing, say so and point at /zcode-setup).
2. The configured model refs from `~/.zcode/cli/config.json` (`model.main` / `model.lite`
   and the provider ids). NEVER print `options.apiKey` — redact it.
3. Live and recent activity via the bundled helper:
   `bash "${CLAUDE_PLUGIN_ROOT}/skills/zcode-control/scripts/status.sh"`
   — dispatch logs marked LIVE/settled, plus recent sessions (id, directory,
   created, first-prompt title) from the sqlite db. This is the resumable-work
   view; the `~/.zcode/cli/exec` listing is unreliable for headless runs.

Present it as a short, readable summary, not raw dumps.
