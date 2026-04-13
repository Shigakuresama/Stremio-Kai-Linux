# Stremio Kai Linux Distribution Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Build an Ubuntu-first downloadable Stremio Kai release as a `.deb` and portable `.tar.gz` by pinning `stremio-community-v5`, adding a Linux shell/runtime path, layering Kai assets with Linux overrides, packaging the result, and updating release metadata.

**Architecture:** This repository remains the Kai overlay and release orchestration layer. The implementation fetches a pinned `stremio-community-v5` revision into a build workspace, overlays Linux-specific shell files and Kai assets, stages a Linux app bundle, then produces `.deb` and `.tar.gz` artifacts from that staged bundle. Windows support remains intact by isolating Linux-only behavior under `build/linux` and applying it only during Linux assembly.

**Tech Stack:** Bash, CMake, C++20, GTK, WebKitGTK, libmpv, Debian packaging tools, GitHub Actions, existing Kai `portable_config`

---

**Execution Setup:** Run this plan from a dedicated worktree, for example:

```bash
git worktree add ../Stremio-Kai-linux -b feature/linux-kai-download
cd ../Stremio-Kai-linux
```

### Task 1: Pin Upstream Source And Bootstrap Linux Workspace

**Files:**
- Create: `.gitignore`
- Create: `build/linux/upstream-source.json`
- Create: `build/linux/fetch_upstream.sh`
- Test: `tests/linux/test_fetch_upstream.sh`

**Step 1: Write the failing test**

```bash
#!/usr/bin/env bash
set -euo pipefail

test -f build/linux/upstream-source.json
test -f build/linux/fetch_upstream.sh
grep -q '"repo": "https://github.com/Zaarrg/stremio-community-v5.git"' build/linux/upstream-source.json
grep -q '"ref": "' build/linux/upstream-source.json
grep -q 'git clone' build/linux/fetch_upstream.sh
grep -q 'git checkout' build/linux/fetch_upstream.sh
```

**Step 2: Run test to verify it fails**

Run: `bash tests/linux/test_fetch_upstream.sh`
Expected: FAIL because the manifest and fetch script do not exist yet.

**Step 3: Write minimal implementation**

Create `.gitignore` entries for Linux build artifacts such as:

```gitignore
/out/
/tmp/
/dist/
/.cache/
```

Create `build/linux/upstream-source.json` with:

```json
{
  "repo": "https://github.com/Zaarrg/stremio-community-v5.git",
  "ref": "5.0.0-beta.21"
}
```

Create `build/linux/fetch_upstream.sh` that:

- reads `build/linux/upstream-source.json`
- clones upstream into a caller-provided destination
- checks out the pinned ref
- prints the resolved commit SHA

**Step 4: Run test to verify it passes**

Run: `bash tests/linux/test_fetch_upstream.sh`
Expected: PASS with exit code `0`.

**Step 5: Commit**

```bash
git add .gitignore build/linux/upstream-source.json build/linux/fetch_upstream.sh tests/linux/test_fetch_upstream.sh
git commit -m "build: add Linux upstream pin and fetch bootstrap"
```

### Task 2: Assemble Kai Linux Overlay And Config Overrides

**Files:**
- Create: `build/linux/overlay/portable_config/script-opts/thumbfast.conf`
- Create: `build/linux/overlay/portable_config/stremio-settings.ini`
- Create: `build/linux/assemble_linux_bundle.sh`
- Test: `tests/linux/test_linux_overlay.sh`

**Step 1: Write the failing test**

```bash
#!/usr/bin/env bash
set -euo pipefail

stage_dir="$(mktemp -d)"
trap 'rm -rf "$stage_dir"' EXIT

bash build/linux/assemble_linux_bundle.sh --stage "$stage_dir"

test -f "$stage_dir/portable_config/script-opts/thumbfast.conf"
grep -q '^mpv_path=mpv$' "$stage_dir/portable_config/script-opts/thumbfast.conf"
grep -q '^direct_io=no$' "$stage_dir/portable_config/script-opts/thumbfast.conf"
test -d "$stage_dir/portable_config/webmods"
```

**Step 2: Run test to verify it fails**

Run: `bash tests/linux/test_linux_overlay.sh`
Expected: FAIL because the assembly script and Linux overrides do not exist yet.

**Step 3: Write minimal implementation**

Create `build/linux/overlay/portable_config/script-opts/thumbfast.conf` with Linux-safe values:

