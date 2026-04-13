#pragma once

#include <gtk/gtk.h>

#include <string>
#include <vector>

namespace stremio {

GtkWidget* CreatePlayerArea();
void CleanupPlayer();

void HandleMpvCommand(const std::vector<std::string>& args);
void HandleMpvSetProp(const std::vector<std::string>& args);
void HandleMpvObserveProp(const std::vector<std::string>& args);
void HandleSeekHover(const std::vector<std::string>& args);
void HandleSeekLeave();

}  // namespace stremio
