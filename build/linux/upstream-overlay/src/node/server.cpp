#include "server.h"

#include <glib.h>

#include <signal.h>
#include <unistd.h>

#include <filesystem>
#include <optional>
#include <string>

#include "../platform/linux_platform.h"

namespace stremio {
namespace {

constexpr const char* kServerScriptName = "server.js";
GPid g_nodePid = 0;

struct LaunchPair {
  std::string runtime;
  std::string script;
};

std::optional<LaunchPair> ResolveLaunchPair() {
  const std::string bundle_runtime = platform::BundledRuntimePath();
  const std::string bundle_script =
      (std::filesystem::path(platform::BundleRoot()) / kServerScriptName)
          .string();
  if (!bundle_runtime.empty() &&
      g_file_test(bundle_runtime.c_str(), G_FILE_TEST_IS_EXECUTABLE) &&
      g_file_test(bundle_script.c_str(), G_FILE_TEST_EXISTS)) {
    return LaunchPair{bundle_runtime, bundle_script};
  }

  gchar* runtime_from_path = g_find_program_in_path("stremio-runtime");
  if (runtime_from_path == nullptr || *runtime_from_path == '\0') {
    g_free(runtime_from_path);
    return std::nullopt;
  }

  const std::string runtime = runtime_from_path;
  g_free(runtime_from_path);

  const std::filesystem::path runtime_dir = std::filesystem::path(runtime).parent_path();
  const std::filesystem::path adjacent_script = runtime_dir / kServerScriptName;
  if (!runtime_dir.empty() &&
      g_file_test(adjacent_script.c_str(), G_FILE_TEST_EXISTS)) {
    return LaunchPair{runtime, adjacent_script.string()};
  }

  if (g_file_test(bundle_script.c_str(), G_FILE_TEST_EXISTS)) {
    return LaunchPair{runtime, bundle_script};
  }

  return std::nullopt;
}

}  // namespace

bool StartNodeServer() {
  const std::optional<LaunchPair> launch_pair = ResolveLaunchPair();
  if (!launch_pair.has_value()) {
    return false;
  }

  std::string runtime_arg = launch_pair->runtime;
  std::string script_arg = launch_pair->script;
  char* argv[] = {runtime_arg.data(), script_arg.data(), nullptr};

  GError* error = nullptr;
  int stdout_fd = -1;
  int stderr_fd = -1;
  const gboolean launched = g_spawn_async_with_pipes(
      nullptr, argv, nullptr, G_SPAWN_SEARCH_PATH, nullptr, nullptr, &g_nodePid,
      nullptr, &stdout_fd, &stderr_fd, &error);

  if (stdout_fd >= 0) {
    close(stdout_fd);
  }
  if (stderr_fd >= 0) {
    close(stderr_fd);
  }

  if (!launched) {
    if (error != nullptr) {
      g_warning("%s", error->message);
      g_error_free(error);
    }
    return false;
  }

  if (error != nullptr) {
    g_error_free(error);
  }

  return true;
}

void StopNodeServer() {
  if (g_nodePid == 0) {
    return;
  }

  kill(g_nodePid, SIGTERM);
  g_spawn_close_pid(g_nodePid);
  g_nodePid = 0;
}

}  // namespace stremio
