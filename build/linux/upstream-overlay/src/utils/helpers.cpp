#include "helpers.h"

#include <curl/curl.h>

namespace stremio {

bool IsUrlReachable(const std::string& url) {
  CURL* curl = curl_easy_init();
  if (!curl) {
    return false;
  }

  curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
  curl_easy_setopt(curl, CURLOPT_NOBODY, 1L);
  curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
  curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, 3L);
  curl_easy_setopt(curl, CURLOPT_TIMEOUT, 3L);
  curl_easy_setopt(curl, CURLOPT_NOSIGNAL, 1L);

  long response_code = 0;
  const CURLcode code = curl_easy_perform(curl);
  if (code == CURLE_OK) {
    curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &response_code);
  }

  curl_easy_cleanup(curl);
  return code == CURLE_OK && response_code >= 200 && response_code < 400;
}

std::string GetFirstReachableUrl(const std::vector<std::string>& urls) {
  for (const auto& url : urls) {
    if (IsUrlReachable(url)) {
      return url;
    }
  }
  return urls.empty() ? std::string{} : urls.front();
}

}  // namespace stremio
