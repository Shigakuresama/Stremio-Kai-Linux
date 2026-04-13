#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
workspace="$(mktemp -d)"
trap 'rm -rf "$workspace"' EXIT

fake_source="$workspace/upstream-source"
fake_build="$workspace/build"
fake_stage="$workspace/stage"
fake_bundle="$workspace/bundle"
fake_runtime="$workspace/runtime"
fake_launcher="$workspace/stremio"
fake_server_js="$workspace/server.js"
custom_kai_assets="$workspace/custom-kai-assets"

mkdir -p "$fake_source/src" "$fake_build" "$fake_stage" "$fake_bundle" "$fake_runtime" "$custom_kai_assets"

cat > "$fake_source/CMakeLists.txt" <<'EOF_CMAKE'
cmake_minimum_required(VERSION 3.16)
project(stremio VERSION "5.0.20")
EOF_CMAKE

cat > "$fake_source/src/main.cpp" <<'EOF_MAIN'
int main() {
  return 0;
}
EOF_MAIN

cat > "$fake_launcher" <<'EOF_LAUNCHER'
#!/usr/bin/env bash
printf 'launcher\n'
EOF_LAUNCHER
chmod +x "$fake_launcher"

cat > "$fake_runtime/stremio-runtime" <<'EOF_RUNTIME'
#!/usr/bin/env bash
printf 'runtime\n'
EOF_RUNTIME
chmod +x "$fake_runtime/stremio-runtime"

cat > "$fake_runtime/runtime-note.txt" <<'EOF_NOTE'
runtime bundle fixture
EOF_NOTE

cat > "$fake_server_js" <<'EOF_SERVER'
console.log('server');
EOF_SERVER

cp -a "$repo_root/portable_config/." "$custom_kai_assets/"
mkdir -p "$custom_kai_assets/webmods/Custom"
cat > "$custom_kai_assets/webmods/Custom/marker.txt" <<'EOF_CUSTOM'
custom kai assets
EOF_CUSTOM

shell_plan="$(
  "$repo_root/build/linux/build_linux_shell.sh" \
    --source "$fake_source" \
    --build-dir "$fake_build" \
    --dry-run
)"

grep -q "cmake -S $fake_source" <<<"$shell_plan"
grep -q "cmake --build $fake_build" <<<"$shell_plan"
test ! -e "$fake_build/CMakeCache.txt"

stage_plan="$(
  "$repo_root/build/linux/stage_linux_runtime.sh" \
    --stage "$fake_stage" \
    --launcher-bin "$fake_launcher" \
    --runtime-bin "$fake_runtime" \
    --server-js "$fake_server_js" \
    --kai-assets "$repo_root/portable_config" \
    --dry-run
)"

grep -q 'stage_linux_runtime.sh' <<<"$stage_plan"
test -x "$fake_stage/stremio"
test -x "$fake_stage/stremio-runtime"
test -f "$fake_stage/server.js"
test -f "$fake_stage/portable_config/script-opts/thumbfast.conf"
test -d "$fake_stage/portable_config/webmods"
cmp -s "$fake_launcher" "$fake_stage/stremio"
cmp -s "$fake_runtime/stremio-runtime" "$fake_stage/stremio-runtime"
cmp -s "$fake_server_js" "$fake_stage/server.js"

bundle_plan="$(
  "$repo_root/build/linux/build_linux_bundle.sh" \
    --dest "$fake_bundle" \
    --workspace "$workspace/workspace" \
    --source "$fake_source" \
    --runtime-bin "$fake_runtime" \
    --server-js "$fake_server_js" \
    --kai-assets "$custom_kai_assets" \
    --dry-run
)"

grep -q 'fetch_upstream.sh' <<<"$bundle_plan"
grep -q 'sync_upstream_overlay.sh' <<<"$bundle_plan"
grep -q 'build_linux_shell.sh' <<<"$bundle_plan"
grep -q 'stage_linux_runtime.sh' <<<"$bundle_plan"
grep -q 'assemble_linux_bundle.sh' <<<"$bundle_plan"

test -x "$workspace/workspace/build/stremio"
grep -q 'dry-run launcher stub' "$workspace/workspace/build/stremio"
test -x "$fake_bundle/stremio"
test -x "$fake_bundle/stremio-runtime"
test -f "$fake_bundle/server.js"
test -f "$fake_bundle/portable_config/script-opts/thumbfast.conf"
test -d "$fake_bundle/portable_config/webmods"
test -f "$fake_bundle/portable_config/webmods/Custom/marker.txt"
grep -q '^direct_io=no$' "$fake_bundle/portable_config/script-opts/thumbfast.conf"
grep -q '^mpv_path=mpv$' "$fake_bundle/portable_config/script-opts/thumbfast.conf"
cmp -s "$workspace/workspace/build/stremio" "$fake_bundle/stremio"
cmp -s "$fake_runtime/stremio-runtime" "$fake_bundle/stremio-runtime"
cmp -s "$fake_server_js" "$fake_bundle/server.js"
cmp -s "$custom_kai_assets/webmods/Custom/marker.txt" "$fake_bundle/portable_config/webmods/Custom/marker.txt"
