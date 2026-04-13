#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf 'Usage: %s --source <upstream checkout> --build-dir <dir> [--dry-run]\n' "${0##*/}" >&2
}

source_dir=""
build_dir=""
dry_run=0

while (($#)); do
  case "$1" in
    --source)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      source_dir="$2"
      shift 2
      ;;
    --build-dir)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      build_dir="$2"
      shift 2
      ;;
    --dry-run)
      dry_run=1
      shift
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

if [[ -z "$source_dir" || -z "$build_dir" ]]; then
  usage
  exit 2
fi

if [[ ! -f "$source_dir/CMakeLists.txt" ]]; then
  printf 'source checkout missing CMakeLists.txt: %s\n' "$source_dir" >&2
  exit 2
fi

mkdir -p "$build_dir"

if ((dry_run)); then
  printf '[dry-run] %s planning Linux shell build\n' "${0##*/}"
  printf '[dry-run] cmake -S %q -B %q\n' "$source_dir" "$build_dir"
  printf '[dry-run] cmake --build %q --parallel\n' "$build_dir"
  exit 0
fi

cmake -S "$source_dir" -B "$build_dir"
cmake --build "$build_dir" --parallel
