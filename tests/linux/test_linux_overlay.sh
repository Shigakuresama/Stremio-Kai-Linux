#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
assembler="$repo_root/build/linux/assemble_linux_bundle.sh"
stage_dir="$(mktemp -d)"
sandbox="$(mktemp -d)"
trap 'rm -rf "$stage_dir" "$sandbox"' EXIT
sandbox_assembler="$sandbox/build/linux/assemble_linux_bundle.sh"

check_rejects_repo_path() {
  local path="$1"
  local expected="$2"
  local output rc

  set +e
  output="$(
    cd /tmp && bash "$sandbox_assembler" --stage "$path" 2>&1
  )"
  rc=$?
  set -e

  test "$rc" -ne 0
  grep -q "$expected" <<<"$output"
}

(
  cd /tmp
  bash "$assembler" --stage "$stage_dir"
)

thumbfast="$stage_dir/portable_config/script-opts/thumbfast.conf"
test -f "$thumbfast"
grep -q '^socket=$' "$thumbfast"
grep -q '^scale_factor=1$' "$thumbfast"
grep -q '^direct_io=no$' "$thumbfast"
grep -q '^mpv_path=mpv$' "$thumbfast"
test -d "$stage_dir/portable_config/webmods"

mkdir -p "$sandbox/build/linux/overlay/portable_config/script-opts"
mkdir -p "$sandbox/portable_config"
mkdir -p "$sandbox/portable_config/nested-stage"
mkdir -p "$sandbox/build/linux/overlay/nested"
cp "$repo_root/build/linux/assemble_linux_bundle.sh" "$sandbox/build/linux/assemble_linux_bundle.sh"
cp "$repo_root/build/linux/overlay/portable_config/script-opts/thumbfast.conf" "$sandbox/build/linux/overlay/portable_config/script-opts/thumbfast.conf"
cp -a "$repo_root/portable_config/." "$sandbox/portable_config/"
chmod +x "$sandbox/build/linux/assemble_linux_bundle.sh"
check_rejects_repo_path "$sandbox" 'Refusing to stage output inside the source tree'
check_rejects_repo_path "$sandbox/portable_config/nested-stage" 'Refusing to stage output inside the source tree'
check_rejects_repo_path "$sandbox/build/linux/overlay/portable_config" 'Refusing to stage output inside the source tree'
check_rejects_repo_path "$sandbox/build/linux/overlay/portable_config/nested-stage" 'Refusing to stage output inside the source tree'
check_rejects_repo_path "$sandbox/build/linux" 'Refusing to stage output inside the source tree'
check_rejects_repo_path "$sandbox/build/linux/overlay/nested" 'Refusing to stage output inside the source tree'

set +e
missing_output="$(
  cd /tmp && bash "$assembler" --stage 2>&1
)"
missing_rc=$?
set -e

test "$missing_rc" -ne 0
grep -q 'Missing required --stage argument' <<<"$missing_output"
grep -q 'Usage: assemble_linux_bundle.sh --stage <dir>' <<<"$missing_output"