```conf
socket=
thumbnail=
scale_factor=1
tone_mapping=yes
overlay_id=42
spawn_first=yes
quit_after_inactivity=0
network=yes
audio=no
hwdec=yes
direct_io=no
mpv_path=mpv
```

Create `build/linux/assemble_linux_bundle.sh` that:

- copies repo `portable_config` into a staging directory
- overlays `build/linux/overlay/portable_config`
- leaves the original Windows files untouched in the repository

**Step 4: Run test to verify it passes**

Run: `bash tests/linux/test_linux_overlay.sh`
Expected: PASS with the staged `thumbfast.conf` using Linux values and Kai webmods present.

**Step 5: Commit**

```bash
git add build/linux/overlay/portable_config/script-opts/thumbfast.conf build/linux/overlay/portable_config/stremio-settings.ini build/linux/assemble_linux_bundle.sh tests/linux/test_linux_overlay.sh
git commit -m "build: add Linux Kai overlay assembly"
```

### Task 3: Add Linux Upstream Overlay Sync Tooling

**Files:**
- Create: `build/linux/upstream-overlay/CMakeLists.txt`
- Create: `build/linux/upstream-overlay/src/platform/linux_platform.h`
- Create: `build/linux/upstream-overlay/src/platform/linux_platform.cpp`
- Create: `build/linux/sync_upstream_overlay.sh`
- Test: `tests/linux/test_sync_upstream_overlay.sh`

**Step 1: Write the failing test**

```bash
#!/usr/bin/env bash
set -euo pipefail

workspace="$(mktemp -d)"
trap 'rm -rf "$workspace"' EXIT

bash build/linux/fetch_upstream.sh --dest "$workspace/upstream"
bash build/linux/sync_upstream_overlay.sh --upstream "$workspace/upstream"

grep -q 'WebKitGTK' "$workspace/upstream/CMakeLists.txt"
test -f "$workspace/upstream/src/platform/linux_platform.h"
test -f "$workspace/upstream/src/platform/linux_platform.cpp"
```

**Step 2: Run test to verify it fails**

Run: `bash tests/linux/test_sync_upstream_overlay.sh`
Expected: FAIL because the overlay sync files do not exist yet.

**Step 3: Write minimal implementation**

Create `build/linux/upstream-overlay/CMakeLists.txt` that replaces the Windows-only build dependencies with Linux ones such as:

```cmake
find_package(PkgConfig REQUIRED)
pkg_check_modules(GTK4 REQUIRED gtk4)
pkg_check_modules(WEBKIT REQUIRED webkitgtk-6.0)
pkg_check_modules(MPV REQUIRED mpv)
```

Create `build/linux/sync_upstream_overlay.sh` that:

- copies `build/linux/upstream-overlay/CMakeLists.txt` onto the upstream checkout
- copies Linux platform files into `src/platform`
- prints the overlaid file list for debugging

**Step 4: Run test to verify it passes**

Run: `bash tests/linux/test_sync_upstream_overlay.sh`
Expected: PASS with Linux build references present in the patched checkout.

**Step 5: Commit**

```bash
git add build/linux/upstream-overlay/CMakeLists.txt build/linux/upstream-overlay/src/platform/linux_platform.h build/linux/upstream-overlay/src/platform/linux_platform.cpp build/linux/sync_upstream_overlay.sh tests/linux/test_sync_upstream_overlay.sh
git commit -m "build: add Linux upstream overlay sync"
```

### Task 4: Replace Windows Shell Sources With Linux Equivalents

**Files:**
- Create: `build/linux/upstream-overlay/src/main.cpp`
- Create: `build/linux/upstream-overlay/src/node/server.cpp`
- Create: `build/linux/upstream-overlay/src/utils/config.cpp`
- Create: `build/linux/upstream-overlay/src/webview/webview.cpp`
- Test: `tests/linux/test_linux_shell_sources.sh`

**Step 1: Write the failing test**

```bash
#!/usr/bin/env bash
set -euo pipefail

test -f build/linux/upstream-overlay/src/main.cpp
test -f build/linux/upstream-overlay/src/node/server.cpp
test -f build/linux/upstream-overlay/src/utils/config.cpp
test -f build/linux/upstream-overlay/src/webview/webview.cpp

grep -q '#include <gtk/gtk.h>' build/linux/upstream-overlay/src/main.cpp
grep -q 'webkit_web_view' build/linux/upstream-overlay/src/webview/webview.cpp
grep -q 'g_spawn_async_with_pipes' build/linux/upstream-overlay/src/node/server.cpp
grep -q 'portable_config/stremio-settings.ini' build/linux/upstream-overlay/src/utils/config.cpp
```

