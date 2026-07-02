#!/usr/bin/env bash
# zcode-control setup: put the ZCode CLI on PATH and give it a model config.
# Idempotent — safe to rerun. No secrets ship with this script; the model
# provider (API key included) is copied from the ZCode desktop app's own
# config on THIS machine.
set -euo pipefail

APP="/Applications/ZCode.app"
ELECTRON_BIN="$APP/Contents/MacOS/ZCode"
CLI_BUNDLE="$APP/Contents/Resources/glm/zcode.cjs"
SHIM="$HOME/.local/bin/zcode"

if [[ "$(uname)" != "Darwin" ]]; then
  echo "error: this setup currently supports macOS only (ZCode.app bundle layout)." >&2
  exit 1
fi

if [[ ! -x "$ELECTRON_BIN" || ! -f "$CLI_BUNDLE" ]]; then
  echo "error: ZCode.app not found at $APP — install ZCode first (https://zcode.dev), then rerun." >&2
  exit 1
fi

# 1. PATH shim
mkdir -p "$HOME/.local/bin"
cat > "$SHIM" <<'SHIM_EOF'
#!/bin/sh
# ZCode CLI shim — runs the CLI bundled inside ZCode.app via Electron-as-Node.
export ELECTRON_RUN_AS_NODE=1
exec "/Applications/ZCode.app/Contents/MacOS/ZCode" "/Applications/ZCode.app/Contents/Resources/glm/zcode.cjs" "$@"
SHIM_EOF
chmod +x "$SHIM"
echo "shim: $SHIM"

case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) echo "warning: ~/.local/bin is not on PATH — add it to your shell profile." >&2 ;;
esac

# 2. Model config for the CLI (separate from the desktop app's config)
python3 - <<'PY_EOF'
import json, os, sys

cli_path = os.path.expanduser("~/.zcode/cli/config.json")
app_path = os.path.expanduser("~/.zcode/v2/config.json")

cfg = {}
if os.path.exists(cli_path):
    with open(cli_path) as f:
        cfg = json.load(f)

if cfg.get("model"):
    print(f"model config: already present in {cli_path} — leaving as-is")
    sys.exit(0)

if not os.path.exists(app_path):
    print("error: no ZCode app config found — open ZCode.app and sign in "
          "(or run `zcode login`), then rerun this script.", file=sys.stderr)
    sys.exit(2)

with open(app_path) as f:
    app = json.load(f)
providers = app.get("provider", {})

PREFERRED = ["zai-coding-plan", "zai", "bigmodel-coding-plan", "bigmodel"]

def score(item):
    pid, p = item
    if not p.get("enabled"):
        return -1
    if not (p.get("options") or {}).get("apiKey"):
        return -1
    for i, k in enumerate(PREFERRED):
        if k in pid:
            return 100 - i
    return 1

candidates = sorted(providers.items(), key=score, reverse=True)
if not candidates or score(candidates[0]) < 0:
    print("error: no enabled provider with an API key in the ZCode app config — "
          "sign in to ZCode first, then rerun this script.", file=sys.stderr)
    sys.exit(2)

pid, p = candidates[0]
models = p.get("models") or []
model_ids = list(models.keys()) if isinstance(models, dict) else list(models)
if not model_ids:
    print(f"error: provider {pid} lists no models — pick a model in the ZCode app "
          "once, then rerun this script.", file=sys.stderr)
    sys.exit(2)

main = model_ids[0]
lite = next((m for m in model_ids
             if m != main and any(t in m.lower() for t in ("turbo", "flash", "air", "lite"))),
            None)

cfg.setdefault("provider", {})[pid] = {
    "kind": p.get("kind", "anthropic"),
    "name": p.get("name", pid),
    "options": p.get("options", {}),
    "models": {m: {} for m in model_ids},
}
cfg["model"] = {"main": f"{pid}/{main}"}
if lite:
    cfg["model"]["lite"] = f"{pid}/{lite}"

os.makedirs(os.path.dirname(cli_path), exist_ok=True)
with open(cli_path, "w") as f:
    json.dump(cfg, f, indent=2)
os.chmod(cli_path, 0o600)
print(f"model config: {pid} main={main}" + (f" lite={lite}" if lite else ""))
PY_EOF

# 3. Smoke test
echo "smoke test: zcode version -> $("$SHIM" version)"
echo "done. Try: zcode --prompt 'Say READY' --cwd \"\$(mktemp -d)\" --mode plan"
