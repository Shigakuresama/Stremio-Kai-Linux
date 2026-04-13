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
test -f "$overlay/src/player/player.h"
test -f "$overlay/src/player/player.cpp"
test -f "$overlay/src/webview/webview.cpp"
test -f "$overlay/src/webview/kai_bridge.h"
test -f "$overlay/src/webview/kai_bridge.cpp"
test -f "$overlay/src/platform/linux_platform.cpp"

grep -q '^project(stremio VERSION "5.0.20")$' "$overlay/CMakeLists.txt"
grep -q 'add_executable(${PROJECT_NAME}' "$overlay/CMakeLists.txt"
grep -q 'pkg_check_modules(GTK4 REQUIRED gtk4)' "$overlay/CMakeLists.txt"
grep -q 'pkg_check_modules(WEBKIT REQUIRED webkitgtk-6.0)' "$overlay/CMakeLists.txt"
grep -q 'pkg_check_modules(MPV REQUIRED mpv)' "$overlay/CMakeLists.txt"
grep -q 'src/player/player.cpp' "$overlay/CMakeLists.txt"
grep -q 'src/webview/kai_bridge.cpp' "$overlay/CMakeLists.txt"

if grep -q 'find_package(OpenSSL REQUIRED)' "$overlay/CMakeLists.txt"; then
  echo "unexpected OpenSSL dependency in overlay CMake" >&2
  exit 1
fi
if grep -q 'find_package(nlohmann_json CONFIG REQUIRED)' "$overlay/CMakeLists.txt"; then
  echo "unexpected nlohmann_json dependency in overlay CMake" >&2
  exit 1
fi

grep -q 'GtkApplication' "$overlay/src/main.cpp"
grep -q 'GtkOverlay' "$overlay/src/main.cpp"
grep -q 'CreatePlayerArea' "$overlay/src/main.cpp"
grep -q -- '--webui-url=' "$overlay/src/main.cpp"
grep -q -- '--streaming-server-disabled' "$overlay/src/main.cpp"
grep -q 'GetFirstReachableUrl' "$overlay/src/main.cpp"
grep -q 'StartNodeServer' "$overlay/src/main.cpp"

grep -q 'https://stremio.zarg.me/' "$overlay/src/core/globals.cpp"
grep -q 'https://zaarrg.github.io/stremio-web-shell-fixes/' "$overlay/src/core/globals.cpp"
grep -q 'https://web.stremio.com/' "$overlay/src/core/globals.cpp"

grep -q 'stremio-runtime' "$overlay/src/node/server.cpp"
grep -q 'server.js' "$overlay/src/node/server.cpp"
grep -q 'g_spawn_async' "$overlay/src/node/server.cpp"
grep -q 'G_SPAWN_STDOUT_TO_DEV_NULL' "$overlay/src/node/server.cpp"
grep -q 'G_SPAWN_STDERR_TO_DEV_NULL' "$overlay/src/node/server.cpp"
grep -q 'g_find_program_in_path' "$overlay/src/node/server.cpp"

grep -q 'portable_config/stremio-settings.ini' "$overlay/src/utils/config.cpp"
grep -q 'g_get_user_config_dir' "$overlay/src/utils/config.cpp"

grep -q 'mpv_create' "$overlay/src/player/player.cpp"
grep -q 'mpv_render_context_create' "$overlay/src/player/player.cpp"
grep -q 'mpv_render_context_render' "$overlay/src/player/player.cpp"
grep -q 'mpv_set_wakeup_callback' "$overlay/src/player/player.cpp"
grep -q 'mpv_render_context_set_update_callback' "$overlay/src/player/player.cpp"
grep -q 'gtk_gl_area_new' "$overlay/src/player/player.cpp"
grep -q 'g_object_add_weak_pointer' "$overlay/src/player/player.cpp"
grep -q 'DispatchNativeMessage' "$overlay/src/player/player.cpp"
grep -q 'STREMIO_KAI_DEBUG_MPV' "$overlay/src/player/player.cpp"

handle_mpv_command_block="$(sed -n '/void HandleMpvCommand/,/^}/p' "$overlay/src/player/player.cpp")"
handle_mpv_set_prop_block="$(sed -n '/void HandleMpvSetProp/,/^}/p' "$overlay/src/player/player.cpp")"
handle_mpv_observe_prop_block="$(sed -n '/void HandleMpvObserveProp/,/^}/p' "$overlay/src/player/player.cpp")"

