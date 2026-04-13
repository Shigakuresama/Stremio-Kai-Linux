#include "webview.h"

#include <curl/curl.h>
#include <gio/gio.h>
#include <jsc/jsc.h>
#include <webkit/webkit.h>

#include <filesystem>
#include <string>
#include <vector>

#include "../core/globals.h"
#include "../player/player.h"
#include "../platform/linux_platform.h"
#include "kai_bridge.h"

namespace stremio {
namespace {

constexpr char kBridgeHandlerName[] = "stremioBridge";
constexpr char kKaiAssetScheme[] = "stremio-kai";
constexpr char kKaiAssetUriPrefix[] = "stremio-kai://assets/";
constexpr char kKaiBridgeUriPrefix[] = "stremio-kai://bridge/";

GtkWidget* g_webView = nullptr;
std::string g_homeUri;
bool g_kaiSchemeRegistered = false;

struct CurlResponse {
  std::string body;
  std::string content_type;
  long status_code = 0;
};

bool StartsWith(const std::string& value, const char* prefix) {
  const std::string_view prefix_view(prefix);
  return value.size() >= prefix_view.size() &&
         value.compare(0, prefix_view.size(), prefix_view) == 0;
}

bool DebugWebkitConsoleLoggingEnabled() {
  const char* raw = g_getenv("STREMIO_KAI_DEBUG_WEBKIT_CONSOLE");
  return raw != nullptr && *raw != '\0' &&
         g_ascii_strcasecmp(raw, "0") != 0 &&
         g_ascii_strcasecmp(raw, "false") != 0 &&
         g_ascii_strcasecmp(raw, "no") != 0;
}

std::string ToUtf8(JSCValue* value) {
  if (value == nullptr) {
    return {};
  }

  if (jsc_value_is_string(value)) {
    char* raw = jsc_value_to_string(value);
    std::string result = raw == nullptr ? std::string{} : std::string(raw);
    g_free(raw);
    return result;
  }

  char* raw = jsc_value_to_json(value, 0);
  std::string result = raw == nullptr ? std::string{} : std::string(raw);
  g_free(raw);
  return result;
}

std::string ReadObjectString(JSCValue* object, const char* property_name) {
  if (object == nullptr || !jsc_value_is_object(object)) {
    return {};
  }

  JSCValue* property = jsc_value_object_get_property(object, property_name);
  if (property == nullptr) {
    return {};
  }

  std::string value = ToUtf8(property);
  g_object_unref(property);
  return value;
}

std::vector<std::string> ReadObjectArgs(JSCValue* object) {
  std::vector<std::string> args;
  if (object == nullptr || !jsc_value_is_object(object)) {
    return args;
  }

  JSCValue* property = jsc_value_object_get_property(object, "args");
  if (property == nullptr) {
    return args;
  }

  if (jsc_value_is_array(property)) {
    JSCValue* length = jsc_value_object_get_property(property, "length");
    const int32_t item_count = length == nullptr ? 0 : jsc_value_to_int32(length);
    if (length != nullptr) {
      g_object_unref(length);
    }
    for (int32_t index = 0; index < item_count; ++index) {
      JSCValue* item = jsc_value_object_get_property_at_index(property, index);
      if (item == nullptr) {
        continue;
      }
      args.push_back(ToUtf8(item));
      g_object_unref(item);
    }
  } else {
    args.push_back(ToUtf8(property));
  }

  g_object_unref(property);
  return args;
}

std::string EscapeForJavaScript(const std::string& value) {
  std::string escaped;
  escaped.reserve(value.size() + 8);
  for (const char ch : value) {
    switch (ch) {
      case '\\':
        escaped += "\\\\";
        break;
      case '"':
        escaped += "\\\"";
        break;
      case '\n':
        escaped += "\\n";
        break;
      case '\r':
        escaped += "\\r";
        break;
      case '\t':
        escaped += "\\t";
        break;
      default:
        escaped.push_back(ch);
        break;
    }
  }
  return escaped;
}

}  // namespace

void DispatchNativeMessage(const std::string& json_payload) {
  if (g_webView == nullptr) {
    return;
  }

  const std::string script =
      "window.__stremioKaiNativeDispatch && window.__stremioKaiNativeDispatch("
      "JSON.parse(\"" +
      EscapeForJavaScript(json_payload) + "\"));";
  webkit_web_view_evaluate_javascript(WEBKIT_WEB_VIEW(g_webView), script.c_str(), -1,
                                      nullptr, nullptr, nullptr, nullptr, nullptr);
}

namespace {

void SendShellVersion() {
  DispatchNativeMessage(std::string("{\"type\":\"shellVersion\",\"value\":\"") +
                        kAppVersion + "\"}");
}

void SendServerStarted() {
  DispatchNativeMessage("{\"type\":\"ServerStarted\"}");
}

void HandleKaiEvent(const std::string& event_name, const std::vector<std::string>& args) {
  if (event_name == "app-ready" || event_name == "__transport_init__") {
    SendShellVersion();
    if (g_streamingServerEnabled) {
      SendServerStarted();
    }
    return;
  }

  if (event_name == "refresh") {
    ReloadWebView();
    return;
  }

  if (event_name == "navigate") {
    if (g_webView == nullptr) {
      return;
    }
    const std::string target = args.empty() || args.front() == "home" ? g_homeUri : args.front();
    if (!target.empty()) {
      webkit_web_view_load_uri(WEBKIT_WEB_VIEW(g_webView), target.c_str());
    }
    return;
  }

  if (event_name == "open-external") {
    if (args.empty() || args.front().empty()) {
      return;
    }

    GError* error = nullptr;
    if (!g_app_info_launch_default_for_uri(args.front().c_str(), nullptr, &error) &&
        error != nullptr) {
      g_warning("Failed to open external URI %s: %s", args.front().c_str(), error->message);
      g_error_free(error);
    }
    return;
  }

  if (event_name == "activity" || event_name == "start-drag" ||
      event_name == "__raw_message__" ||
      event_name == "__unsupported_message__") {
    return;
  }

  if (event_name == "seek-hover") {
    HandleSeekHover(args);
    return;
  }

  if (event_name == "seek-leave") {
    HandleSeekLeave();
    return;
  }

  if (event_name == "mpv-command") {
    HandleMpvCommand(args);
    return;
  }

  if (event_name == "mpv-set-prop") {
    HandleMpvSetProp(args);
    return;
  }

  if (event_name == "mpv-observe-prop") {
    HandleMpvObserveProp(args);
    return;
  }
}

void OnBridgeMessage(WebKitUserContentManager*, JSCValue* value, gpointer) {
  if (value == nullptr || !jsc_value_is_object(value)) {
    return;
  }

  const std::string event_name = ReadObjectString(value, "event");
  if (event_name.empty()) {
    return;
  }

  HandleKaiEvent(event_name, ReadObjectArgs(value));
}

size_t OnCurlWrite(char* data, size_t size, size_t count, void* user_data) {
  auto* response = static_cast<CurlResponse*>(user_data);
  response->body.append(data, size * count);
  return size * count;
}

std::string ReadRequestBody(WebKitURISchemeRequest* request) {
  std::string body;
  GInputStream* stream = webkit_uri_scheme_request_get_http_body(request);
  if (stream == nullptr) {
    return body;
  }

  char buffer[4096];
  GError* error = nullptr;
  while (true) {
    const gssize read_size =
        g_input_stream_read(stream, buffer, sizeof(buffer), nullptr, &error);
    if (read_size <= 0) {
      break;
    }
    body.append(buffer, static_cast<size_t>(read_size));
  }

  if (error != nullptr) {
    g_warning("Failed to read proxied request body: %s", error->message);
    g_error_free(error);
  }
  return body;
}

void FinishProxyResponse(WebKitURISchemeRequest* request, const CurlResponse& proxy_response) {
  GInputStream* stream = g_memory_input_stream_new_from_data(
      g_memdup2(proxy_response.body.data(), proxy_response.body.size()),
      proxy_response.body.size(), g_free);
  WebKitURISchemeResponse* response =
      webkit_uri_scheme_response_new(stream, proxy_response.body.size());
  webkit_uri_scheme_response_set_status(
      response, proxy_response.status_code == 0 ? 502 : proxy_response.status_code,
      proxy_response.status_code >= 200 && proxy_response.status_code < 400 ? "OK"
                                                                            : "Proxy Response");
  if (!proxy_response.content_type.empty()) {
    webkit_uri_scheme_response_set_content_type(response,
                                                proxy_response.content_type.c_str());
  }

  SoupMessageHeaders* headers = soup_message_headers_new(SOUP_MESSAGE_HEADERS_RESPONSE);
  if (!proxy_response.content_type.empty()) {
    soup_message_headers_replace(headers, "Content-Type",
                                 proxy_response.content_type.c_str());
  }
  soup_message_headers_replace(headers, "Access-Control-Allow-Origin", "*");
  webkit_uri_scheme_response_set_http_headers(response, headers);
  webkit_uri_scheme_request_finish_with_response(request, response);

  g_object_unref(response);
  g_object_unref(stream);
}

void ProxyLocalBridgeRequest(WebKitURISchemeRequest* request, const std::string& request_uri) {
  const std::string upstream_url =
      std::string("http://127.0.0.1:11470/") +
      request_uri.substr(std::char_traits<char>::length(kKaiBridgeUriPrefix));

  CURL* curl = curl_easy_init();
  if (curl == nullptr) {
    GError* error = g_error_new_literal(G_IO_ERROR, G_IO_ERROR_FAILED,
                                        "unable to initialize curl");
    webkit_uri_scheme_request_finish_error(request, error);
    g_error_free(error);
    return;
  }

  CurlResponse proxy_response;
  curl_easy_setopt(curl, CURLOPT_URL, upstream_url.c_str());
  curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
  curl_easy_setopt(curl, CURLOPT_NOSIGNAL, 1L);
  curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, 5L);
  curl_easy_setopt(curl, CURLOPT_TIMEOUT, 30L);
  curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, OnCurlWrite);
  curl_easy_setopt(curl, CURLOPT_WRITEDATA, &proxy_response);

