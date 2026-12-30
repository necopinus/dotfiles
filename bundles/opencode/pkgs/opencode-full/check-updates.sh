#!/usr/bin/env bash
# Check opencode-full for upstream movement and release asset drift.
#
# opencode-full repackages the official GitHub release binary because the
# Nixpkgs build omits the web UI assets (NixOS/nixpkgs#607511). Compares the
# pinned version in default.nix against the newest upstream tag, and verifies
# the pinned release-asset hashes against the release's SHA256SUMS.
#
# Exit 0 when the pin and asset hashes are current, 1 when an update exists,
# 2 on check failure.
set -euo pipefail

# shellcheck disable=SC1091
source "$(dirname "$0")/../../../utils/pkgs/check-updates-lib.sh"
REPO="anomalyco/opencode"
DEFAULT_NIX="$(dirname "$0")/default.nix"

pinned=$(grep -oE 'version = "[0-9]+\.[0-9]+\.[0-9]+"' "$DEFAULT_NIX" | sed -E 's/.*"([0-9.]+)".*/\1/' || update_error "unable to find the pinned version in ${DEFAULT_NIX}")
[[ -n "$pinned" ]] || update_error "no pinned version found in ${DEFAULT_NIX}"
latest=$(latest_tag "$REPO")
latest="${latest#v}"

echo "pinned: ${pinned}"
echo "latest: ${latest}"

status=0
if [[ "$pinned" != "$latest" ]]; then
  echo "update available: ${pinned} -> ${latest}"
  echo "refresh the pin:"
  echo "  curl -fsSL https://github.com/anomalyco/opencode/releases/download/v${latest}/SHA256SUMS"
  echo "  set version and asset hashes in ${DEFAULT_NIX}"
  status=1
fi

# The package embeds hashes for every supported platform, so compare them with
# the pinned release's SHA256SUMS to catch a partial update.
sums=$(fetch_url "https://github.com/anomalyco/opencode/releases/download/v${pinned}/SHA256SUMS")
hash_drift=$(printf '%s\n' "$sums" | python3 -c '
import base64
import re
import sys

sums = {}
for line in sys.stdin:
    parts = line.split()
    if len(parts) == 2:
        sums[parts[1]] = parts[0]

text = open(sys.argv[1], encoding="utf-8").read()
assets = re.findall(r"asset = \"([^\"]+)\";\s+hash = \"sha256-([A-Za-z0-9+/=]+)\";", text)
if not assets:
    sys.exit(1)
for asset, encoded in assets:
    expected = sums.get(asset)
    actual = base64.b64decode(encoded).hex()
    if expected != actual:
        shown = expected or "missing"
        print(f"{asset}: pinned {actual}, release {shown}")
' "$DEFAULT_NIX" || update_error "unable to read pinned asset hashes from ${DEFAULT_NIX}")

if [[ -n "$hash_drift" ]]; then
  echo "asset hash drift against v${pinned} SHA256SUMS:"
  printf '%s\n' "$hash_drift"
  echo "update the release hashes in ${DEFAULT_NIX}"
  status=1
fi

if [[ "$status" -eq 0 ]]; then
  echo "opencode-full is up to date"
fi
exit "$status"
