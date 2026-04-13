#include "server.h"

#include <glib.h>

#include <signal.h>
#include <unistd.h>

#include <filesystem>
#include <string>
#include <vector>

#include "../platform/linux_platform.h"

namespace stremio {
namespace {

GPid g_nodePid = 0;
constexpr const char* kServerScriptName = "server.js";

std::string ResolveRuntimePath() {
  const std::string bundled_runtime = platform::BundledRuntimePath();
  if (!bundled_runtime.empty() &&
      g_file_test(bundled_runtime.c_str(), G_FILE_TEST_IS_EXECUTABLE)) {
    return bundled_runtime;
  }

  gchar* runtime_from_path = g_find_program_in_path("stremio-runtime");
  if (runtime_from_path == nullptr || *runtime_from_path == '\0') {
    g_free(runtime_from_path);
    return {};
  }

  std::string resolved_runtime = runtime_from_path;
  g_free(runtime_from_path);
  return resolved_runtime;
}

std::string ResolveServerScriptPath(const std::string& runtime) {
  if (runtime.empty()) {
    return {};
  }

  const std::filesystem::path runtime_path(runtime);
  const std::filesystem::path runtime_dir = runtime_path.parent_path();
  const std::filesystem::path runtime_script =
      runtime_dir.empty() ? std::filesystem::path{}
                         : runtime_dir / kServerScriptName;
  if (!runtime_script.empty() &&
      g_file_test(runtime_script.c_str(), G_FILE_TEST_EXISTS)) {
    return runtime_script.string();
  }

  const std::string bundle_root = platform::BundleRoot();
  if (!bundle_root.empty()) {
    const std::filesystem::path bundle_script =
        std::filesystem::path(bundle_root) / kServerScriptName;
    if (g_file_test(bundle_script.c_str(), G_FILE_TEST_EXISTS)) {
      return bundle_script.string();
    }
  }

  return {};
}

}  // namespace

bool StartNodeServer() {
  const std::string runtime = ResolveRuntimePath();
  const std::string script = ResolveServerScriptPath(runtime);
  if (runtime.empty() || script.empty() ||
      !g_file_test(script.c_str(), G_FILE_TEST_EXISTS)) {
    return false;
  }

  std::string runtime_arg = runtime;
  std::string script_arg = script;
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
