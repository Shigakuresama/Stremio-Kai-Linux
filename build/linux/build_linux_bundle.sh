#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf 'Usage: %s --dest <dir> --workspace <dir> [--source <upstream checkout>] [--launcher-bin <path>] --runtime-bin <path-or-dir> [--server-js <path-or-url>] [--kai-assets <dir>] [--dry-run]\n' "${0##*/}" >&2
}

script_path="$(readlink -f "${BASH_SOURCE[0]}")"
script_dir="$(cd "$(dirname "$script_path")" && pwd)"
repo_root="$(cd "$script_dir/../.." && pwd)"

dest=""
workspace=""
source_dir=""
launcher_bin=""
runtime_bin=""
server_js=""
kai_assets="$repo_root/portable_config"
dry_run=0

resolve_server_js_from_source() {
  local source_root="$1"
  local version_details="$source_root/version/version-details.json"

  if [[ ! -f "$version_details" ]]; then
    printf '%s: unable to resolve server.js; missing %s\n' "${0##*/}" "$version_details" >&2
    return 1
  fi

  python3 - "$version_details" <<'PY'
import json
import sys

with open(sys.argv[1], "r", encoding="utf-8") as fh:
    data = json.load(fh)

server_js = data.get("files", {}).get("server.js", {}).get("url", "")
if not server_js:
    raise SystemExit("version-details.json missing files.server.js.url")

print(server_js)
PY
}

while (($#)); do
  case "$1" in
    --dest)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      dest="$2"
      shift 2
      ;;
    --workspace)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      workspace="$2"
      shift 2
      ;;
    --source)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      source_dir="$2"
      shift 2
      ;;
    --launcher-bin)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      launcher_bin="$2"
      shift 2
      ;;
    --runtime-bin)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      runtime_bin="$2"
      shift 2
      ;;
    --server-js)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      server_js="$2"
      shift 2
      ;;
    --kai-assets)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      kai_assets="$2"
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

if [[ -z "$dest" || -z "$workspace" || -z "$runtime_bin" ]]; then
  usage
  exit 2
fi

if [[ -z "$launcher_bin" ]]; then
  launcher_bin="$workspace/build/stremio"
fi

upstream_dir="$workspace/upstream"
build_dir="$workspace/build"

mkdir -p "$workspace" "$build_dir"

if ((dry_run)); then
  if [[ -n "$source_dir" ]]; then
    upstream_dir="$source_dir"
    printf '%s: using provided upstream source %s\n' "${0##*/}" "$upstream_dir"
  else
    printf '%s: dry-run would fetch upstream source into %s\n' "${0##*/}" "$upstream_dir"
  fi
  printf '[dry-run] fetch_upstream.sh --dest %q\n' "$upstream_dir"
  printf '[dry-run] sync_upstream_overlay.sh --upstream %q\n' "$upstream_dir"
  printf '[dry-run] build_linux_shell.sh --source %q --build-dir %q\n' "$upstream_dir" "$build_dir"
  if [[ ! -e "$launcher_bin" ]]; then
    mkdir -p "$(dirname "$launcher_bin")"
    cat > "$launcher_bin" <<'EOF_LAUNCHER'
#!/usr/bin/env bash
printf 'dry-run launcher stub\n'
EOF_LAUNCHER
    chmod +x "$launcher_bin"
    printf '%s: generated dry-run launcher stub at %s\n' "${0##*/}" "$launcher_bin"
  fi
else
  if [[ -n "$source_dir" ]]; then
    upstream_dir="$source_dir"
    printf '%s: using provided upstream source %s\n' "${0##*/}" "$upstream_dir"
  else
    printf '%s: fetching upstream source into %s\n' "${0##*/}" "$upstream_dir"
    "$repo_root/build/linux/fetch_upstream.sh" --dest "$upstream_dir"
  fi

  printf '%s: syncing Linux overlay into %s\n' "${0##*/}" "$upstream_dir"
  "$repo_root/build/linux/sync_upstream_overlay.sh" --upstream "$upstream_dir"

  printf '%s: building Linux shell in %s\n' "${0##*/}" "$build_dir"
  "$repo_root/build/linux/build_linux_shell.sh" \
    --source "$upstream_dir" \
    --build-dir "$build_dir"
fi

if [[ -z "$server_js" ]]; then
  if ((dry_run)) && [[ -z "$source_dir" ]]; then
    printf '%s: --server-js is required for dry-run without --source\n' "${0##*/}" >&2
    exit 2
  fi
  server_js="$(resolve_server_js_from_source "$upstream_dir")"
  printf '%s: resolved server.js from upstream metadata -> %s\n' "${0##*/}" "$server_js"
fi

printf '%s: staging runtime into %s\n' "${0##*/}" "$dest"
stage_args=(
  --stage "$dest"
  --launcher-bin "$launcher_bin"
  --runtime-bin "$runtime_bin"
  --server-js "$server_js"
  --kai-assets "$kai_assets"
)
if ((dry_run)); then
  stage_args+=(--dry-run)
  printf '[dry-run] stage_linux_runtime.sh --stage %q --launcher-bin %q --runtime-bin %q --server-js %q --kai-assets %q\n' \
    "$dest" "$launcher_bin" "$runtime_bin" "$server_js" "$kai_assets"
fi
"$repo_root/build/linux/stage_linux_runtime.sh" "${stage_args[@]}"

printf '%s: assembling Linux bundle in %s\n' "${0##*/}" "$dest"
"$repo_root/build/linux/assemble_linux_bundle.sh" --stage "$dest" --kai-assets "$kai_assets"
if ((dry_run)); then
  printf '[dry-run] assemble_linux_bundle.sh --stage %q\n' "$dest"
fi

printf 'bundle_dir=%s\n' "$dest"
