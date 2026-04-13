#pragma once

#include <string>
#include <vector>

namespace stremio {

struct KaiWebModsManifestData {
  std::vector<std::string> style_urls;
  std::vector<std::string> script_urls;
};

KaiWebModsManifestData KaiWebModsManifest();
std::string KaiBridgeBootstrapScript();
std::string KaiWebModsLoaderScript();
std::string RewriteKaiAssetRequestUri(const std::string& request_uri);
std::string ResolveKaiAssetRelativePath(const std::string& request_path);
std::string KaiAssetMimeType(const std::string& asset_path);

}  // namespace stremio
