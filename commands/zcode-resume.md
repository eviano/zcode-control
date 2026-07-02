---
description: Continue a persisted ZCode session, optionally with a follow-up task
argument-hint: <sess_id | latest> [follow-up instructions]
---

Continue a ZCode session: $ARGUMENTS

1. Parse the arguments: the first token is a session id (`sess_...`) or the word
   `latest`; anything after it is a follow-up instruction.
2. For `latest`, find the most recent session: `ls -t ~/.zcode/cli/exec | grep '^sess_' | head -1`.
3. With a follow-up: `zcode --resume <sess_id> --prompt "<follow-up>" --mode build`
   (long timeout or background — same rules as /zcode; never yolo unless asked).
   Without a follow-up, just report the session's state (its directory under
   `~/.zcode/cli/exec/` shows what it was doing) and ask what to send it.
4. Report ZCode's output and the session id again when done.
