#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
manifest="$repo_root/build/linux/upstream-source.json"
script="$repo_root/build/linux/fetch_upstream.sh"
workspace="$(mktemp -d)"
trap 'rm -rf "$workspace"' EXIT

readarray -t expected < <(
  python3 - "$manifest" <<'PY'
import json
import sys

with open(sys.argv[1], "r", encoding="utf-8") as fh:
    data = json.load(fh)

print(data["repo"])
print(data["ref"])
print(data["sha"])
PY
)

expected_repo="${expected[0]}"
expected_ref="${expected[1]}"
expected_sha="${expected[2]}"

actual_output="$(
  cd "$workspace"
  "$script" --dest "$workspace/upstream"
)"

test -d "$workspace/upstream/.git"
test "$(git -C "$workspace/upstream" remote get-url origin)" = "$expected_repo"
test "$(git -C "$workspace/upstream" rev-parse HEAD)" = "$expected_sha"
test "$(git -C "$workspace/upstream" rev-parse --verify "$expected_ref^{commit}")" = "$expected_sha"
test "$actual_output" = "$expected_sha"
