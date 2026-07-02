#!/usr/bin/env bash
# Remove what zcode-control's setup.sh created on this machine.
# Leaves ~/.zcode (sessions, credentials, the CLI model config) untouched by
# default, since the desktop app and your Z.AI login share that directory.
#
# usage: uninstall.sh [--purge-cli-config]
set -euo pipefail

SHIM="$HOME/.local/bin/zcode"

if [[ -f "$SHIM" ]] && grep -q "zcode-control setup.sh" "$SHIM"; then
  rm "$SHIM"
  echo "removed shim: $SHIM"
elif [[ -f "$SHIM" ]]; then
  echo "skipped: $SHIM exists but was not created by zcode-control — leaving it alone."
else
  echo "shim: not installed"
fi

if [[ "${1:-}" == "--purge-cli-config" ]]; then
  CLI_CONFIG="$HOME/.zcode/cli/config.json"
  if [[ -f "$CLI_CONFIG" ]]; then
    rm "$CLI_CONFIG"
    echo "removed CLI model config: $CLI_CONFIG"
  fi
fi
echo "done."
