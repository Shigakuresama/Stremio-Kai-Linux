#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
workspace="$(mktemp -d)"
stage_dir="$workspace/stage"
install_dir="$workspace/install-root/stremio-kai"
bin_dir="$workspace/bin"
desktop_dir="$workspace/applications"
icon_dir="$workspace/icons/hicolor/256x256/apps"
trap 'rm -rf "$workspace"' EXIT

mkdir -p \
  "$stage_dir/portable_config/script-opts" \
  "$stage_dir/portable_config/webmods" \
  "$bin_dir" \
  "$desktop_dir" \
  "$icon_dir"

cat > "$stage_dir/stremio" <<'EOF_STAGE_STREMIO'
#!/usr/bin/env bash
printf 'stremio launcher\n'
EOF_STAGE_STREMIO
chmod +x "$stage_dir/stremio"

cat > "$stage_dir/stremio-runtime" <<'EOF_STAGE_RUNTIME'
#!/usr/bin/env bash
printf 'runtime\n'
EOF_STAGE_RUNTIME
chmod +x "$stage_dir/stremio-runtime"

cat > "$stage_dir/server.js" <<'EOF_STAGE_SERVER'
console.log('server');
EOF_STAGE_SERVER

cat > "$stage_dir/portable_config/stremio-settings.ini" <<'EOF_STAGE_SETTINGS'
[app]
first_run=false
EOF_STAGE_SETTINGS

test -f "$repo_root/build/linux/install_user_bundle.sh"
test -x "$repo_root/build/linux/install_user_bundle.sh"

"$repo_root/build/linux/install_user_bundle.sh" \
  --stage "$stage_dir" \
  --install-dir "$install_dir" \
  --bin-dir "$bin_dir" \
  --desktop-dir "$desktop_dir" \
  --icon-dir "$icon_dir"

test -x "$install_dir/stremio"
test -x "$install_dir/stremio-runtime"
test -f "$install_dir/server.js"
test -f "$install_dir/portable_config/stremio-settings.ini"

test -x "$bin_dir/stremio-kai"
launcher_output="$("$bin_dir/stremio-kai")"
grep -q '^stremio launcher$' <<<"$launcher_output"

desktop_file="$desktop_dir/com.stremio.kai.desktop"
test -f "$desktop_file"
grep -q '^Type=Application$' "$desktop_file"
grep -q '^Name=Stremio Kai$' "$desktop_file"
grep -q "^Exec=$bin_dir/stremio-kai$" "$desktop_file"
grep -q '^Icon=stremio-kai$' "$desktop_file"
grep -q '^StartupWMClass=com.stremio.kai$' "$desktop_file"
grep -q '^StartupNotify=true$' "$desktop_file"

test -f "$icon_dir/stremio-kai.png"
cmp "$repo_root/packaging/linux/usr/share/icons/hicolor/256x256/apps/stremio-kai.png" \
  "$icon_dir/stremio-kai.png"
