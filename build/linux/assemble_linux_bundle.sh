#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: assemble_linux_bundle.sh --stage <dir> [--kai-assets <dir>]
USAGE
}

canonical_path() {
  python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$1"
}

merge_thumbfast_overrides() {
  python3 - "$1" "$2" "$3" <<'PY'
import re
import sys

base_path, override_path, output_path = sys.argv[1:]

overrides = {}
with open(override_path, encoding="utf-8") as override_file:
    for raw_line in override_file:
        line = raw_line.rstrip("\n")
        stripped = line.strip()
        if not stripped or stripped.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        overrides[key.strip()] = value

applied = set()
lines = []
with open(base_path, encoding="utf-8") as base_file:
    for raw_line in base_file:
        line = raw_line.rstrip("\n")
        match = re.match(r"^([A-Za-z0-9_]+)=(.*)$", line)
        if match and match.group(1) in overrides:
            key = match.group(1)
            lines.append(f"{key}={overrides[key]}")
            applied.add(key)
        else:
            lines.append(line)

for key, value in overrides.items():
    if key not in applied:
        lines.append(f"{key}={value}")

with open(output_path, "w", encoding="utf-8") as output_file:
    output_file.write("\n".join(lines) + "\n")
PY
}

stage_dir=""
kai_assets=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --stage)
      if [[ $# -lt 2 || -z "${2:-}" ]]; then
        echo "Missing required --stage argument" >&2
        usage >&2
        exit 2
      fi
      stage_dir="${2:-}"
      shift 2
      ;;
    --kai-assets)
      if [[ $# -lt 2 || -z "${2:-}" ]]; then
        echo "Missing required --kai-assets argument" >&2
        usage >&2
        exit 2
      fi
      kai_assets="${2:-}"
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

script_path="$(canonical_path "${BASH_SOURCE[0]}")"
script_dir="$(cd "$(dirname "$script_path")" && pwd)"
repo_root="$(cd "$script_dir/../.." && pwd)"

if [[ -z "$stage_dir" ]]; then
  echo "Missing required --stage argument" >&2
  usage >&2
  exit 2
fi

if [[ -z "$kai_assets" ]]; then
  kai_assets="$repo_root/portable_config"
fi

if [[ ! -d "$kai_assets" ]]; then
  echo "Missing Kai assets directory: $kai_assets" >&2
  exit 2
fi
resolved_repo_root="$(canonical_path "$repo_root")"
resolved_stage_dir="$(canonical_path "$stage_dir")"

case "$resolved_stage_dir" in
  "$resolved_repo_root"|"$resolved_repo_root"/*)
    echo "Refusing to stage output inside the source tree: $stage_dir" >&2
    exit 2
    ;;
esac

mkdir -p "$stage_dir"
rm -rf "$stage_dir/portable_config"
cp -a "$kai_assets/." "$stage_dir/portable_config/"
cp -a "$repo_root/build/linux/overlay/portable_config/." "$stage_dir/portable_config/"
cp "$kai_assets/script-opts/thumbfast.conf" "$stage_dir/portable_config/script-opts/thumbfast.conf"

base_thumbfast="$stage_dir/portable_config/script-opts/thumbfast.conf"
override_thumbfast="$repo_root/build/linux/overlay/portable_config/script-opts/thumbfast.conf"
merge_thumbfast_overrides "$base_thumbfast" "$override_thumbfast" "$base_thumbfast"
