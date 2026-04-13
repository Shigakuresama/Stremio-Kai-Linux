#pragma once

#include <gtk/gtk.h>

#include <string>

namespace stremio {

GtkWidget* CreateWebView(const std::string& initial_url);
void DispatchNativeMessage(const std::string& json_payload);
void ReloadWebView();

}  // namespace stremio
