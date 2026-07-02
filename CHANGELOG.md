# Changelog

## 0.2.0 — 2026-07-02

- New `dispatch.sh` helper: hard timeout, parallel-safe session-id capture,
  resume hint in output.
- New `uninstall.sh` (removes the shim; `--purge-cli-config` for full cleanup).
- New commands: `/zcode-setup`, `/zcode-status`, `/zcode-resume`.
- New `zcode-operator` agent for fire-and-forget delegation with verification.
- `setup.sh`: multi-location app discovery (`/Applications`, `~/Applications`,
  `ZCODE_APP` override), clearer errors, shim provenance marker.
- Expanded skill: dispatch helper, parallel-delegation rules, custom
  (Anthropic/OpenAI-compatible) providers, fuller troubleshooting.
- Manifest: repository/homepage metadata.

## 0.1.0 — 2026-07-02

- Initial release: `zcode-control` skill, `/zcode` command, `setup.sh`
  (PATH shim + model-config bootstrap from the ZCode desktop app).