grep -q 'EnsureMpvHandle();' <<<"$handle_mpv_command_block"
grep -q 'EnsureMpvHandle();' <<<"$handle_mpv_set_prop_block"
grep -q 'EnsureMpvHandle();' <<<"$handle_mpv_observe_prop_block"

grep -q 'webkit_web_view_new' "$overlay/src/webview/webview.cpp"
grep -q 'webkit_web_view_load_uri' "$overlay/src/webview/webview.cpp"
grep -q 'webkit_user_content_manager_register_script_message_handler' "$overlay/src/webview/webview.cpp"
grep -q 'webkit_user_content_manager_add_script' "$overlay/src/webview/webview.cpp"
grep -q 'webkit_web_context_register_uri_scheme' "$overlay/src/webview/webview.cpp"
grep -q 'resource-load-started' "$overlay/src/webview/webview.cpp"
grep -q 'webkit_uri_request_set_uri' "$overlay/src/webview/webview.cpp"
grep -q 'STREMIO_KAI_DEBUG_WEBKIT_CONSOLE' "$overlay/src/webview/webview.cpp"
grep -q 'HandleMpvCommand' "$overlay/src/webview/webview.cpp"
grep -q 'HandleMpvSetProp' "$overlay/src/webview/webview.cpp"
grep -q 'HandleMpvObserveProp' "$overlay/src/webview/webview.cpp"
if grep -q 'webkit_web_view_load_html' "$overlay/src/webview/webview.cpp"; then
  echo "linux webview should keep the real remote document origin" >&2
  exit 1
fi
if grep -q 'http://127.0.0.1/' "$overlay/src/webview/webview.cpp"; then
  echo "linux webview should not spoof the top-level document origin" >&2
  exit 1
fi

grep -q 'window.chrome.webview' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'window.initShellComm' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'window.location.pathname === "/"' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'window.location.hash = "#/"' "$overlay/src/webview/kai_bridge.cpp"
grep -Fq 'const sendNativeEvent = (event, args = []) =>' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'stremio-kai://assets/webmods/Theme/Main.css' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'stremio-kai://assets/webmods/Metadata/bootstrapper.js' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'settings-ui.css' "$overlay/src/webview/kai_bridge.cpp"
grep -q '127.0.0.1:11470' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'window.fetch' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'XMLHttpRequest.prototype.open' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'cloneRequestForBridge' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'await input.arrayBuffer()' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'window.Worker' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'URL.createObjectURL' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'responseText' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'new URL(String(scriptURL), document.baseURI).toString()' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'const objectListeners = new Set();' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'const legacyListeners = new Set();' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'listenerSource.includes("JSON.parse")' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'window.open = (url, target, features) =>' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'sendNativeEvent("open-external"' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'document.addEventListener(' "$overlay/src/webview/kai_bridge.cpp"
grep -Fq 'closest?.("a[href]")' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'Object.defineProperty(window, "initShellComm"' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'configurable: false' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'const shellCommTimer = window.setInterval' "$overlay/src/webview/kai_bridge.cpp"
grep -q 'if (window.qt) {' "$overlay/src/webview/kai_bridge.cpp"

grep -q '/proc/self/exe' "$overlay/src/platform/linux_platform.cpp"
grep -q 'BundleRoot' "$overlay/src/platform/linux_platform.cpp"
grep -q 'PortableConfigDir' "$overlay/src/platform/linux_platform.cpp"

if grep -q 'const IMDbColorCalculator' "$repo_root/portable_config/webmods/UI/Hero Banner/modules/ui.js"; then
  echo "hero banner should not redefine shared IMDbColorCalculator" >&2
  exit 1
fi

if grep -q 'CURRENT_VERSION: "4.5.0"' \
  "$repo_root/portable_config/webmods/UI/update-notification.js"; then
  echo "update notification should not hardcode a stale Kai version" >&2
  exit 1
fi
grep -q 'window.__stremioKai' \
  "$repo_root/portable_config/webmods/UI/update-notification.js"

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

cat > "$workspace/kai_bridge_helper.cpp" <<'CPP'
#include "webview/kai_bridge.h"

#include <iostream>
#include <string>

