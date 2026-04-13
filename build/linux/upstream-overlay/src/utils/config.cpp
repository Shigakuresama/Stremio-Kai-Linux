#include "config.h"

#include <glib.h>

#include <fstream>
#include <filesystem>

#include "../core/globals.h"
#include "../platform/linux_platform.h"

namespace stremio {
namespace {

constexpr const char kPortableConfigSettings[] =
    "portable_config/stremio-settings.ini";

std::string FallbackSettingsPath() {
  const char* user_config_dir = g_get_user_config_dir();
  if (user_config_dir == nullptr || *user_config_dir == '\0') {
    return {};
  }

  return (std::filesystem::path(user_config_dir) / "stremio-kai" /
          "stremio-settings.ini")
      .string();
}

}  // namespace

std::string SettingsPath() {
  const std::string bundled_path =
      platform::BundleRoot().empty()
          ? std::string{}
          : (std::filesystem::path(platform::BundleRoot()) /
             kPortableConfigSettings)
                .string();
  if (!bundled_path.empty() &&
      g_file_test(bundled_path.c_str(), G_FILE_TEST_EXISTS)) {
    return bundled_path;
  }
  return FallbackSettingsPath();
}

void LoadSettings() {
  g_settingsPath = SettingsPath();
}

void SaveSettings() {
  if (g_settingsPath.empty()) {
    g_settingsPath = SettingsPath();
  }

  if (g_settingsPath.empty()) {
    return;
  }

  const std::filesystem::path settings_path(g_settingsPath);
  std::error_code ec;
  if (std::filesystem::exists(settings_path, ec)) {
    return;
  }

  std::filesystem::create_directories(settings_path.parent_path(), ec);
  std::ofstream settings_file(settings_path, std::ios::app);
  if (settings_file.is_open()) {
    settings_file.close();
  }
}

}  // namespace stremio
