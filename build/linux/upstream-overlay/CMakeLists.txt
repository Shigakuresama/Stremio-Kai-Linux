cmake_minimum_required(VERSION 3.16)

project(stremio VERSION "5.0.20")

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

find_package(PkgConfig REQUIRED)
pkg_check_modules(GTK4 REQUIRED gtk4)
pkg_check_modules(GTK4_WAYLAND REQUIRED gtk4-wayland)
pkg_check_modules(GTK4_X11 REQUIRED gtk4-x11)
pkg_check_modules(WEBKIT REQUIRED webkitgtk-6.0)
pkg_check_modules(MPV REQUIRED mpv)
pkg_check_modules(EPOXY REQUIRED epoxy)

find_package(CURL REQUIRED)

add_executable(${PROJECT_NAME}
  src/main.cpp
  src/core/globals.cpp
  src/node/server.cpp
  src/utils/helpers.cpp
  src/utils/config.cpp
  src/player/player.cpp
  src/webview/kai_bridge.cpp
  src/webview/webview.cpp
  src/platform/linux_platform.cpp
)

target_include_directories(${PROJECT_NAME} PRIVATE
  ${GTK4_INCLUDE_DIRS}
  ${GTK4_WAYLAND_INCLUDE_DIRS}
  ${GTK4_X11_INCLUDE_DIRS}
  ${WEBKIT_INCLUDE_DIRS}
  ${MPV_INCLUDE_DIRS}
  ${EPOXY_INCLUDE_DIRS}
  ${CMAKE_CURRENT_SOURCE_DIR}/src
)

target_compile_options(${PROJECT_NAME} PRIVATE
  ${GTK4_CFLAGS_OTHER}
  ${GTK4_WAYLAND_CFLAGS_OTHER}
  ${GTK4_X11_CFLAGS_OTHER}
  ${WEBKIT_CFLAGS_OTHER}
  ${MPV_CFLAGS_OTHER}
  ${EPOXY_CFLAGS_OTHER}
)

target_link_libraries(${PROJECT_NAME} PRIVATE
  ${GTK4_LIBRARIES}
  ${GTK4_WAYLAND_LIBRARIES}
  ${GTK4_X11_LIBRARIES}
  ${WEBKIT_LIBRARIES}
  ${MPV_LIBRARIES}
  ${EPOXY_LIBRARIES}
  CURL::libcurl
)
