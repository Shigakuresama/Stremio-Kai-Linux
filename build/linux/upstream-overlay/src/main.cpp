#include <gtk/gtk.h>

#include <string>

#include "core/globals.h"
#include "node/server.h"
#include "player/player.h"
#include "platform/linux_platform.h"
#include "utils/config.h"
#include "utils/helpers.h"
#include "webview/webview.h"

namespace {

void OnActivate(GtkApplication* app, gpointer) {
  GtkWidget* window = gtk_application_window_new(app);
  gtk_window_set_default_size(GTK_WINDOW(window), 1200, 900);
  gtk_window_set_title(GTK_WINDOW(window), stremio::kAppName);

  const char* bootstrap_url =
      static_cast<const char*>(g_object_get_data(G_OBJECT(app), "bootstrap-url"));
  GtkOverlay* overlay = GTK_OVERLAY(gtk_overlay_new());
  GtkWidget* player_area = stremio::CreatePlayerArea();
  GtkWidget* web_view = stremio::CreateWebView(bootstrap_url ? bootstrap_url : "");
  gtk_overlay_set_child(overlay, player_area);
  gtk_overlay_add_overlay(overlay, web_view);
  gtk_window_set_child(GTK_WINDOW(window), GTK_WIDGET(overlay));
  gtk_window_present(GTK_WINDOW(window));
}

void OnShutdown(GtkApplication*, gpointer) {
  stremio::StopNodeServer();
  stremio::CleanupPlayer();
  stremio::SaveSettings();
}

}  // namespace

int main(int argc, char* argv[]) {
  for (int i = 1; i < argc; ++i) {
    const std::string arg = argv[i];
    if (arg.rfind("--webui-url=", 0) == 0) {
      const std::string override_url = arg.substr(12);
      if (!override_url.empty()) {
        stremio::g_webuiUrls.insert(stremio::g_webuiUrls.begin(), override_url);
      }
    } else if (arg == "--streaming-server-disabled") {
      stremio::g_streamingServerEnabled = false;
    }
  }

  stremio::LoadSettings();

  if (stremio::g_streamingServerEnabled && !stremio::StartNodeServer()) {
    g_warning("Unable to start the bundled streaming bridge; continuing with the web UI only.");
  }

  GtkApplication* app =
      gtk_application_new(stremio::kAppId, G_APPLICATION_DEFAULT_FLAGS);
  g_object_set_data_full(G_OBJECT(app), "bootstrap-url",
                         g_strdup(stremio::GetFirstReachableUrl(stremio::g_webuiUrls).c_str()),
                         g_free);
  g_signal_connect(app, "activate", G_CALLBACK(OnActivate), nullptr);
  g_signal_connect(app, "shutdown", G_CALLBACK(OnShutdown), nullptr);

  const int status = g_application_run(G_APPLICATION(app), argc, argv);
  g_object_unref(app);
  return status;
}
