#pragma once

#include <string>
#include <vector>

namespace stremio {

bool IsUrlReachable(const std::string& url);
std::string GetFirstReachableUrl(const std::vector<std::string>& urls);

}  // namespace stremio
