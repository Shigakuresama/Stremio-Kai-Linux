#include "player.h"

#include <epoxy/egl.h>
#include <epoxy/gl.h>
#include <epoxy/glx.h>
#include <gdk/wayland/gdkwayland.h>
#include <gdk/x11/gdkx.h>
#include <glib.h>
#include <gtk/gtk.h>
#include <mpv/client.h>
#include <mpv/render.h>
#include <mpv/render_gl.h>
#include <wayland-client-core.h>
#include <X11/Xlib.h>

#include <atomic>
#include <cctype>
#include <cmath>
#include <cstdint>
#include <sstream>
#include <string>
#include <string_view>
#include <vector>

#include "../core/globals.h"
#include "../platform/linux_platform.h"
#include "../webview/webview.h"

namespace stremio {
namespace {

GtkGLArea* g_playerArea = nullptr;
mpv_handle* g_mpv = nullptr;
mpv_render_context* g_renderContext = nullptr;
std::atomic_bool g_renderQueued = false;
std::atomic_bool g_eventsQueued = false;

bool DebugMpvLoggingEnabled() {
  const char* raw = g_getenv("STREMIO_KAI_DEBUG_MPV");
  return raw != nullptr && *raw != '\0' && g_ascii_strcasecmp(raw, "0") != 0 &&
         g_ascii_strcasecmp(raw, "false") != 0 &&
         g_ascii_strcasecmp(raw, "no") != 0;
}

std::string EscapeJson(std::string_view value) {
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
      case '\b':
        escaped += "\\b";
        break;
      case '\f':
        escaped += "\\f";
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
        if (static_cast<unsigned char>(ch) < 0x20) {
          std::ostringstream hex;
          hex << "\\u" << std::hex << std::uppercase << static_cast<int>(ch);
          escaped += hex.str();
        } else {
          escaped.push_back(ch);
        }
        break;
    }
  }
  return escaped;
}

std::string JsonString(std::string_view value) {
  return "\"" + EscapeJson(value) + "\"";
}

std::string JsonBool(bool value) { return value ? "true" : "false"; }

std::string JsonNumber(double value) {
  std::ostringstream out;
  out << value;
  return out.str();
}

std::string JsonInteger(int64_t value) {
  std::ostringstream out;
  out << value;
  return out.str();
}

std::string CapitalizeFirst(std::string value) {
  if (!value.empty()) {
    value[0] = static_cast<char>(
        std::toupper(static_cast<unsigned char>(value[0])));
  }
  return value;
}

std::string MpvNodeToJson(const mpv_node* node);

std::string MpvNodeArrayToJson(const mpv_node_list* list) {
  std::ostringstream out;
  out << '[';
  if (list != nullptr) {
    for (int i = 0; i < list->num; ++i) {
      if (i > 0) {
        out << ',';
      }
      out << MpvNodeToJson(&list->values[i]);
    }
  }
  out << ']';
  return out.str();
}

std::string MpvNodeMapToJson(const mpv_node_list* list) {
  std::ostringstream out;
  out << '{';
  if (list != nullptr) {
    for (int i = 0; i < list->num; ++i) {
      if (i > 0) {
        out << ',';
      }
      const char* key = list->keys != nullptr ? list->keys[i] : nullptr;
      out << JsonString(key == nullptr ? "" : key) << ':'
          << MpvNodeToJson(&list->values[i]);
    }
  }
  out << '}';
  return out.str();
}

std::string MpvNodeToJson(const mpv_node* node) {
  if (node == nullptr) {
    return "null";
  }

  switch (node->format) {
    case MPV_FORMAT_STRING:
      return JsonString(node->u.string == nullptr ? "" : node->u.string);
    case MPV_FORMAT_INT64:
      return JsonInteger(node->u.int64);
    case MPV_FORMAT_DOUBLE:
      return JsonNumber(node->u.double_);
    case MPV_FORMAT_FLAG:
      return JsonBool(node->u.flag != 0);
    case MPV_FORMAT_NODE_ARRAY:
      return MpvNodeArrayToJson(node->u.list);
    case MPV_FORMAT_NODE_MAP:
      return MpvNodeMapToJson(node->u.list);
    default:
      return JsonString("<unhandled mpv_node format>");
  }
}

