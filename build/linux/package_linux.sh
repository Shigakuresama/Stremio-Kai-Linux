#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf 'Usage: %s --stage <dir> --version <version> --output-dir <dir>\n' "${0##*/}" >&2
}

script_path="$(readlink -f "${BASH_SOURCE[0]}")"
script_dir="$(cd "$(dirname "$script_path")" && pwd)"
repo_root="$(cd "$script_dir/../.." && pwd)"

stage_dir=""
version=""
output_dir=""

while (($#)); do
  case "$1" in
    --stage)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      stage_dir="$2"
      shift 2
      ;;
    --version)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      version="$2"
      shift 2
      ;;
    --output-dir)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      output_dir="$2"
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

if [[ -z "$stage_dir" || -z "$version" || -z "$output_dir" ]]; then
  usage
  exit 2
fi

if [[ ! -d "$stage_dir" ]]; then
  printf 'missing staged app directory: %s\n' "$stage_dir" >&2
  exit 2
fi

for required in stremio stremio-runtime server.js portable_config; do
  if [[ ! -e "$stage_dir/$required" ]]; then
    printf 'staged app missing required payload: %s\n' "$stage_dir/$required" >&2
    exit 2
  fi
done

if [[ ! -f "$repo_root/packaging/linux/DEBIAN/control" ]]; then
  printf 'missing packaging control file: %s\n' "$repo_root/packaging/linux/DEBIAN/control" >&2
  exit 2
fi

mkdir -p "$output_dir"
workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT

deb_root="$workdir/deb-root"
portable_root="$workdir/portable-root/stremio-kai"
mkdir -p "$deb_root" "$portable_root"

cp -a "$repo_root/packaging/linux/." "$deb_root/"

python3 - "$deb_root/DEBIAN/control" "$version" <<'PY'
from pathlib import Path
import sys

control_path = Path(sys.argv[1])
version = sys.argv[2]
text = control_path.read_text(encoding="utf-8")
if "__VERSION__" not in text:
    raise SystemExit("control file is missing __VERSION__ placeholder")
control_path.write_text(text.replace("__VERSION__", version), encoding="utf-8")
PY

mkdir -p "$deb_root/usr/lib/stremio-kai"
cp -a "$stage_dir/." "$deb_root/usr/lib/stremio-kai/"
cp -a "$stage_dir/." "$portable_root/"

cat > "$portable_root/stremio-kai" <<'EOF_PORTABLE_LAUNCHER'
#!/usr/bin/env bash
set -euo pipefail

script_path="$(readlink -f "${BASH_SOURCE[0]}")"
script_dir="$(cd "$(dirname "$script_path")" && pwd)"

if [[ ! -x "$script_dir/stremio" ]]; then
  printf 'stremio-kai: missing bundled launcher at %s\n' "$script_dir/stremio" >&2
  exit 1
fi

exec "$script_dir/stremio" "$@"
EOF_PORTABLE_LAUNCHER
chmod 755 "$portable_root/stremio-kai"

deb_output="$output_dir/stremio-kai_${version}_amd64.deb"
tar_output="$output_dir/stremio-kai_${version}_linux_x64.tar.gz"

dpkg-deb --build "$deb_root" "$deb_output" >/dev/null
tar -czf "$tar_output" -C "$workdir/portable-root" stremio-kai

printf '%s\n' "$deb_output"
printf '%s\n' "$tar_output"
