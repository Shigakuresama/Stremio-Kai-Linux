#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf 'Usage: %s --stage <dir>\n' "${0##*/}" >&2
}

stage_dir=""

while (($#)); do
  case "$1" in
    --stage)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      stage_dir="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      usage
      exit 2
      ;;
  esac
done

if [[ -z "$stage_dir" ]]; then
  usage
  exit 2
fi

if [[ ! -d "$stage_dir" ]]; then
  printf 'missing staged bundle directory: %s\n' "$stage_dir" >&2
  exit 2
fi

for required in stremio stremio-runtime server.js portable_config portable_config/webmods; do
  if [[ ! -e "$stage_dir/$required" ]]; then
    printf 'staged bundle missing required payload: %s\n' "$stage_dir/$required" >&2
    exit 2
  fi
done

if [[ ! -x "$stage_dir/stremio" ]]; then
  printf 'staged launcher is not executable: %s\n' "$stage_dir/stremio" >&2
  exit 2
fi

if [[ ! -f "$stage_dir/portable_config/script-opts/thumbfast.conf" ]]; then
  printf 'missing portable thumbfast config: %s\n' "$stage_dir/portable_config/script-opts/thumbfast.conf" >&2
  exit 2
fi

grep -q '^mpv_path=mpv$' "$stage_dir/portable_config/script-opts/thumbfast.conf"
grep -q '^direct_io=no$' "$stage_dir/portable_config/script-opts/thumbfast.conf"

check_linked_dependencies() {
  local binary="$1"
  local file_output ldd_output

  file_output="$(file -b "$binary")"
  case "$file_output" in
    *ELF*)
      ldd_output="$(ldd "$binary")"
      if grep -q 'not found' <<<"$ldd_output"; then
        printf 'unresolved dynamic dependencies for %s\n%s\n' "$binary" "$ldd_output" >&2
        exit 2
      fi
      ;;
  esac
}

check_linked_dependencies "$stage_dir/stremio"
check_linked_dependencies "$stage_dir/stremio-runtime"

printf 'staged bundle smoke test passed: %s\n' "$stage_dir"