std::string PropertyDataToJson(const mpv_event_property* property, int error) {
  if (property == nullptr) {
    return "null";
  }
  if (error < 0) {
    return "null";
  }

  switch (property->format) {
    case MPV_FORMAT_INT64:
      return property->data == nullptr
                 ? "null"
                 : JsonInteger(*static_cast<int64_t*>(property->data));
    case MPV_FORMAT_DOUBLE:
      return property->data == nullptr
                 ? "null"
                 : JsonNumber(*static_cast<double*>(property->data));
    case MPV_FORMAT_FLAG:
      return property->data == nullptr
                 ? "false"
                 : JsonBool(*static_cast<int*>(property->data) != 0);
    case MPV_FORMAT_STRING:
      if (property->data == nullptr) {
        return JsonString("");
      }
      return JsonString(*static_cast<char**>(property->data) == nullptr
                            ? ""
                            : *static_cast<char**>(property->data));
    case MPV_FORMAT_NODE:
      return MpvNodeToJson(static_cast<mpv_node*>(property->data));
    default:
      return "null";
  }
}

void SetPlayerVisible(bool visible) {
  if (g_playerArea == nullptr) {
    return;
  }
  gtk_widget_set_visible(GTK_WIDGET(g_playerArea), visible);
  if (visible) {
    gtk_gl_area_queue_render(g_playerArea);
  }
}

void DispatchShellEvent(std::string_view type, std::string_view fields_json) {
  std::ostringstream payload;
  payload << "{\"type\":" << JsonString(type);
  if (!fields_json.empty()) {
    payload << ',' << fields_json;
  }
  payload << '}';
  DispatchNativeMessage(payload.str());
}

void ProcessMpvEvents() {
  if (g_mpv == nullptr) {
    return;
  }

  while (true) {
    mpv_event* event = mpv_wait_event(g_mpv, 0);
    if (event == nullptr || event->event_id == MPV_EVENT_NONE) {
      break;
    }

    switch (event->event_id) {
      case MPV_EVENT_PROPERTY_CHANGE: {
        auto* property = static_cast<mpv_event_property*>(event->data);
        if (property == nullptr || property->name == nullptr) {
          break;
        }

        std::ostringstream fields;
        fields << "\"id\":" << JsonInteger(static_cast<int64_t>(event->reply_userdata))
               << ",\"name\":" << JsonString(property->name);
        if (event->error < 0) {
          fields << ",\"error\":"
                 << JsonString(mpv_error_string(event->error));
        }
        fields << ",\"data\":" << PropertyDataToJson(property, event->error);
        DispatchShellEvent("mpv-prop-change", fields.str());

        if (std::string_view(property->name) == "path") {
          const bool has_path =
              property->data != nullptr &&
              property->format == MPV_FORMAT_STRING &&
              *static_cast<char**>(property->data) != nullptr &&
              **static_cast<char**>(property->data) != '\0';
          SetPlayerVisible(has_path);
        }
        break;
      }
      case MPV_EVENT_END_FILE: {
        auto* end_file = static_cast<mpv_event_end_file*>(event->data);
        if (end_file == nullptr) {
          break;
        }

        SetPlayerVisible(false);
        if (end_file->reason == MPV_END_FILE_REASON_EOF) {
          DispatchShellEvent("mpv-event-ended", "\"reason\":\"quit\"");
          break;
        }

        if (end_file->reason == MPV_END_FILE_REASON_ERROR) {
          const char* raw_error = mpv_error_string(end_file->error);
          DispatchShellEvent(
              "mpv-event-ended",
              "\"reason\":\"error\",\"error\":" +
                  JsonString(CapitalizeFirst(raw_error == nullptr ? "Error"
                                                                  : raw_error)));
          break;
        }

        DispatchShellEvent("mpv-event-ended", "\"reason\":\"other\"");
        break;
      }
      case MPV_EVENT_SHUTDOWN:
        SetPlayerVisible(false);
        break;
      default:
        break;
    }
  }
}

gboolean FlushQueuedMpvEvents(gpointer) {
  g_eventsQueued = false;
  ProcessMpvEvents();
  return G_SOURCE_REMOVE;
}

void OnMpvWakeup(void*) {
  if (g_eventsQueued.exchange(true)) {
    return;
  }
  g_idle_add(FlushQueuedMpvEvents, nullptr);
}

gboolean QueueMpvRender(gpointer) {
  g_renderQueued = false;
  if (g_playerArea != nullptr) {
    gtk_gl_area_queue_render(g_playerArea);
  }
  return G_SOURCE_REMOVE;
}

void OnMpvRenderUpdate(void*) {
  if (g_renderQueued.exchange(true)) {
    return;
  }
  g_idle_add(QueueMpvRender, nullptr);
}

void* GetMpvProcAddress(void* ctx, const char* name) {
  auto* display = static_cast<GdkDisplay*>(ctx);
  if (display == nullptr || name == nullptr) {
    return nullptr;
  }

  if (GDK_IS_WAYLAND_DISPLAY(display)) {
    return reinterpret_cast<void*>(epoxy_eglGetProcAddress(name));
  }

  if (GDK_IS_X11_DISPLAY(display)) {
    return reinterpret_cast<void*>(
        epoxy_glXGetProcAddressARB(
            reinterpret_cast<const GLubyte*>(name)));
  }

  return nullptr;
}

