#pragma once

#include <string>

namespace stremio::platform {

std::string ExecutablePath();
std::string BundleRoot();
std::string PortableConfigDir();
std::string SettingsPath();
std::string BundledRuntimePath();
std::string BundledServerScriptPath();

}  // namespace stremio::platform
