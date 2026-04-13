#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: assemble_linux_bundle.sh --stage <dir>
USAGE
}

stage_dir=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --stage)
      stage_dir="${2:-}"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ -z "$stage_dir" ]]; then
  echo "Missing required --stage argument" >&2
  usage >&2
  exit 2
fi

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/../.." && pwd)"

mkdir -p "$stage_dir"
rm -rf "$stage_dir/portable_config"
cp -a "$repo_root/portable_config/." "$stage_dir/portable_config/"
cp -a "$repo_root/build/linux/overlay/portable_config/." "$stage_dir/portable_config/"
