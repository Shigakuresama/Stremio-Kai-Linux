#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
overlay="$repo_root/build/linux/upstream-overlay"

test -f "$overlay/CMakeLists.txt"
test -f "$overlay/src/main.cpp"
test -f "$overlay/src/core/globals.cpp"
test -f "$overlay/src/node/server.cpp"
test -f "$overlay/src/utils/config.cpp"
test -f "$overlay/src/webview/webview.cpp"
test -f "$overlay/src/platform/linux_platform.cpp"

grep -q '^project(stremio VERSION "5.0.20")$' "$overlay/CMakeLists.txt"
grep -q 'add_executable(stremio_kai' "$overlay/CMakeLists.txt"
grep -q 'pkg_check_modules(GTK4 REQUIRED gtk4)' "$overlay/CMakeLists.txt"
grep -q 'pkg_check_modules(WEBKIT REQUIRED webkitgtk-6.0)' "$overlay/CMakeLists.txt"
grep -q 'pkg_check_modules(MPV REQUIRED mpv)' "$overlay/CMakeLists.txt"
grep -q 'src/main.cpp' "$overlay/CMakeLists.txt"
grep -q 'src/core/globals.cpp' "$overlay/CMakeLists.txt"
grep -q 'src/node/server.cpp' "$overlay/CMakeLists.txt"
grep -q 'src/utils/config.cpp' "$overlay/CMakeLists.txt"
grep -q 'src/webview/webview.cpp' "$overlay/CMakeLists.txt"
grep -q 'src/platform/linux_platform.cpp' "$overlay/CMakeLists.txt"

grep -q 'GtkApplication' "$overlay/src/main.cpp"
grep -q -- '--webui-url=' "$overlay/src/main.cpp"
grep -q -- '--streaming-server-disabled' "$overlay/src/main.cpp"
grep -q 'GetFirstReachableUrl' "$overlay/src/main.cpp"
grep -q 'StartNodeServer' "$overlay/src/main.cpp"

grep -q 'https://stremio.zarg.me/' "$overlay/src/core/globals.cpp"
grep -q 'https://zaarrg.github.io/stremio-web-shell-fixes/' "$overlay/src/core/globals.cpp"
grep -q 'https://web.stremio.com/' "$overlay/src/core/globals.cpp"

grep -q 'stremio-runtime' "$overlay/src/node/server.cpp"
grep -q 'server.js' "$overlay/src/node/server.cpp"
grep -q 'g_spawn_async_with_pipes' "$overlay/src/node/server.cpp"
grep -q 'g_find_program_in_path' "$overlay/src/node/server.cpp"

grep -q 'portable_config/stremio-settings.ini' "$overlay/src/utils/config.cpp"
grep -q 'g_get_user_config_dir' "$overlay/src/utils/config.cpp"

grep -q 'webkit_web_view_new' "$overlay/src/webview/webview.cpp"
grep -q 'webkit_web_view_load_uri' "$overlay/src/webview/webview.cpp"

grep -q '/proc/self/exe' "$overlay/src/platform/linux_platform.cpp"
grep -q 'BundleRoot' "$overlay/src/platform/linux_platform.cpp"
grep -q 'PortableConfigDir' "$overlay/src/platform/linux_platform.cpp"
