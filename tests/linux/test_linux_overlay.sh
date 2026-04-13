#!/usr/bin/env bash
set -euo pipefail

stage_dir="$(mktemp -d)"
trap 'rm -rf "$stage_dir"' EXIT

bash build/linux/assemble_linux_bundle.sh --stage "$stage_dir"

test -f "$stage_dir/portable_config/script-opts/thumbfast.conf"
grep -q '^mpv_path=mpv$' "$stage_dir/portable_config/script-opts/thumbfast.conf"
grep -q '^direct_io=no$' "$stage_dir/portable_config/script-opts/thumbfast.conf"
test -d "$stage_dir/portable_config/webmods"
