#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
workspace="$(mktemp -d)"
repo_local_stage="$(mktemp -d "$repo_root/.tmp-linux-stage.XXXXXX")"
trap 'rm -rf "$workspace" "$repo_local_stage"' EXIT

fake_source="$workspace/upstream-source"
fake_build="$workspace/build"
fake_stage="$workspace/stage"
fake_bundle="$workspace/bundle"
fake_runtime="$workspace/runtime"
fake_launcher="$workspace/stremio"
fake_server_js="$workspace/server.js"
custom_kai_assets="$workspace/custom-kai-assets"
runtime_overwrite_stage="$workspace/runtime-overwrite-stage"
runtime_overwrite_runtime="$workspace/runtime-overwrite-runtime"
runtime_overwrite_launcher="$workspace/runtime-overwrite-launcher"
stale_runtime_stage="$workspace/stale-runtime-stage"
stale_runtime_old="$workspace/stale-runtime-old"
stale_runtime_new="$workspace/stale-runtime-new"
url_bundle="$workspace/url-bundle"
no_source_workspace="$workspace/no-source-workspace"
no_source_bundle="$workspace/no-source-bundle"
fake_bin="$workspace/fake-bin"
resolved_server_bundle="$workspace/resolved-server-bundle"

mkdir -p \
  "$fake_source/src" \
  "$fake_build" \
  "$fake_stage" \
  "$fake_bundle" \
  "$fake_runtime" \
  "$custom_kai_assets" \
  "$runtime_overwrite_stage" \
  "$runtime_overwrite_runtime" \
  "$stale_runtime_stage" \
  "$stale_runtime_old" \
  "$stale_runtime_new" \
  "$url_bundle" \
  "$no_source_workspace" \
  "$no_source_bundle" \
  "$fake_bin" \
  "$resolved_server_bundle"

cat > "$fake_source/CMakeLists.txt" <<'EOF_CMAKE'
cmake_minimum_required(VERSION 3.16)
project(stremio VERSION "5.0.20")
EOF_CMAKE

cat > "$fake_source/src/main.cpp" <<'EOF_MAIN'
int main() {
  return 0;
}
EOF_MAIN

mkdir -p "$fake_source/version"
cat > "$fake_source/version/version-details.json" <<'EOF_VERSION_DETAILS'
{
  "files": {
    "server.js": {
      "url": "https://dl.strem.io/server/v4.20.15/desktop/server.js"
    }
  }
}
EOF_VERSION_DETAILS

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

cat > "$runtime_overwrite_launcher" <<'EOF_OVERWRITE_LAUNCHER'
#!/usr/bin/env bash
printf 'launcher\n'
EOF_OVERWRITE_LAUNCHER
chmod +x "$runtime_overwrite_launcher"

cat > "$runtime_overwrite_runtime/stremio" <<'EOF_OVERWRITE_RUNTIME_LAUNCHER'
#!/usr/bin/env bash
printf 'runtime-launcher\n'
EOF_OVERWRITE_RUNTIME_LAUNCHER
chmod +x "$runtime_overwrite_runtime/stremio"

cat > "$runtime_overwrite_runtime/stremio-runtime" <<'EOF_OVERWRITE_RUNTIME'
#!/usr/bin/env bash
printf 'runtime\n'
EOF_OVERWRITE_RUNTIME
chmod +x "$runtime_overwrite_runtime/stremio-runtime"

"$repo_root/build/linux/stage_linux_runtime.sh" \
  --stage "$runtime_overwrite_stage" \
  --launcher-bin "$runtime_overwrite_launcher" \
  --runtime-bin "$runtime_overwrite_runtime" \
  --server-js "$fake_server_js" \
  --kai-assets "$repo_root/portable_config" \
  --dry-run

cmp -s "$runtime_overwrite_launcher" "$runtime_overwrite_stage/stremio"