void EnsureMpvHandle() {
  if (g_mpv != nullptr) {
    return;
  }

  g_mpv = mpv_create();
  if (g_mpv == nullptr) {
    g_warning("mpv_create failed");
    return;
  }

  const std::string config_dir = platform::PortableConfigDir();
  if (!config_dir.empty()) {
    mpv_set_option_string(g_mpv, "config-dir", config_dir.c_str());
  }
  mpv_set_option_string(g_mpv, "config", "yes");
  mpv_set_option_string(g_mpv, "load-scripts", "yes");
  mpv_set_option_string(g_mpv, "terminal",
                        DebugMpvLoggingEnabled() ? "yes" : "no");
  if (DebugMpvLoggingEnabled()) {
    mpv_set_option_string(g_mpv, "msg-level", "all=v");
  }
  mpv_set_option_string(g_mpv, "vo", "libmpv");

  if (mpv_initialize(g_mpv) < 0) {
    g_warning("mpv_initialize failed");
    mpv_terminate_destroy(g_mpv);
    g_mpv = nullptr;
    return;
  }

  mpv_set_wakeup_callback(g_mpv, OnMpvWakeup, nullptr);
  mpv_set_property_string(g_mpv, "demuxer-lavf-probesize", "524288");
  mpv_set_property_string(g_mpv, "demuxer-lavf-analyzeduration", "0.5");
  mpv_set_property_string(g_mpv, "demuxer-max-bytes", "300000000");
  mpv_set_property_string(g_mpv, "demuxer-max-packets", "150000000");
  mpv_set_property_string(g_mpv, "cache", "yes");
  mpv_set_property_string(g_mpv, "cache-pause", "no");
  mpv_set_property_string(g_mpv, "cache-secs", "60");
  mpv_set_property_string(g_mpv, "vd-lavc-threads", "0");
  mpv_set_property_string(g_mpv, "ad-lavc-threads", "0");
  mpv_set_property_string(g_mpv, "audio-fallback-to-null", "yes");
  mpv_set_property_string(g_mpv, "audio-client-name", kAppName);
  mpv_set_property_string(g_mpv, "title", kAppName);
}

void EnsureRenderContext(GtkGLArea* area) {
  if (g_renderContext != nullptr) {
    return;
  }

  EnsureMpvHandle();
  if (g_mpv == nullptr) {
    return;
  }

  gtk_gl_area_make_current(area);
  if (gtk_gl_area_get_error(area) != nullptr) {
    g_warning("GtkGLArea current context failed");
    return;
  }

  GdkGLContext* gl_context = gtk_gl_area_get_context(area);
  if (gl_context == nullptr) {
    g_warning("GtkGLArea did not provide a GL context");
    return;
  }

  GdkDisplay* display = gdk_gl_context_get_display(gl_context);
  mpv_opengl_init_params gl_init{GetMpvProcAddress, display};
  std::vector<mpv_render_param> params = {
      {MPV_RENDER_PARAM_API_TYPE,
       const_cast<char*>(MPV_RENDER_API_TYPE_OPENGL)},
      {MPV_RENDER_PARAM_OPENGL_INIT_PARAMS, &gl_init},
  };

  if (display != nullptr && GDK_IS_WAYLAND_DISPLAY(display)) {
    params.push_back({MPV_RENDER_PARAM_WL_DISPLAY,
                      gdk_wayland_display_get_wl_display(display)});
  } else if (display != nullptr && GDK_IS_X11_DISPLAY(display)) {
    params.push_back(
        {MPV_RENDER_PARAM_X11_DISPLAY, gdk_x11_display_get_xdisplay(display)});
  }
  params.push_back({MPV_RENDER_PARAM_INVALID, nullptr});

  if (mpv_render_context_create(&g_renderContext, g_mpv, params.data()) < 0) {
    g_warning("mpv_render_context_create failed");
    g_renderContext = nullptr;
    return;
  }

  mpv_render_context_set_update_callback(g_renderContext, OnMpvRenderUpdate,
                                         nullptr);
}

void OnPlayerAreaRealize(GtkWidget* widget, gpointer) {
  EnsureRenderContext(GTK_GL_AREA(widget));
}

void OnPlayerAreaUnrealize(GtkWidget*, gpointer) {
  if (g_renderContext != nullptr) {
    mpv_render_context_set_update_callback(g_renderContext, nullptr, nullptr);
    mpv_render_context_free(g_renderContext);
    g_renderContext = nullptr;
  }
}

