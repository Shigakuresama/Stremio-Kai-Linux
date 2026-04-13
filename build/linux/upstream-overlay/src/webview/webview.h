#pragma once

#include <gtk/gtk.h>

#include <string>

namespace stremio {

GtkWidget* CreateWebView(const std::string& initial_url);
void ReloadWebView();

}  // namespace stremio
