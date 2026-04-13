#include "config.h"

#include <glib.h>

#include <filesystem>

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
  std::filesystem::create_directories(settings_path.parent_path());

  GKeyFile* key_file = g_key_file_new();
  g_key_file_set_string(key_file, "General", "LaunchSource", "linux");
  g_key_file_set_string(key_file, "General", "BundleSettingsPath",
                        g_settingsPath.c_str());

  gsize size = 0;
  GError* error = nullptr;
  gchar* contents = g_key_file_to_data(key_file, &size, &error);
  if (contents != nullptr) {
    g_file_set_contents(g_settingsPath.c_str(), contents, size, &error);
    g_free(contents);
  }

  if (error != nullptr) {
    g_error_free(error);
  }

  g_key_file_unref(key_file);
}

}  // namespace stremio