**Step 2: Run test to verify it fails**

Run: `bash tests/linux/test_linux_shell_sources.sh`
Expected: FAIL because the Linux replacement source files do not exist yet.

**Step 3: Write minimal implementation**

Create Linux source replacements that preserve the current app responsibilities while swapping Windows APIs for Linux equivalents:

- `src/main.cpp`: GTK app bootstrap, window creation, and main loop
- `src/webview/webview.cpp`: WebKitGTK webview setup and shell bridge hooks
- `src/node/server.cpp`: runtime process launch via GLib or POSIX process APIs
- `src/utils/config.cpp`: Linux path resolution for bundled `portable_config/stremio-settings.ini`

Start with compile-oriented stubs before filling in full parity behavior.

**Step 4: Run test to verify it passes**

Run: `bash tests/linux/test_linux_shell_sources.sh`
Expected: PASS with the Linux includes and path handling markers present.

**Step 5: Commit**

```bash
git add build/linux/upstream-overlay/src/main.cpp build/linux/upstream-overlay/src/node/server.cpp build/linux/upstream-overlay/src/utils/config.cpp build/linux/upstream-overlay/src/webview/webview.cpp tests/linux/test_linux_shell_sources.sh
git commit -m "feat: add Linux shell source replacements"
```

### Task 5: Build And Stage The Linux App Bundle

**Files:**
- Create: `build/linux/build_linux_shell.sh`
- Create: `build/linux/stage_linux_runtime.sh`
- Create: `build/linux/build_linux_bundle.sh`
- Test: `tests/linux/test_build_linux_bundle.sh`

**Step 1: Write the failing test**

```bash
#!/usr/bin/env bash
set -euo pipefail

grep -q -- '--dest' build/linux/build_linux_bundle.sh
grep -q 'fetch_upstream.sh' build/linux/build_linux_bundle.sh
grep -q 'sync_upstream_overlay.sh' build/linux/build_linux_bundle.sh
grep -q 'assemble_linux_bundle.sh' build/linux/build_linux_bundle.sh
grep -q 'cmake -S' build/linux/build_linux_shell.sh
grep -q 'server.js' build/linux/stage_linux_runtime.sh
```

**Step 2: Run test to verify it fails**

Run: `bash tests/linux/test_build_linux_bundle.sh`
Expected: FAIL because the build orchestration scripts do not exist yet.

**Step 3: Write minimal implementation**

Create:

- `build/linux/build_linux_shell.sh` to configure and build the Linux shell in a caller-provided build directory
- `build/linux/stage_linux_runtime.sh` to stage `server.js`, Linux runtime binaries, and Kai assets
- `build/linux/build_linux_bundle.sh` to orchestrate fetch, sync, build, runtime staging, and Kai overlay assembly

Add a `--dry-run` option to all three scripts so tests can exercise the flow without compiling immediately.

**Step 4: Run test to verify it passes**

Run: `bash tests/linux/test_build_linux_bundle.sh`
Expected: PASS with all orchestration entrypoints present.

**Step 5: Commit**

```bash
git add build/linux/build_linux_shell.sh build/linux/stage_linux_runtime.sh build/linux/build_linux_bundle.sh tests/linux/test_build_linux_bundle.sh
git commit -m "build: add Linux bundle orchestration"
```

### Task 6: Package Debian And Portable Linux Artifacts

**Files:**
- Create: `packaging/linux/DEBIAN/control`
- Create: `packaging/linux/usr/bin/stremio-kai`
- Create: `packaging/linux/usr/share/applications/stremio-kai.desktop`
- Create: `packaging/linux/usr/share/icons/hicolor/256x256/apps/stremio-kai.png`
- Create: `build/linux/package_linux.sh`
- Test: `tests/linux/test_package_layout.sh`

**Step 1: Write the failing test**

```bash
#!/usr/bin/env bash
set -euo pipefail

test -f packaging/linux/DEBIAN/control
test -f packaging/linux/usr/bin/stremio-kai
test -f packaging/linux/usr/share/applications/stremio-kai.desktop
grep -q '^Package: stremio-kai$' packaging/linux/DEBIAN/control
grep -q '^Exec=/usr/bin/stremio-kai$' packaging/linux/usr/share/applications/stremio-kai.desktop
grep -q 'dpkg-deb --build' build/linux/package_linux.sh
grep -q 'tar -czf' build/linux/package_linux.sh
```

**Step 2: Run test to verify it fails**

