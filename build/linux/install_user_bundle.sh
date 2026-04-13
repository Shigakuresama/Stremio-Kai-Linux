#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf 'Usage: %s --stage <dir> [--install-dir <dir>] [--bin-dir <dir>] [--desktop-dir <dir>] [--icon-dir <dir>]\n' "${0##*/}" >&2
}

script_path="$(readlink -f "${BASH_SOURCE[0]}")"
script_dir="$(cd "$(dirname "$script_path")" && pwd)"
repo_root="$(cd "$script_dir/../.." && pwd)"

stage_dir=""
install_dir="${HOME}/.local/opt/stremio-kai"
bin_dir="${HOME}/.local/bin"
desktop_dir="${HOME}/.local/share/applications"
icon_dir="${HOME}/.local/share/icons/hicolor/256x256/apps"

while (($#)); do
  case "$1" in
    --stage)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      stage_dir="$2"
      shift 2
      ;;
    --install-dir)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      install_dir="$2"
      shift 2
      ;;
    --bin-dir)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      bin_dir="$2"
      shift 2
      ;;
    --desktop-dir)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      desktop_dir="$2"
      shift 2
      ;;
    --icon-dir)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      icon_dir="$2"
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
  printf 'missing staged app directory: %s\n' "$stage_dir" >&2
  exit 2
fi

for required in stremio stremio-runtime server.js portable_config; do
  if [[ ! -e "$stage_dir/$required" ]]; then
    printf 'staged app missing required payload: %s\n' "$stage_dir/$required" >&2
    exit 2
  fi
done

icon_source="$repo_root/packaging/linux/usr/share/icons/hicolor/256x256/apps/stremio-kai.png"
if [[ ! -f "$icon_source" ]]; then
  printf 'missing icon asset: %s\n' "$icon_source" >&2
  exit 2
fi

mkdir -p "$(dirname "$install_dir")" "$bin_dir" "$desktop_dir" "$icon_dir"

install_tmp="$(mktemp -d "$(dirname "$install_dir")/.stremio-kai-install.XXXXXX")"
trap 'rm -rf "$install_tmp"' EXIT

cp -a "$stage_dir/." "$install_tmp/"
rm -rf "$install_dir"
mv "$install_tmp" "$install_dir"
trap - EXIT

launcher_path="$bin_dir/stremio-kai"
cat > "$launcher_path" <<EOF_LAUNCHER
#!/usr/bin/env bash
set -euo pipefail

app_dir="$(cd "$(dirname "$install_dir")" && pwd)/$(basename "$install_dir")"

if [[ ! -x "\$app_dir/stremio" ]]; then
  printf 'stremio-kai: missing bundled launcher at %s\n' "\$app_dir/stremio" >&2
  exit 1
fi

exec "\$app_dir/stremio" "\$@"
EOF_LAUNCHER
chmod 755 "$launcher_path"

desktop_file="$desktop_dir/com.stremio.kai.desktop"
cat > "$desktop_file" <<EOF_DESKTOP
[Desktop Entry]
Type=Application
Version=1.0
Name=Stremio Kai
Comment=Stremio Kai desktop client
Exec=$launcher_path
Icon=stremio-kai
Terminal=false
StartupNotify=true
StartupWMClass=com.stremio.kai
Categories=AudioVideo;Video;
EOF_DESKTOP

install -Dm644 "$icon_source" "$icon_dir/stremio-kai.png"

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$desktop_dir" >/dev/null 2>&1 || true
fi

icon_theme_dir="$(dirname "$(dirname "$icon_dir")")"
if command -v gtk-update-icon-cache >/dev/null 2>&1 && [[ -d "$icon_theme_dir" ]]; then
  gtk-update-icon-cache -f "$icon_theme_dir" >/dev/null 2>&1 || true
fi

printf 'installed bundle: %s\n' "$install_dir"
printf 'installed launcher: %s\n' "$launcher_path"
printf 'installed desktop file: %s\n' "$desktop_file"
