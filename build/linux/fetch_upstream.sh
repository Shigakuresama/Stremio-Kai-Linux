#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source_file="$script_dir/upstream-source.json"
dest=""

usage() {
  printf 'usage: %s --dest <path>\n' "${0##*/}" >&2
}

while (($#)); do
  case "$1" in
    --dest)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      dest="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      if [[ -z "$dest" ]]; then
        dest="$1"
        shift
      else
        usage
        exit 2
      fi
      ;;
  esac
done

if [[ -z "$dest" ]]; then
  usage
  exit 2
fi

mapfile -t upstream < <(
  python3 - "$source_file" <<'PY'
import json
import sys

with open(sys.argv[1], "r", encoding="utf-8") as fh:
    data = json.load(fh)

print(data["repo"])
print(data["ref"])
PY
)

repo="${upstream[0]}"
ref="${upstream[1]}"

git clone "$repo" "$dest" >/dev/null
(
  cd "$dest"
  git checkout --quiet "$ref"
  git rev-parse HEAD
)
