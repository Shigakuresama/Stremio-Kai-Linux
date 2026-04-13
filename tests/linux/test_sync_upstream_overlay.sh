#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
sync_script="$repo_root/build/linux/sync_upstream_overlay.sh"
workspace="$(mktemp -d)"
trap 'rm -rf "$workspace"' EXIT

fetch_output="$(
  "$repo_root/build/linux/fetch_upstream.sh" --dest "$workspace/upstream"
)"

test -d "$workspace/upstream/.git"
test -n "$fetch_output"

sync_output="$(
  cd /tmp
  "$sync_script" --upstream "$workspace/upstream"
)"

for rel in \
  CMakeLists.txt \
  src/main.cpp \
  src/core/globals.h \
  src/core/globals.cpp \
  src/node/server.h \
  src/node/server.cpp \
  src/utils/helpers.h \
  src/utils/helpers.cpp \
  src/utils/config.h \
  src/utils/config.cpp \
  src/player/player.h \
  src/player/player.cpp \
  src/webview/webview.h \
  src/webview/webview.cpp \
  src/webview/kai_bridge.h \
  src/webview/kai_bridge.cpp \
  src/platform/linux_platform.h \
  src/platform/linux_platform.cpp
do
  cmp -s "$repo_root/build/linux/upstream-overlay/$rel" "$workspace/upstream/$rel"
done

grep -q '^project(stremio VERSION "5.0.20")$' "$workspace/upstream/CMakeLists.txt"
grep -q 'add_executable(${PROJECT_NAME}' "$workspace/upstream/CMakeLists.txt"
grep -q 'pkg_check_modules(GTK4 REQUIRED gtk4)' "$workspace/upstream/CMakeLists.txt"
grep -q 'pkg_check_modules(WEBKIT REQUIRED webkitgtk-6.0)' "$workspace/upstream/CMakeLists.txt"
grep -q 'pkg_check_modules(MPV REQUIRED mpv)' "$workspace/upstream/CMakeLists.txt"
grep -q 'src/player/player.cpp' "$workspace/upstream/CMakeLists.txt"
grep -q 'src/webview/kai_bridge.cpp' "$workspace/upstream/CMakeLists.txt"

grep -q -- '--webui-url=' "$workspace/upstream/src/main.cpp"
grep -q -- '--streaming-server-disabled' "$workspace/upstream/src/main.cpp"
grep -q 'CreatePlayerArea' "$workspace/upstream/src/main.cpp"
grep -q 'stremio-runtime' "$workspace/upstream/src/node/server.cpp"
grep -q 'server.js' "$workspace/upstream/src/node/server.cpp"
grep -q 'portable_config/stremio-settings.ini' "$workspace/upstream/src/utils/config.cpp"
grep -q 'mpv_render_context_create' "$workspace/upstream/src/player/player.cpp"
grep -q 'mpv_render_context_render' "$workspace/upstream/src/player/player.cpp"
grep -q 'window.chrome.webview' "$workspace/upstream/src/webview/kai_bridge.cpp"
grep -q 'webkit_user_content_manager_register_script_message_handler' "$workspace/upstream/src/webview/webview.cpp"
grep -q '/proc/self/exe' "$workspace/upstream/src/platform/linux_platform.cpp"
grep -q 'BundleRoot' "$workspace/upstream/src/platform/linux_platform.cpp"
grep -q 'PortableConfigDir' "$workspace/upstream/src/platform/linux_platform.cpp"
grep -q 'Overlaid Linux files:' <<<"$sync_output"
grep -q 'src/node/server.cpp' <<<"$sync_output"
grep -q 'src/utils/config.cpp' <<<"$sync_output"
grep -q 'src/player/player.cpp' <<<"$sync_output"
grep -q 'src/webview/kai_bridge.cpp' <<<"$sync_output"
grep -q 'src/platform/linux_platform.cpp' <<<"$sync_output"

if pkg-config --exists gtk4 webkitgtk-6.0 mpv; then
  cmake -S "$workspace/upstream" -B "$workspace/cmake-smoke" >/dev/null
  cmake --build "$workspace/cmake-smoke" --parallel >/dev/null
fi

empty_upstream="$workspace/empty-upstream"
mkdir -p "$empty_upstream"

set +e
failure_output="$(
  cd /tmp
  "$sync_script" --upstream "$empty_upstream" 2>&1
)"
failure_rc=$?
set -e

test "$failure_rc" -ne 0
grep -q 'upstream checkout missing required structure' <<<"$failure_output"
