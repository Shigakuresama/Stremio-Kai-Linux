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

if grep -q 'find_package(OpenSSL REQUIRED)' "$overlay/CMakeLists.txt"; then
  echo "unexpected OpenSSL dependency in overlay CMake" >&2
  exit 1
fi
if grep -q 'find_package(nlohmann_json CONFIG REQUIRED)' "$overlay/CMakeLists.txt"; then
  echo "unexpected nlohmann_json dependency in overlay CMake" >&2
  exit 1
fi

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

#include <glib.h>

#include <filesystem>
#include <fstream>
#include <iostream>
#include <string>

int main() {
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
    if (std::filesystem::exists(marker)) {
      break;
    }
    g_usleep(100000);
  }

  std::ifstream in(marker);
  std::string runtime_path;
  std::string script_path;
  std::getline(in, runtime_path);
  std::getline(in, script_path);
  std::cout << runtime_path << '\n' << script_path << '\n';

  stremio::StopNodeServer();
  return runtime_path.empty() || script_path.empty() ? 3 : 0;
}
CPP

bundle_first="$workspace/bundle-first"
bundle_existing="$workspace/bundle-existing"
runtime_dir="$workspace/runtime-bin"
mkdir -p "$bundle_first/portable_config"
mkdir -p "$bundle_existing/portable_config"
mkdir -p "$runtime_dir"

g++ -std=c++20 \
  -I"$overlay/src" \
  "$workspace/config_helper.cpp" \
  "$overlay/src/core/globals.cpp" \
  "$overlay/src/platform/linux_platform.cpp" \
  "$overlay/src/utils/config.cpp" \
  $(pkg-config --cflags --libs glib-2.0 gio-2.0 gobject-2.0) \
  -o "$workspace/config_helper"

cp "$workspace/config_helper" "$bundle_first/config_helper"
cp "$workspace/config_helper" "$bundle_existing/config_helper"

g++ -std=c++20 \
  -I"$overlay/src" \
  "$workspace/node_helper.cpp" \
  "$overlay/src/platform/linux_platform.cpp" \
  "$overlay/src/node/server.cpp" \
  $(pkg-config --cflags --libs glib-2.0 gio-2.0 gobject-2.0) \
  -o "$workspace/node_helper"

cp "$workspace/node_helper" "$bundle_first/node_helper"

first_run_output="$(
  cd /tmp
  "$bundle_first/config_helper"
)"
expected_first_run_path="$bundle_first/portable_config/stremio-settings.ini"
test "$first_run_output" = "$expected_first_run_path"

set +e
if [ -e "$expected_first_run_path" ]; then
  first_run_exists=0
else
  first_run_exists=1
fi
set -e
test "$first_run_exists" -eq 1

save_output="$(
  cd /tmp
  "$bundle_first/config_helper" save
)"
test "$save_output" = "$expected_first_run_path"
test -f "$expected_first_run_path"
test ! -s "$expected_first_run_path"
if grep -q 'LaunchSource' "$expected_first_run_path"; then
  echo "unexpected placeholder settings in first-run portable file" >&2
  exit 1
fi

fixture_ini="$bundle_existing/portable_config/stremio-settings.ini"
cat > "$fixture_ini" <<'EOF_INI'
[General]
KeepMe=1
[User]
Name=Kai
EOF_INI
before_save="$(cat "$fixture_ini")"
existing_output="$(
  cd /tmp
  "$bundle_existing/config_helper"
)"
test "$existing_output" = "$bundle_existing/portable_config/stremio-settings.ini"
after_save="$(
  cd /tmp
  "$bundle_existing/config_helper" save
)"
test "$after_save" = "$bundle_existing/portable_config/stremio-settings.ini"
test "$(cat "$fixture_ini")" = "$before_save"

bundle_runtime="$bundle_first/stremio-runtime"
cat > "$bundle_runtime" <<'EOF_BUNDLE_RUNTIME'
#!/usr/bin/env bash
exit 1
EOF_BUNDLE_RUNTIME
chmod +x "$bundle_runtime"

cat > "$runtime_dir/stremio-runtime" <<'EOF_RUNTIME'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n%s\n' "$0" "$1" > "${STREMIO_RUNTIME_MARKER:?}"
sleep 5
EOF_RUNTIME
chmod +x "$runtime_dir/stremio-runtime"
cat > "$runtime_dir/server.js" <<'EOF_SERVER'
console.log('runtime fallback server');
EOF_SERVER

runtime_pair_output="$(
  cd "$bundle_first"
  PATH="$runtime_dir:$PATH" STREMIO_RUNTIME_MARKER="$workspace/runtime-marker.txt" "$bundle_first/node_helper"
)"
expected_runtime_path="$runtime_dir/stremio-runtime"
expected_script_path="$runtime_dir/server.js"
test "$(sed -n '1p' <<<"$runtime_pair_output")" = "$expected_runtime_path"
test "$(sed -n '2p' <<<"$runtime_pair_output")" = "$expected_script_path"
