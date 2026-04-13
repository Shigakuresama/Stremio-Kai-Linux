#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf 'Usage: %s --stage <dir> --launcher-bin <path> --runtime-bin <path-or-dir> --server-js <path-or-url> [--kai-assets <dir>] [--dry-run]\n' "${0##*/}" >&2
}

canonical_path() {
  python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$1"
}

script_path="$(readlink -f "${BASH_SOURCE[0]}")"
script_dir="$(cd "$(dirname "$script_path")" && pwd)"
repo_root="$(cd "$script_dir/../.." && pwd)"

stage_dir=""
launcher_bin=""
runtime_bin=""
server_js=""
kai_assets="$repo_root/portable_config"
dry_run=0

while (($#)); do
  case "$1" in
    --stage)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      stage_dir="$2"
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

if [[ -z "$stage_dir" || -z "$launcher_bin" || -z "$runtime_bin" || -z "$server_js" ]]; then
  usage
  exit 2
fi

if [[ ! -e "$launcher_bin" ]]; then
  printf 'missing launcher binary: %s\n' "$launcher_bin" >&2
  exit 2
fi

if [[ ! -e "$runtime_bin" ]]; then
  printf 'missing runtime payload: %s\n' "$runtime_bin" >&2
  exit 2
fi

if [[ ! -e "$kai_assets" ]]; then
  printf 'missing Kai assets: %s\n' "$kai_assets" >&2
  exit 2
fi

resolved_repo_root="$(canonical_path "$repo_root")"
resolved_stage_dir="$(canonical_path "$stage_dir")"

case "$resolved_stage_dir" in
  "$resolved_repo_root"|"$resolved_repo_root"/*)
    printf 'Refusing to stage output inside the source tree: %s\n' "$stage_dir" >&2
    exit 2
    ;;
esac

rm -rf "$stage_dir"
mkdir -p "$stage_dir"

if [[ -d "$runtime_bin" ]]; then
  printf '%s: staging runtime directory -> %s\n' "${0##*/}" "$stage_dir"
  cp -a "$runtime_bin/." "$stage_dir/"
else
  printf '%s: staging runtime entrypoint -> %s/stremio-runtime\n' "${0##*/}" "$stage_dir"
  install -Dm755 "$runtime_bin" "$stage_dir/stremio-runtime"
fi

printf '%s: staging launcher -> %s/stremio\n' "${0##*/}" "$stage_dir"
install -Dm755 "$launcher_bin" "$stage_dir/stremio"

if [[ -f "$stage_dir/stremio-runtime" ]]; then
  chmod +x "$stage_dir/stremio-runtime"
fi

if [[ "$server_js" == http://* || "$server_js" == https://* ]]; then
  if ((dry_run)); then
    printf '%s: dry-run would download server.js from %s\n' "${0##*/}" "$server_js"
    cat > "$stage_dir/server.js" <<'EOF_SERVER_STUB'
// dry-run server.js placeholder
EOF_SERVER_STUB
  else
    printf '%s: fetching server.js -> %s/server.js\n' "${0##*/}" "$stage_dir"
    curl -fsSL "$server_js" -o "$stage_dir/server.js"
  fi
else
  printf '%s: staging server.js -> %s/server.js\n' "${0##*/}" "$stage_dir"
  install -Dm644 "$server_js" "$stage_dir/server.js"
fi

printf '%s: staging Kai assets -> %s/portable_config\n' "${0##*/}" "$stage_dir"
rm -rf "$stage_dir/portable_config"
mkdir -p "$stage_dir/portable_config"
cp -a "$kai_assets/." "$stage_dir/portable_config/"

if ((dry_run)); then
  printf '[dry-run] %s completed staging without compilation\n' "${0##*/}"
fi