int main() {
  const auto manifest = stremio::KaiWebModsManifest();
  std::cout << manifest.style_urls.size() << '\n';
  std::cout << manifest.script_urls.size() << '\n';
  for (const auto& url : manifest.style_urls) {
    std::cout << "STYLE " << url << '\n';
  }
  for (const auto& url : manifest.script_urls) {
    std::cout << "SCRIPT " << url << '\n';
  }
  std::cout << stremio::KaiBridgeBootstrapScript() << '\n';
  std::cout << stremio::RewriteKaiAssetRequestUri(
                   "https://stremio.zarg.me/webmods/Theme/settings-ui.css")
            << '\n';
  std::cout << stremio::RewriteKaiAssetRequestUri(
                   "http://127.0.0.1:11470/settings")
            << '\n';
  return 0;
}
CPP

bundle_first="$workspace/bundle-first"
bundle_existing="$workspace/bundle-existing"
runtime_dir="$workspace/runtime-bin"
chatty_runtime_dir="$workspace/chatty-runtime-bin"
mkdir -p "$bundle_first/portable_config"
mkdir -p "$bundle_existing/portable_config"
mkdir -p "$runtime_dir"
mkdir -p "$chatty_runtime_dir"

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

g++ -std=c++20 \
  -I"$overlay/src" \
  "$workspace/kai_bridge_helper.cpp" \
  "$overlay/src/webview/kai_bridge.cpp" \
  -o "$workspace/kai_bridge_helper"

kai_bridge_output="$("$workspace/kai_bridge_helper")"
grep -q '^STYLE stremio-kai://assets/webmods/Theme/Main.css$' <<<"$kai_bridge_output"
grep -q '^STYLE stremio-kai://assets/webmods/UI/Hero%20Banner/HeroBanner.css$' <<<"$kai_bridge_output"
grep -q '^SCRIPT stremio-kai://assets/webmods/Settings/mpv-settings.js$' <<<"$kai_bridge_output"
grep -q '^SCRIPT stremio-kai://assets/webmods/Metadata/Services/mpv-bridge.js$' <<<"$kai_bridge_output"
grep -q '^SCRIPT stremio-kai://assets/webmods/Metadata/bootstrapper.js$' <<<"$kai_bridge_output"
grep -q 'window.chrome.webview' <<<"$kai_bridge_output"
grep -q 'window.initShellComm' <<<"$kai_bridge_output"
grep -q 'window.location.pathname === "/"' <<<"$kai_bridge_output"
grep -q 'window.location.hash = "#/"' <<<"$kai_bridge_output"
grep -q 'window.fetch = async (input, init) =>' <<<"$kai_bridge_output"
grep -q 'XMLHttpRequest.prototype.open' <<<"$kai_bridge_output"
grep -q 'cloneRequestForBridge' <<<"$kai_bridge_output"
grep -q 'await input.arrayBuffer()' <<<"$kai_bridge_output"
grep -q 'window.Worker = class extends NativeWorker' <<<"$kai_bridge_output"
grep -q 'URL.createObjectURL' <<<"$kai_bridge_output"
grep -q 'responseText' <<<"$kai_bridge_output"
grep -q 'new URL(String(scriptURL), document.baseURI).toString()' <<<"$kai_bridge_output"
grep -q '^stremio-kai://assets/webmods/Theme/settings-ui.css$' <<<"$kai_bridge_output"
grep -q '^stremio-kai://bridge/settings$' <<<"$kai_bridge_output"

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

cat > "$chatty_runtime_dir/stremio-runtime" <<'EOF_CHATTY_RUNTIME'
#!/usr/bin/env bash
set -euo pipefail
printf 'streaming bridge startup\n' >&2
printf '%s\n%s\n' "$0" "$1" > "${STREMIO_RUNTIME_MARKER:?}"
sleep 5
EOF_CHATTY_RUNTIME
chmod +x "$chatty_runtime_dir/stremio-runtime"
cat > "$chatty_runtime_dir/server.js" <<'EOF_CHATTY_SERVER'
console.log('chatty runtime fallback server');
EOF_CHATTY_SERVER

chatty_runtime_output="$(
  cd "$bundle_first"
  PATH="$chatty_runtime_dir:$PATH" STREMIO_RUNTIME_MARKER="$workspace/chatty-runtime-marker.txt" "$bundle_first/node_helper"
)"
expected_chatty_runtime_path="$chatty_runtime_dir/stremio-runtime"
expected_chatty_script_path="$chatty_runtime_dir/server.js"
test "$(sed -n '1p' <<<"$chatty_runtime_output")" = "$expected_chatty_runtime_path"
test "$(sed -n '2p' <<<"$chatty_runtime_output")" = "$expected_chatty_script_path"
