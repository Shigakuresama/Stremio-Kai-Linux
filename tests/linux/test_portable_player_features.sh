#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

profile_manager="$repo_root/portable_config/scripts/profile-manager.lua"
input_conf="$repo_root/portable_config/input.conf"
mpv_conf="$repo_root/portable_config/mpv.conf"
settings_css="$repo_root/portable_config/webmods/Theme/Settings.css"

test -f "$profile_manager"
test -f "$input_conf"
test -f "$mpv_conf"
test -f "$settings_css"

grep -q 'split_shader_chain' "$profile_manager"
grep -q 'mp.set_property_native("glsl-shaders", shader_list)' "$profile_manager"
grep -q '\["anime4k-optimized"\]' "$profile_manager"
grep -q '\["anime4k-fast"\]' "$profile_manager"
grep -q '\["anime4k-hq"\]' "$profile_manager"
grep -q 'mp.register_script_message("anime4k-off"' "$profile_manager"
grep -q 'mp.register_script_message("clear-all-shaders"' "$profile_manager"
if grep -q 'mp.set_property("glsl-shaders", shader_chain)' "$profile_manager"; then
  echo "profile-manager should not set glsl-shaders as a single semicolon-delimited string" >&2
  exit 1
fi

grep -q 'F1[[:space:]].*script-message-to profile_manager anime4k-optimized' "$input_conf"
grep -q 'F2[[:space:]].*script-message-to profile_manager anime4k-fast' "$input_conf"
grep -q 'F3[[:space:]].*script-message-to profile_manager anime4k-hq' "$input_conf"
grep -q 'F4[[:space:]].*script-message-to profile_manager anime4k-off' "$input_conf"
grep -q 'Ctrl+F4[[:space:]].*script-message-to profile_manager clear-all-shaders' "$input_conf"
if grep -q 'F1[[:space:]].*set glsl-shaders' "$input_conf"; then
  echo "Anime4K preset shortcuts should route through profile-manager on Linux" >&2
  exit 1
fi

grep -q '^osd-color=1.0/1.0/1.0/1.0' "$mpv_conf"
grep -q '^osd-border-size=1.5' "$mpv_conf"
grep -q '^osd-border-color=0.0/0.0/0.0/1.0' "$mpv_conf"
if grep -q '^osd-color=0.0/0.0/0.0/1.0' "$mpv_conf"; then
  echo "mpv OSD text should not default to black" >&2
  exit 1
fi
if grep -q '^osd-outline-size=' "$mpv_conf"; then
  echo "mpv.conf should not use unsupported osd-outline-size option" >&2
  exit 1
fi
if grep -q '^osd-outline-color=' "$mpv_conf"; then
  echo "mpv.conf should not use unsupported osd-outline-color option" >&2
  exit 1
fi

grep -q 'color: var(--primary-foreground-color) !important;' "$settings_css"