  const char* method = webkit_uri_scheme_request_get_http_method(request);
  if (method != nullptr && *method != '\0' && std::string(method) != "GET") {
    curl_easy_setopt(curl, CURLOPT_CUSTOMREQUEST, method);
  }

  const std::string request_body = ReadRequestBody(request);
  if (!request_body.empty()) {
    curl_easy_setopt(curl, CURLOPT_POSTFIELDS, request_body.data());
    curl_easy_setopt(curl, CURLOPT_POSTFIELDSIZE, request_body.size());
  }

  struct curl_slist* headers = nullptr;
  SoupMessageHeaders* request_headers = webkit_uri_scheme_request_get_http_headers(request);
  if (request_headers != nullptr) {
    GHashTable* params = nullptr;
    const char* content_type = soup_message_headers_get_content_type(request_headers, &params);
    if (content_type != nullptr && *content_type != '\0') {
      const std::string header = std::string("Content-Type: ") + content_type;
      headers = curl_slist_append(headers, header.c_str());
    }
    if (params != nullptr) {
      g_hash_table_unref(params);
    }
  }
  if (headers != nullptr) {
    curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
  }

  const CURLcode code = curl_easy_perform(curl);
  curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &proxy_response.status_code);
  char* content_type = nullptr;
  curl_easy_getinfo(curl, CURLINFO_CONTENT_TYPE, &content_type);
  if (content_type != nullptr) {
    proxy_response.content_type = content_type;
  }

  if (headers != nullptr) {
    curl_slist_free_all(headers);
  }
  curl_easy_cleanup(curl);

  if (code != CURLE_OK) {
    GError* error = g_error_new_literal(G_IO_ERROR, G_IO_ERROR_FAILED,
                                        curl_easy_strerror(code));
    webkit_uri_scheme_request_finish_error(request, error);
    g_error_free(error);
    return;
  }

  FinishProxyResponse(request, proxy_response);
}

