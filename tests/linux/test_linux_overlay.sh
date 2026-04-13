#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
assembler="$repo_root/build/linux/assemble_linux_bundle.sh"
stage_dir="$(mktemp -d)"
sandbox="$(mktemp -d)"
trap 'rm -rf "$stage_dir" "$sandbox"' EXIT
sandbox_assembler="$sandbox/build/linux/assemble_linux_bundle.sh"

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
cp "$repo_root/build/linux/assemble_linux_bundle.sh" "$sandbox/build/linux/assemble_linux_bundle.sh"
cp "$repo_root/build/linux/overlay/portable_config/script-opts/thumbfast.conf" "$sandbox/build/linux/overlay/portable_config/script-opts/thumbfast.conf"
cp -a "$repo_root/portable_config/." "$sandbox/portable_config/"
chmod +x "$sandbox/build/linux/assemble_linux_bundle.sh"

set +e
guard_output="$(
  cd /tmp && bash "$sandbox_assembler" --stage "$sandbox" 2>&1
)"
guard_rc=$?
set -e

test "$guard_rc" -ne 0
grep -q 'Refusing to use source tree as stage directory' <<<"$guard_output"

set +e
subtree_output="$(
  cd /tmp && bash "$sandbox_assembler" --stage "$sandbox/portable_config/nested-stage" 2>&1
)"
subtree_rc=$?
set -e

test "$subtree_rc" -ne 0
grep -q 'Refusing to stage portable_config inside the source portable_config tree' <<<"$subtree_output"

set +e
overlay_root_output="$(
  cd /tmp && bash "$sandbox_assembler" --stage "$sandbox/build/linux/overlay/portable_config" 2>&1
)"
overlay_root_rc=$?
set -e

test "$overlay_root_rc" -ne 0
grep -q 'Refusing to stage portable_config inside the source overlay portable_config tree' <<<"$overlay_root_output"

set +e
overlay_subtree_output="$(
  cd /tmp && bash "$sandbox_assembler" --stage "$sandbox/build/linux/overlay/portable_config/nested-stage" 2>&1
)"
overlay_subtree_rc=$?
set -e

test "$overlay_subtree_rc" -ne 0
grep -q 'Refusing to stage portable_config inside the source overlay portable_config tree' <<<"$overlay_subtree_output"

set +e
missing_output="$(
  cd /tmp && bash "$assembler" --stage 2>&1
)"
missing_rc=$?
set -e

test "$missing_rc" -ne 0
grep -q 'Missing required --stage argument' <<<"$missing_output"
grep -q 'Usage: assemble_linux_bundle.sh --stage <dir>' <<<"$missing_output"
