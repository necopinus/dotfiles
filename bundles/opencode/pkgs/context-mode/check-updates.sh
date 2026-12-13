#!/usr/bin/env bash
# Check context-mode for upstream movement and skill-mix drift.
#
# Compares the pinned npm version in default.nix against the npm registry.
# Also compares the skills upstream ships at the latest tag against the
# skills wired into OpenCode in bundles/opencode/default.nix: v2 deleted
# the routing skill and keeps only command skills (upstream ADR-0004), so
# a release can change the skill mix without changing anything else.
#
# Exit 0 when the pin and skill mix are current, 1 when an update exists,
# 2 on check failure.
set -euo pipefail

# shellcheck disable=SC1091
source "$(dirname "$0")/../../../utils/pkgs/check-updates-lib.sh"
REPO="mksglu/context-mode"
DEFAULT_NIX="$(dirname "$0")/default.nix"
BUNDLE_NIX="$(dirname "$0")/../../default.nix"

pinned=$(grep -oE 'version = "[0-9]+\.[0-9]+\.[0-9]+"' "$DEFAULT_NIX" | sed -E 's/.*"([0-9.]+)".*/\1/' || update_error "unable to find the pinned version in ${DEFAULT_NIX}")
[[ -n "$pinned" ]] || update_error "no pinned version found in ${DEFAULT_NIX}"
latest=$(latest_npm_version "context-mode")

echo "pinned: ${pinned}"
echo "latest: ${latest}"

# Skills upstream ships at the latest tag, one name per line.
upstream_skills=$(fetch_url "https://api.github.com/repos/${REPO}/git/trees/v${latest}?recursive=1" | python3 -c '
import json
import re
import sys

data = json.load(sys.stdin)
names = set()
for entry in data.get("tree", []):
    match = re.fullmatch(r"skills/([a-z0-9-]+)/SKILL\.md", entry["path"])
    if match:
        names.add(match.group(1))
for name in sorted(names):
    print(name)
')
[[ -n "$upstream_skills" ]] || update_error "no skills found in the v${latest} tree"

# Skills wired into OpenCode from the local package.
wired_skills=$(grep -oE 'lib/context-mode/skills/[a-z0-9-]+' "$BUNDLE_NIX" | sed 's|.*/||' | sort -u)

status=0
if [[ "$pinned" != "$latest" ]]; then
  echo "update available: ${pinned} -> ${latest}"
  echo "refresh the pin:"
  echo "  nix store prefetch-file --json https://registry.npmjs.org/context-mode/-/context-mode-${latest}.tgz"
  echo "  set version and src.hash in ${DEFAULT_NIX}"
  status=1
fi

if [[ "$upstream_skills" != "$wired_skills" ]]; then
  echo "skill mix drift (wired in ${BUNDLE_NIX} vs upstream v${latest}):"
  diff <(printf '%s\n' "$wired_skills") <(printf '%s\n' "$upstream_skills") || true
  echo "update the skills block in ${BUNDLE_NIX} to match"
  status=1
fi

if [[ "$status" -eq 0 ]]; then
  echo "context-mode is up to date"
fi
exit "$status"
