#pragma once

#include <string>
#include <vector>

namespace stremio {

inline constexpr char kAppName[] = "Stremio Kai";
inline constexpr char kAppId[] = "com.stremio.kai";
inline constexpr char kAppVersion[] = "5.0.20";
inline constexpr char kKaiVersion[] = "4.6.2";

extern std::vector<std::string> g_webuiUrls;
extern bool g_streamingServerEnabled;
extern std::string g_settingsPath;

}  // namespace stremio