gboolean OnPlayerAreaRender(GtkGLArea* area, GdkGLContext*, gpointer) {
  gtk_gl_area_make_current(area);
  if (gtk_gl_area_get_error(area) != nullptr) {
    return FALSE;
  }

  glClearColor(0.0f, 0.0f, 0.0f, 1.0f);
  glClear(GL_COLOR_BUFFER_BIT);

  if (g_renderContext == nullptr) {
    return TRUE;
  }

  mpv_opengl_fbo fbo{
      .fbo = 0,
      .w = gtk_widget_get_width(GTK_WIDGET(area)),
      .h = gtk_widget_get_height(GTK_WIDGET(area)),
      .internal_format = 0,
  };
  int flip_y = 1;
  mpv_render_param params[] = {
      {MPV_RENDER_PARAM_OPENGL_FBO, &fbo},
      {MPV_RENDER_PARAM_FLIP_Y, &flip_y},
      {MPV_RENDER_PARAM_INVALID, nullptr},
  };
  mpv_render_context_render(g_renderContext, params);
  return TRUE;
}

void SendMpvCommand(const std::vector<std::string>& args) {
  EnsureMpvHandle();
  if (g_mpv == nullptr || args.empty()) {
    return;
  }
  std::vector<const char*> cargs;
  cargs.reserve(args.size() + 1);
  for (const auto& arg : args) {
    cargs.push_back(arg.c_str());
  }
  cargs.push_back(nullptr);
  mpv_command(g_mpv, cargs.data());
}

}  // namespace

GtkWidget* CreatePlayerArea() {
  if (g_playerArea != nullptr) {
    return GTK_WIDGET(g_playerArea);
  }

  g_playerArea = GTK_GL_AREA(gtk_gl_area_new());
  gtk_gl_area_set_auto_render(g_playerArea, FALSE);
  gtk_widget_set_hexpand(GTK_WIDGET(g_playerArea), TRUE);
  gtk_widget_set_vexpand(GTK_WIDGET(g_playerArea), TRUE);
  gtk_widget_set_visible(GTK_WIDGET(g_playerArea), FALSE);
  g_object_add_weak_pointer(G_OBJECT(g_playerArea),
                            reinterpret_cast<gpointer*>(&g_playerArea));
  g_signal_connect(g_playerArea, "realize", G_CALLBACK(OnPlayerAreaRealize),
                   nullptr);
  g_signal_connect(g_playerArea, "unrealize",
                   G_CALLBACK(OnPlayerAreaUnrealize), nullptr);
  g_signal_connect(g_playerArea, "render", G_CALLBACK(OnPlayerAreaRender),
                   nullptr);
  return GTK_WIDGET(g_playerArea);
}

void CleanupPlayer() {
  SetPlayerVisible(false);

  if (g_renderContext != nullptr) {
    mpv_render_context_set_update_callback(g_renderContext, nullptr, nullptr);
    mpv_render_context_free(g_renderContext);
    g_renderContext = nullptr;
  }

  if (g_mpv != nullptr) {
    mpv_set_wakeup_callback(g_mpv, nullptr, nullptr);
    mpv_terminate_destroy(g_mpv);
    g_mpv = nullptr;
  }
}

void HandleMpvCommand(const std::vector<std::string>& args) {
  EnsureMpvHandle();
  if (args.empty()) {
    return;
  }

  if (args.front() == "loadfile") {
    SetPlayerVisible(true);
  } else if (args.front() == "stop") {
    SetPlayerVisible(false);
  }

  SendMpvCommand(args);
}

void HandleMpvSetProp(const std::vector<std::string>& args) {
  EnsureMpvHandle();
  if (g_mpv == nullptr || args.size() < 2) {
    return;
  }

  std::string value = args[1];
  if (value == "true") {
    value = "yes";
  } else if (value == "false") {
    value = "no";
  }
  mpv_set_property_string(g_mpv, args[0].c_str(), value.c_str());
}

void HandleMpvObserveProp(const std::vector<std::string>& args) {
  EnsureMpvHandle();
  if (g_mpv == nullptr || args.empty()) {
    return;
  }
  mpv_observe_property(g_mpv, 0, args[0].c_str(), MPV_FORMAT_NODE);
}

void HandleSeekHover(const std::vector<std::string>& args) {
  if (args.size() < 3) {
    return;
  }
  SendMpvCommand({"script-message-to", "thumbfast", "thumb", args[0], args[1],
                  args[2]});
}

void HandleSeekLeave() {
  SendMpvCommand({"script-message-to", "thumbfast", "clear"});
}

}  // namespace stremio
