#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf 'Usage: %s --upstream <dir>\n' "${0##*/}" >&2
}

script_path="$(readlink -f "${BASH_SOURCE[0]}")"
script_dir="$(cd "$(dirname "$script_path")" && pwd)"
repo_root="$(cd "$script_dir/../.." && pwd)"
overlay_root="$repo_root/build/linux/upstream-overlay"
upstream=""

while (($#)); do
  case "$1" in
    --upstream)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      upstream="$2"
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

if [[ -z "$upstream" ]]; then
  usage
  exit 2
fi

if [[ ! -d "$upstream" || ! -f "$upstream/CMakeLists.txt" || ! -f "$upstream/src/main.cpp" ]]; then
  echo "upstream checkout missing required structure: $upstream" >&2
  exit 2
fi

files=(
  CMakeLists.txt
  src/main.cpp
  src/core/globals.h
  src/core/globals.cpp
  src/node/server.h
  src/node/server.cpp
  src/utils/helpers.h
  src/utils/helpers.cpp
  src/utils/config.h
  src/utils/config.cpp
  src/player/player.h
  src/player/player.cpp
  src/webview/webview.h
  src/webview/webview.cpp
  src/webview/kai_bridge.h
  src/webview/kai_bridge.cpp
  src/platform/linux_platform.h
  src/platform/linux_platform.cpp
)

printf 'Overlaid Linux files:\n'
for rel in "${files[@]}"; do
  printf '  %s\n' "$rel"
  mkdir -p "$(dirname "$upstream/$rel")"
  cp "$overlay_root/$rel" "$upstream/$rel"
done