Run: `bash tests/linux/test_package_layout.sh`
Expected: FAIL because the packaging assets do not exist yet.

**Step 3: Write minimal implementation**

Create Debian packaging assets with:

- package name `stremio-kai`
- installed launcher `/usr/bin/stremio-kai`
- desktop entry pointing to the launcher
- icon path matching the desktop entry

Create `build/linux/package_linux.sh` that:

- takes a staged app directory
- builds `stremio-kai_<version>_amd64.deb`
- builds `stremio-kai_<version>_linux_x64.tar.gz`

**Step 4: Run test to verify it passes**

Run: `bash tests/linux/test_package_layout.sh`
Expected: PASS with Debian control metadata and both package commands present.

**Step 5: Commit**

```bash
git add packaging/linux/DEBIAN/control packaging/linux/usr/bin/stremio-kai packaging/linux/usr/share/applications/stremio-kai.desktop packaging/linux/usr/share/icons/hicolor/256x256/apps/stremio-kai.png build/linux/package_linux.sh tests/linux/test_package_layout.sh
git commit -m "build: add Linux packaging assets"
```

### Task 7: Add Ubuntu Smoke Tests And Release Workflow

**Files:**
- Create: `tests/linux/test_smoke_bundle.sh`
- Create: `tests/linux/test_release_metadata.sh`
- Create: `.github/workflows/linux-release.yml`
- Modify: `build/linux/build_linux_bundle.sh`

**Step 1: Write the failing test**

```bash
#!/usr/bin/env bash
set -euo pipefail

test -f .github/workflows/linux-release.yml
grep -q 'ubuntu-' .github/workflows/linux-release.yml
grep -q 'stremio-kai_.*_amd64.deb' .github/workflows/linux-release.yml
grep -q 'linux_x64.tar.gz' .github/workflows/linux-release.yml
grep -q 'ldd' tests/linux/test_smoke_bundle.sh
grep -q 'portable_config/webmods' tests/linux/test_smoke_bundle.sh
```

**Step 2: Run test to verify it fails**

Run: `bash tests/linux/test_release_metadata.sh`
Expected: FAIL because the workflow and smoke tests do not exist yet.

**Step 3: Write minimal implementation**

Create:

- `tests/linux/test_smoke_bundle.sh` to validate a staged bundle has the launcher, runtime files, `portable_config`, and dynamically linked dependencies resolvable on Ubuntu
- `tests/linux/test_release_metadata.sh` to validate the workflow references Linux artifacts
- `.github/workflows/linux-release.yml` to build the Linux bundle on Ubuntu and upload the `.deb` and `.tar.gz` artifacts

**Step 4: Run test to verify it passes**

Run: `bash tests/linux/test_release_metadata.sh`
Expected: PASS with Linux workflow references present.

**Step 5: Commit**

```bash
git add tests/linux/test_smoke_bundle.sh tests/linux/test_release_metadata.sh .github/workflows/linux-release.yml build/linux/build_linux_bundle.sh
git commit -m "ci: add Linux release workflow and smoke tests"
```

### Task 8: Update Docs And Release Site For Linux Downloads

**Files:**
- Modify: `README.md`
- Modify: `docs/index.html`
- Modify: `docs/script.js`
- Test: `tests/linux/test_docs_linux_downloads.sh`

**Step 1: Write the failing test**

```bash
#!/usr/bin/env bash
set -euo pipefail

grep -q 'Ubuntu' README.md
grep -q 'Linux' README.md
grep -q 'Linux' docs/index.html
grep -q '.deb' docs/script.js
grep -q 'tar.gz' docs/script.js
```

**Step 2: Run test to verify it fails**

Run: `bash tests/linux/test_docs_linux_downloads.sh`
Expected: FAIL because the docs and release script still describe a Windows-only product.

**Step 3: Write minimal implementation**

Update:

- `README.md` installation section to add Ubuntu `.deb` and portable tarball instructions
- `docs/index.html` copy, metadata, and FAQ so the site no longer claims Linux is unsupported
- `docs/script.js` release asset selection so download buttons can prefer Linux `.deb` and `.tar.gz` artifacts when present

Keep Windows paths available; do not remove existing Windows downloads.

**Step 4: Run test to verify it passes**

Run: `bash tests/linux/test_docs_linux_downloads.sh`
Expected: PASS with Linux installation copy and Linux artifact matching in the site script.

**Step 5: Commit**

```bash
git add README.md docs/index.html docs/script.js tests/linux/test_docs_linux_downloads.sh
git commit -m "docs: advertise Linux Stremio Kai downloads"
```
