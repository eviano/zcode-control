---
description: Dispatch a one-shot task to ZCode (Z.ai's GLM coding agent) and report the result
argument-hint: <task for ZCode>
---

Dispatch this task to the ZCode CLI headlessly, following the zcode-control skill:

Task: $ARGUMENTS

1. If `command -v zcode` fails, run the plugin's setup first:
   `bash "${CLAUDE_PLUGIN_ROOT}/skills/zcode-control/scripts/setup.sh"`
2. Pick the mode by what the task needs (headless `edit`/`build` CANNOT write
   — see the skill's mode table):
   - analysis/read-only → `-m plan`
   - task must change files → author→apply: dispatch `-m plan` with the FILE
     protocol appended to the prompt, then apply with
     `bash "${CLAUDE_PLUGIN_ROOT}/skills/zcode-control/scripts/apply-files.sh" -d . <dispatch-log>`
   - `-m yolo` only if the user explicitly asked for it.
3. Dispatch via the bundled helper (timeout, live log, session capture,
   failure classification):
   `bash "${CLAUDE_PLUGIN_ROOT}/skills/zcode-control/scripts/dispatch.sh" -m <mode> -d . "<task>"`
   Its first output line is `log: <path>` — for long tasks run it in the
   background and poll that log (or `status.sh`) on a bounded loop; never
   wait on a single wake-up.
4. When it finishes, report: ZCode's final output, any files applied, and the
   session id (`sess_...`) so the run can be continued later with `/zcode-resume`.
5. If it fails, use the exit code: 2 = timeout (resume the session), 3 =
   transient server failure (already auto-retried; persistent → `zcode doctor`),
   4 = write-blocked (switch to author→apply). `[1310]` errors are Z.ai plan
   quota (report the reset time), not a config problem.
