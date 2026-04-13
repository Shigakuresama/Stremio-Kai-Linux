#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

repo_url='https://github.com/Shigakuresama/Stremio-Kai-Linux'
releases_url="$repo_url/releases"
api_releases_url='https://api.github.com/repos/Shigakuresama/Stremio-Kai-Linux/releases'
api_latest_url='https://api.github.com/repos/Shigakuresama/Stremio-Kai-Linux/releases/latest'

grep -q "$repo_url" "$repo_root/portable_config/webmods/Settings/enhanced-metadata.js"
grep -q "$repo_url" "$repo_root/portable_config/webmods/UI/welcome-wizard.js"
grep -q "$repo_url" "$repo_root/portable_config/webmods/Theme/Main.css"
grep -q "$api_latest_url" "$repo_root/portable_config/webmods/UI/update-notification.js"
grep -q "$releases_url" "$repo_root/portable_config/webmods/UI/update-notification.js"
grep -q "$releases_url" "$repo_root/portable_config/webmods/Utilities/navigation.js"
grep -q "$api_releases_url" "$repo_root/docs/script.js"
grep -q "$api_releases_url" "$repo_root/docs/changelog.js"
grep -q "$releases_url" "$repo_root/docs/changelog.js"

if rg -n 'https://github.com/allecsc/Stremio-Kai\b|https://api.github.com/repos/allecsc/Stremio-Kai|https://allecsc.github.io/Stremio-Kai/changelog.html' \
  "$repo_root/portable_config/webmods/Settings/enhanced-metadata.js" \
  "$repo_root/portable_config/webmods/UI/update-notification.js" \
  "$repo_root/portable_config/webmods/Utilities/navigation.js" \
  "$repo_root/portable_config/webmods/UI/welcome-wizard.js" \
  "$repo_root/portable_config/webmods/Theme/Main.css" \
  "$repo_root/docs/script.js" \
  "$repo_root/docs/changelog.js"; then
  echo "repo-facing Linux surfaces should not point at the old Stremio-Kai repo" >&2
  exit 1
fi
