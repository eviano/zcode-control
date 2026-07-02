---
description: Install/repair the ZCode headless CLI (PATH shim + model config)
---

Set up the ZCode headless CLI on this machine:

1. Run: `bash "${CLAUDE_PLUGIN_ROOT}/skills/zcode-control/scripts/setup.sh"`
2. If it succeeds, confirm with `zcode version` and `zcode doctor`, and summarize
   what was configured (provider + main/lite model refs — NEVER print the API key).
3. If it fails because ZCode.app is missing, tell the user to install ZCode first.
   If it fails because no signed-in provider was found, tell the user to open
   ZCode.app and sign in to Z.AI (or run `zcode login`), then run /zcode-setup again.