cat > "$stale_runtime_old/stremio-runtime" <<'EOF_STALE_OLD_RUNTIME'
#!/usr/bin/env bash
printf 'runtime-old\n'
EOF_STALE_OLD_RUNTIME
chmod +x "$stale_runtime_old/stremio-runtime"
cat > "$stale_runtime_old/old-addon.txt" <<'EOF_STALE_OLD_ADDON'
old runtime payload
EOF_STALE_OLD_ADDON

cat > "$stale_runtime_new/stremio-runtime" <<'EOF_STALE_NEW_RUNTIME'
#!/usr/bin/env bash
printf 'runtime-new\n'
EOF_STALE_NEW_RUNTIME
chmod +x "$stale_runtime_new/stremio-runtime"

"$repo_root/build/linux/stage_linux_runtime.sh" \
  --stage "$stale_runtime_stage" \
  --launcher-bin "$fake_launcher" \
  --runtime-bin "$stale_runtime_old" \
  --server-js "$fake_server_js" \
  --kai-assets "$repo_root/portable_config" \
  --dry-run

test -f "$stale_runtime_stage/old-addon.txt"

"$repo_root/build/linux/stage_linux_runtime.sh" \
  --stage "$stale_runtime_stage" \
  --launcher-bin "$fake_launcher" \
  --runtime-bin "$stale_runtime_new" \
  --server-js "$fake_server_js" \
  --kai-assets "$repo_root/portable_config" \
  --dry-run

test ! -e "$stale_runtime_stage/old-addon.txt"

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

url_bundle_output="$(
  "$repo_root/build/linux/build_linux_bundle.sh" \
    --dest "$url_bundle" \
    --workspace "$workspace/url-workspace" \
    --source "$fake_source" \
    --runtime-bin "$fake_runtime" \
    --server-js "https://example.invalid/server.js" \
    --kai-assets "$custom_kai_assets" \
    --dry-run
)"

grep -q 'server.js' <<<"$url_bundle_output"
test -f "$url_bundle/server.js"
grep -q 'dry-run server.js placeholder' "$url_bundle/server.js"

resolved_server_output="$(
  "$repo_root/build/linux/build_linux_bundle.sh" \
    --dest "$resolved_server_bundle" \
    --workspace "$workspace/resolved-server-workspace" \
    --source "$fake_source" \
    --runtime-bin "$fake_runtime" \
    --kai-assets "$custom_kai_assets" \
    --dry-run
)"

grep -q 'https://dl.strem.io/server/v4.20.15/desktop/server.js' <<<"$resolved_server_output"
test -f "$resolved_server_bundle/server.js"
grep -q 'dry-run server.js placeholder' "$resolved_server_bundle/server.js"

cat > "$fake_bin/git" <<'EOF_GIT'
#!/usr/bin/env bash
if [[ "${1:-}" == "clone" ]]; then
  echo "unexpected git clone during dry-run" >&2
  exit 33
fi
exec /usr/bin/git "$@"
EOF_GIT
chmod +x "$fake_bin/git"

no_source_bundle_output="$(
  PATH="$fake_bin:$PATH" \
  "$repo_root/build/linux/build_linux_bundle.sh" \
    --dest "$no_source_bundle" \
    --workspace "$no_source_workspace" \
    --runtime-bin "$fake_runtime" \
    --server-js "$fake_server_js" \
    --dry-run
)"

grep -q 'fetch_upstream.sh' <<<"$no_source_bundle_output"
test ! -d "$no_source_workspace/upstream"

set +e
repo_local_output="$(
  "$repo_root/build/linux/build_linux_bundle.sh" \
    --dest "$repo_local_stage" \
    --workspace "$workspace/repo-local-workspace" \
    --source "$fake_source" \
    --runtime-bin "$fake_runtime" \
    --server-js "$fake_server_js" \
    --dry-run 2>&1
)"
repo_local_rc=$?
set -e

test "$repo_local_rc" -ne 0
grep -q 'Refusing to stage output inside the source tree' <<<"$repo_local_output"
test ! -e "$repo_local_stage/stremio"
test ! -e "$repo_local_stage/server.js"