void ServeKaiAssetRequest(WebKitURISchemeRequest* request, const std::string& request_uri) {
  const std::string relative_path = ResolveKaiAssetRelativePath(request_uri);
  if (relative_path.empty()) {
    GError* error = g_error_new_literal(G_IO_ERROR, G_IO_ERROR_NOT_FOUND,
                                        "invalid Kai asset path");
    webkit_uri_scheme_request_finish_error(request, error);
    g_error_free(error);
    return;
  }

  const std::filesystem::path asset_path =
      std::filesystem::path(platform::PortableConfigDir()) / relative_path;
  if (!std::filesystem::exists(asset_path) || !std::filesystem::is_regular_file(asset_path)) {
    GError* error = g_error_new_literal(G_IO_ERROR, G_IO_ERROR_NOT_FOUND,
                                        "Kai asset not found");
    webkit_uri_scheme_request_finish_error(request, error);
    g_error_free(error);
    return;
  }

  char* bytes = nullptr;
  gsize length = 0;
  GError* error = nullptr;
  if (!g_file_get_contents(asset_path.string().c_str(), &bytes, &length, &error)) {
    webkit_uri_scheme_request_finish_error(request, error);
    g_error_free(error);
    return;
  }

  GInputStream* stream = g_memory_input_stream_new_from_data(bytes, length, g_free);
  const std::string mime_type = KaiAssetMimeType(asset_path.string());
  webkit_uri_scheme_request_finish(request, stream, length, mime_type.c_str());
  g_object_unref(stream);
}

void OnKaiAssetRequest(WebKitURISchemeRequest* request, gpointer) {
  const std::string request_uri = webkit_uri_scheme_request_get_uri(request);
  if (StartsWith(request_uri, kKaiBridgeUriPrefix)) {
    ProxyLocalBridgeRequest(request, request_uri);
    return;
  }

  if (StartsWith(request_uri, kKaiAssetUriPrefix)) {
    ServeKaiAssetRequest(request, request_uri);
    return;
  }

  GError* error =
      g_error_new_literal(G_IO_ERROR, G_IO_ERROR_NOT_FOUND, "unsupported Kai request");
  webkit_uri_scheme_request_finish_error(request, error);
  g_error_free(error);
}

