---
description: Dispatch a one-shot task to ZCode (Z.ai's GLM coding agent) and report the result
argument-hint: <task for ZCode>
---

Dispatch this task to the ZCode CLI headlessly, following the zcode-control skill:

Task: $ARGUMENTS

1. If `command -v zcode` fails, run the setup script from the zcode-control skill
   (`skills/zcode-control/scripts/setup.sh` in this plugin) first.
2. Run the task from the current project directory:
   `zcode --prompt "<task>" --cwd . --mode build`
   Use a generous timeout or run it in the background — agent tasks can take minutes.
   Never use `--mode yolo` unless the user explicitly asked for it.
3. When it finishes, report: ZCode's final output, any files it changed, and the
   session id (`sess_...`) so the run can be continued later with `zcode --resume`.
4. If it fails, diagnose using the skill's troubleshooting table — in particular,
   `[1310]` errors are Z.ai plan quota (report the reset time), not a config problem.
