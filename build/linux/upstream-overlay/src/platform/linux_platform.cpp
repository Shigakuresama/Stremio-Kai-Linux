#include "linux_platform.h"

#include <limits.h>
#include <unistd.h>

#include <filesystem>

namespace stremio::platform {
namespace {

std::string JoinPath(const std::string& lhs, const std::string& rhs) {
  return (std::filesystem::path(lhs) / rhs).string();
}

}  // namespace

std::string ExecutablePath() {
  char buffer[PATH_MAX + 1] = {0};
  const ssize_t length = ::readlink("/proc/self/exe", buffer, PATH_MAX);
  if (length < 0) {
    return {};
  }
  buffer[length] = '\0';
  return buffer;
}

std::string BundleRoot() {
  const std::string executable = ExecutablePath();
  if (executable.empty()) {
    return {};
  }
  return std::filesystem::path(executable).parent_path().string();
}

std::string PortableConfigDir() {
  const std::string root = BundleRoot();
  return root.empty() ? std::string{} : JoinPath(root, "portable_config");
}

std::string SettingsPath() {
  const std::string config_dir = PortableConfigDir();
  return config_dir.empty() ? std::string{} : JoinPath(config_dir, "stremio-settings.ini");
}

std::string BundledRuntimePath() {
  const std::string root = BundleRoot();
  return root.empty() ? std::string{} : JoinPath(root, "stremio-runtime");
}

std::string BundledServerScriptPath() {
  const std::string root = BundleRoot();
  return root.empty() ? std::string{} : JoinPath(root, "server.js");
}

}  // namespace stremio::platform