void OnResourceLoadStarted(WebKitWebView*, WebKitWebResource*, WebKitURIRequest* request,
                           gpointer) {
  const char* uri = webkit_uri_request_get_uri(request);
  if (uri == nullptr || *uri == '\0') {
    return;
  }

  const std::string rewritten = RewriteKaiAssetRequestUri(uri);
  if (!rewritten.empty()) {
    webkit_uri_request_set_uri(request, rewritten.c_str());
  }
}

gboolean OnLoadFailed(WebKitWebView*, WebKitLoadEvent, const char* failing_uri, GError* error,
                      gpointer) {
  g_warning("Web view load failed for %s: %s", failing_uri == nullptr ? "(unknown)" : failing_uri,
            error == nullptr ? "(no error)" : error->message);
  return FALSE;
}

void OnWebProcessTerminated(WebKitWebView*, WebKitWebProcessTerminationReason reason, gpointer) {
  g_warning("Web process terminated: %d", static_cast<int>(reason));
}

}  // namespace

GtkWidget* CreateWebView(const std::string& initial_url) {
  g_webView = webkit_web_view_new();
  WebKitUserContentManager* manager =
      webkit_web_view_get_user_content_manager(WEBKIT_WEB_VIEW(g_webView));
  webkit_user_content_manager_register_script_message_handler(manager, kBridgeHandlerName,
                                                              nullptr);
  g_signal_connect(manager, "script-message-received::stremioBridge",
                   G_CALLBACK(OnBridgeMessage), nullptr);

  WebKitUserScript* bridge_script =
      webkit_user_script_new(KaiBridgeBootstrapScript().c_str(),
                             WEBKIT_USER_CONTENT_INJECT_TOP_FRAME,
                             WEBKIT_USER_SCRIPT_INJECT_AT_DOCUMENT_START, nullptr, nullptr);
  webkit_user_content_manager_add_script(manager, bridge_script);
  webkit_user_script_unref(bridge_script);

  WebKitUserScript* loader_script =
      webkit_user_script_new(KaiWebModsLoaderScript().c_str(),
                             WEBKIT_USER_CONTENT_INJECT_TOP_FRAME,
                             WEBKIT_USER_SCRIPT_INJECT_AT_DOCUMENT_END, nullptr, nullptr);
  webkit_user_content_manager_add_script(manager, loader_script);
  webkit_user_script_unref(loader_script);

  gtk_widget_set_hexpand(g_webView, TRUE);
  gtk_widget_set_vexpand(g_webView, TRUE);
  g_homeUri = initial_url;

  WebKitSettings* settings = webkit_web_view_get_settings(WEBKIT_WEB_VIEW(g_webView));
  webkit_settings_set_enable_write_console_messages_to_stdout(
      settings, DebugWebkitConsoleLoggingEnabled());
  webkit_settings_set_disable_web_security(settings, TRUE);
  webkit_settings_set_enable_media(settings, TRUE);
  webkit_settings_set_enable_mediasource(settings, TRUE);
  webkit_settings_set_media_playback_allows_inline(settings, TRUE);
  GdkRGBA transparent = {0.0, 0.0, 0.0, 0.0};
  webkit_web_view_set_background_color(WEBKIT_WEB_VIEW(g_webView), &transparent);

  WebKitWebContext* context = webkit_web_view_get_context(WEBKIT_WEB_VIEW(g_webView));
  if (!g_kaiSchemeRegistered) {
    WebKitSecurityManager* security_manager =
        webkit_web_context_get_security_manager(context);
    webkit_security_manager_register_uri_scheme_as_secure(security_manager,
                                                          kKaiAssetScheme);
    webkit_security_manager_register_uri_scheme_as_cors_enabled(security_manager,
                                                                kKaiAssetScheme);
    webkit_web_context_register_uri_scheme(context, kKaiAssetScheme, OnKaiAssetRequest,
                                           nullptr, nullptr);
    g_kaiSchemeRegistered = true;
  }

  g_signal_connect(g_webView, "resource-load-started",
                   G_CALLBACK(OnResourceLoadStarted), nullptr);
  g_signal_connect(g_webView, "load-failed", G_CALLBACK(OnLoadFailed), nullptr);
  g_signal_connect(g_webView, "web-process-terminated",
                   G_CALLBACK(OnWebProcessTerminated), nullptr);

  if (!initial_url.empty()) {
    webkit_web_view_load_uri(WEBKIT_WEB_VIEW(g_webView), initial_url.c_str());
  }
  return g_webView;
}

void ReloadWebView() {
  if (g_webView != nullptr) {
    webkit_web_view_reload(WEBKIT_WEB_VIEW(g_webView));
  }
}

}  // namespace stremio
