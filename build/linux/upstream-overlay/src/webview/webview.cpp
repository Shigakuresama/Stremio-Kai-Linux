#include "webview.h"

#include <webkit/webkit.h>

namespace stremio {
namespace {

GtkWidget* g_webView = nullptr;

}  // namespace

GtkWidget* CreateWebView(const std::string& initial_url) {
  g_webView = webkit_web_view_new();
  gtk_widget_set_hexpand(g_webView, TRUE);
  gtk_widget_set_vexpand(g_webView, TRUE);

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
