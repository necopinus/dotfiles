#!/usr/bin/env bash
# Check maple-proxy for upstream release movement and model catalog drift.
# Exit 0 when the pin and catalog are current, 1 when an update exists,
# 2 on check failure.
set -euo pipefail

# shellcheck disable=SC1091
source "$(dirname "$0")/../../../utils/pkgs/check-updates-lib.sh"
REPO="MaplePrivacyLabs/Maple"
DEFAULT_NIX="$(dirname "$0")/default.nix"
MODELS_JSON="$(dirname "$0")/../../models.json"
PORT="${MAPLE_PROXY_PORT:-8080}"

pinned=$(grep -oE 'version = "[0-9]+\.[0-9]+\.[0-9]+"' "$DEFAULT_NIX" | sed -E 's/.*"([0-9.]+)".*/\1/' || update_error "unable to find the pinned version in ${DEFAULT_NIX}")
[[ -n "$pinned" ]] || update_error "no pinned version found in ${DEFAULT_NIX}"

latest=$(fetch_json "https://api.github.com/repos/${REPO}/releases/latest" | python3 -c '
import json
import sys

try:
    tag = json.load(sys.stdin)["tag_name"]
    print(tag.removeprefix("v"))
except Exception as error:
    print(error, file=sys.stderr)
    sys.exit(1)
' || update_error "unable to determine the latest release for ${REPO}")

status=0
if [[ "$pinned" != "$latest" ]]; then
  echo "update available: ${pinned} -> ${latest}"
  echo "refresh the pin:"
  for arch in x86_64 aarch64; do
    echo "  nix store prefetch-file --json https://github.com/${REPO}/releases/download/v${latest}/maple-proxy-linux-${arch}.tar.gz"
  done
  echo "  set version and the per-platform hashes in ${DEFAULT_NIX}"
  status=1
fi

# Model catalog drift, best effort. The authoritative catalog is the running
# proxy's /v1/models endpoint, which needs an API key. maple-pass-key (on
# PATH when the bundle is active) fetches one from Proton Pass. Without a
# key or a reachable proxy, fall back to a manual-review reminder.
catalog=""
if command -v maple-pass-key >/dev/null 2>&1; then
  if key="$(maple-pass-key 2>/dev/null)"; then
    catalog="$(curl -fsS --connect-timeout 5 --max-time 30 "http://127.0.0.1:${PORT}/v1/models" -H "Authorization: Bearer ${key}" 2>/dev/null)" || catalog=""
  fi
fi

if [[ -n "$catalog" ]]; then
  if ! CATALOG="$catalog" python3 - "$MODELS_JSON" <<'EOF'
import json
import os
import sys

with open(sys.argv[1]) as handle:
    defined = json.load(handle)
catalog = json.loads(os.environ["CATALOG"])
entries = catalog.get("data", []) if isinstance(catalog, dict) else catalog
live = {entry["id"]: entry for entry in entries if isinstance(entry, dict) and "id" in entry}

drift = False
for model_id, config in defined.items():
    if model_id not in live:
        print(f"model drift: {model_id} is defined in models.json but missing from the live catalog")
        drift = True
        continue
    context = live[model_id].get("context_window")
    expected = config.get("limit", {}).get("context")
    if isinstance(context, int) and context != expected:
        print(f"model drift: {model_id} context window {expected} -> {context}")
        drift = True

for model_id, entry in live.items():
    if model_id in defined:
        continue
    tasks = entry.get("tasks") or []
    caps = entry.get("capabilities") or {}
    if isinstance(tasks, list) and "generate" in tasks and caps.get("tool_use"):
        print(f"note: the live catalog offers tool-capable chat model {model_id}, which models.json does not define")

if drift:
    print(f"refresh the catalog in {sys.argv[1]} (see https://maple.ai/docs/proxy/models)")
sys.exit(1 if drift else 0)
EOF
  then
    status=1
  fi
else
  echo "note: could not query the live model catalog (needs maple-pass-key and a running proxy on port ${PORT})"
  echo "  review models.json against https://maple.ai/docs/proxy/models or:"
  echo "  curl http://127.0.0.1:${PORT}/v1/models -H \"Authorization: Bearer \$MAPLE_API_KEY\""
fi

exit "$status"
