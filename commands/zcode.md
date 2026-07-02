---
description: Dispatch a one-shot task to ZCode (Z.ai's GLM coding agent) and report the result
argument-hint: <task for ZCode>
---

Dispatch this task to the ZCode CLI headlessly, following the zcode-control skill:

Task: $ARGUMENTS

1. If `command -v zcode` fails, run the plugin's setup first:
   `bash "${CLAUDE_PLUGIN_ROOT}/skills/zcode-control/scripts/setup.sh"`
2. Dispatch via the bundled helper (handles timeout + session-id capture):
   `bash "${CLAUDE_PLUGIN_ROOT}/skills/zcode-control/scripts/dispatch.sh" -m build -d . "<task>"`
   For long tasks, run it in the background. Never use `-m yolo` unless the user
   explicitly asked for it; use `-m plan` if the user only wants analysis.
3. When it finishes, report: ZCode's final output, any files it changed, and the
   session id (`sess_...`) so the run can be continued later with `/zcode-resume`.
4. If it fails, diagnose using the skill's troubleshooting table — in particular,
   `[1310]` errors are Z.ai plan quota (report the reset time), not a config problem.
