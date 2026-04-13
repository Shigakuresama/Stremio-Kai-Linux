#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
overlay="$repo_root/build/linux/upstream-overlay"
workspace="$(mktemp -d)"
trap 'rm -rf "$workspace"' EXIT

test -f "$overlay/CMakeLists.txt"
test -f "$overlay/src/main.cpp"
test -f "$overlay/src/core/globals.cpp"
test -f "$overlay/src/node/server.cpp"
test -f "$overlay/src/utils/config.cpp"
test -f "$overlay/src/webview/webview.cpp"
test -f "$overlay/src/platform/linux_platform.cpp"

grep -q '^project(stremio VERSION "5.0.20")$' "$overlay/CMakeLists.txt"
grep -q 'add_executable(${PROJECT_NAME}' "$overlay/CMakeLists.txt"
grep -q 'pkg_check_modules(GTK4 REQUIRED gtk4)' "$overlay/CMakeLists.txt"
grep -q 'pkg_check_modules(WEBKIT REQUIRED webkitgtk-6.0)' "$overlay/CMakeLists.txt"
grep -q 'pkg_check_modules(MPV REQUIRED mpv)' "$overlay/CMakeLists.txt"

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

cat > "$workspace/config_helper.cpp" <<'CPP'
#include "core/globals.h"
#include "platform/linux_platform.h"
#include "utils/config.h"

#include <filesystem>
#include <iostream>
#include <string>

int main(int argc, char** argv) {
  stremio::LoadSettings();
  if (argc > 1 && std::string(argv[1]) == "save") {
    stremio::SaveSettings();
  }
  std::cout << stremio::SettingsPath() << '\n';
  return 0;
}
CPP

cat > "$workspace/node_helper.cpp" <<'CPP'
#include "node/server.h"
#include "platform/linux_platform.h"

#include <glib.h>

#include <fstream>
#include <iostream>
#include <string>

int main(int argc, char** argv) {
  const char* marker = g_getenv("STREMIO_RUNTIME_MARKER");
  if (marker == nullptr || *marker == '\0') {
    std::cerr << "missing marker\n";
    return 2;
  }

  if (!stremio::StartNodeServer()) {
    std::cerr << "StartNodeServer failed\n";
    return 1;
  }

  for (int i = 0; i < 50; ++i) {
    if (g_file_test(marker, G_FILE_TEST_EXISTS)) {
      break;
    }
    g_usleep(100000);
  }

  std::ifstream in(marker);
  std::string runtime_arg;
  std::getline(in, runtime_arg);
  std::cout << runtime_arg << '\n';

  stremio::StopNodeServer();
  return runtime_arg.empty() ? 3 : 0;
}
CPP

bundle_dir="$workspace/bundle"
runtime_dir="$workspace/runtime-bin"
mkdir -p "$bundle_dir/portable_config"
mkdir -p "$runtime_dir"

fixture_ini="$bundle_dir/portable_config/stremio-settings.ini"
cat > "$fixture_ini" <<'EOF_INI'
[General]
KeepMe=1
[User]
Name=Kai
EOF_INI

g++ -std=c++20 \
  -I"$overlay/src" \
  "$workspace/config_helper.cpp" \
  "$overlay/src/core/globals.cpp" \
  "$overlay/src/platform/linux_platform.cpp" \
  "$overlay/src/utils/config.cpp" \
  $(pkg-config --cflags --libs glib-2.0 gio-2.0 gobject-2.0) \
  -o "$bundle_dir/config_helper"

g++ -std=c++20 \
  -I"$overlay/src" \
  "$workspace/node_helper.cpp" \
  "$overlay/src/platform/linux_platform.cpp" \
  "$overlay/src/node/server.cpp" \
  $(pkg-config --cflags --libs glib-2.0 gio-2.0 gobject-2.0) \
  -o "$bundle_dir/node_helper"

config_output="$(
  cd /tmp
  "$bundle_dir/config_helper"
)"
expected_settings_path="$bundle_dir/portable_config/stremio-settings.ini"
test "$config_output" = "$expected_settings_path"

before_save="$(cat "$fixture_ini")"

save_output="$(
  cd /tmp
  "$bundle_dir/config_helper" save
)"
test "$save_output" = "$expected_settings_path"
after_save="$(cat "$fixture_ini")"
test "$after_save" = "$before_save"

runtime_marker="$workspace/runtime-marker.txt"
cat > "$runtime_dir/stremio-runtime" <<'EOF_RUNTIME'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$1" > "${STREMIO_RUNTIME_MARKER:?}"
sleep 5
EOF_RUNTIME
chmod +x "$runtime_dir/stremio-runtime"
cat > "$runtime_dir/server.js" <<'EOF_SERVER'
console.log('runtime fallback server');
EOF_SERVER

node_output="$(
  cd "$bundle_dir"
  PATH="$runtime_dir:$PATH" STREMIO_RUNTIME_MARKER="$runtime_marker" "$bundle_dir/node_helper"
)"
test "$node_output" = "$runtime_dir/server.js"
