#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
workspace="$(mktemp -d)"
stage_dir="$workspace/stage"
output_dir="$workspace/output"
portable_extract="$workspace/portable-extract"
trap 'rm -rf "$workspace"' EXIT

mkdir -p \
  "$stage_dir/portable_config/script-opts" \
  "$stage_dir/portable_config/webmods" \
  "$output_dir" \
  "$portable_extract"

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

test -f "$repo_root/packaging/linux/DEBIAN/control"
test -f "$repo_root/packaging/linux/usr/bin/stremio-kai"
test -f "$repo_root/packaging/linux/usr/share/applications/stremio-kai.desktop"
test -f "$repo_root/packaging/linux/usr/share/icons/hicolor/256x256/apps/stremio-kai.png"
test -x "$repo_root/build/linux/package_linux.sh"

grep -q '^Package: stremio-kai$' "$repo_root/packaging/linux/DEBIAN/control"
grep -q '^Exec=/usr/bin/stremio-kai$' "$repo_root/packaging/linux/usr/share/applications/stremio-kai.desktop"
grep -q '^Icon=stremio-kai$' "$repo_root/packaging/linux/usr/share/applications/stremio-kai.desktop"
grep -q 'dpkg-deb --build' "$repo_root/build/linux/package_linux.sh"
grep -q 'tar -czf' "$repo_root/build/linux/package_linux.sh"

"$repo_root/build/linux/package_linux.sh" \
  --stage "$stage_dir" \
  --version "1.2.3" \
  --output-dir "$output_dir"

test -f "$output_dir/stremio-kai_1.2.3_amd64.deb"
test -f "$output_dir/stremio-kai_1.2.3_linux_x64.tar.gz"

test "$(dpkg-deb -f "$output_dir/stremio-kai_1.2.3_amd64.deb" Package)" = "stremio-kai"
test "$(dpkg-deb -f "$output_dir/stremio-kai_1.2.3_amd64.deb" Version)" = "1.2.3"

tar -tzf "$output_dir/stremio-kai_1.2.3_linux_x64.tar.gz" | grep -q '^stremio-kai/stremio-kai$'
tar -tzf "$output_dir/stremio-kai_1.2.3_linux_x64.tar.gz" | grep -q '^stremio-kai/stremio$'
tar -tzf "$output_dir/stremio-kai_1.2.3_linux_x64.tar.gz" | grep -q '^stremio-kai/portable_config/stremio-settings.ini$'
! tar -tzf "$output_dir/stremio-kai_1.2.3_linux_x64.tar.gz" | grep -q '^usr/'

tar -xzf "$output_dir/stremio-kai_1.2.3_linux_x64.tar.gz" -C "$portable_extract"
"$portable_extract/stremio-kai/stremio-kai" > "$workspace/portable-run.log"
grep -q '^stremio launcher$' "$workspace/portable-run.log"
