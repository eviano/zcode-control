---
description: Show ZCode CLI health — version, model config, and recent sessions
---

Report the current state of the ZCode headless CLI:

1. `zcode version` and `zcode doctor` (if `zcode` is missing, say so and point at /zcode-setup).
2. The configured model refs from `~/.zcode/cli/config.json` (`model.main` / `model.lite`
   and the provider ids). NEVER print `options.apiKey` — redact it.
3. The 5 most recent sessions: `ls -lt ~/.zcode/cli/exec | grep sess_ | head -5`
   with their last-modified times, so the user knows what's resumable.

Present it as a short, readable summary, not raw dumps.
