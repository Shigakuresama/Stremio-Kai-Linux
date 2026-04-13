# Stremio Kai Linux Distribution Design

## Goal

Ship a downloadable Ubuntu-first Stremio Kai release that preserves the Kai experience as closely as possible to Windows while using Linux-native runtime components where Windows-only internals cannot be reused.

## User Requirements

- Linux users should be able to download Stremio Kai directly.
- The Linux release should behave as close as possible to the Windows release.
- Ubuntu/Debian is the first supported Linux target.
- Linux-native substitutions are acceptable when they preserve the same user-facing behavior.

## Current State

### This Repository

This repository currently contains the Kai customization layer:

- `portable_config` for mpv, scripts, settings, and webmods
- website/docs/release metadata
- no full desktop shell source
- no Linux packaging scripts

### Upstream Base

The selected base is `Zaarrg/stremio-community-v5`.

Observed upstream state on 2026-04-12:

- current tagged releases extend through `5.0.0-beta.21`
- release artifacts are still Windows-only
- `CMakeLists.txt` links `unofficial-webview2::webview2`, Win32 libraries, and Windows `libmpv` binaries
- `src/main.cpp`, `src/node/server.cpp`, and `src/utils/config.cpp` depend directly on Win32 APIs

Conclusion: Linux support is not hidden behind a flag. A real Ubuntu release requires a Linux shell and packaging path, not a small config tweak.

## Decision

Build a native Ubuntu Stremio Kai distribution on top of a pinned `stremio-community-v5` source revision, with Kai layered on after upstream checkout and before packaging.

## Supported Outputs

The first Linux deliverables will be:

- `stremio-kai_<version>_amd64.deb`
- `stremio-kai_<version>_linux_x64.tar.gz`

The `.deb` is the primary distribution target. The tarball is the portable fallback.

## Architecture

### 1. Pinned Upstream Source

This repository becomes the authoritative Kai overlay and Linux packaging project.

It will pin:

- upstream repo URL
- upstream commit or tag
- overlay version metadata

That makes Linux builds reproducible and prevents silent drift in upstream shell behavior.

### 2. Linux Shell Layer

The Windows shell cannot be reused as-is because it is tied to:

- WebView2
- Win32 window management
- Windows process/job APIs
- Windows path and INI helpers
- Windows update/install assumptions

The Linux release should replace only the OS-specific shell substrate while preserving the Kai app model:

- embedded web UI shell
- native mpv playback bridge
- server/runtime supervision
- native config persistence
- protocol and file-open handling
- updater and release metadata hooks

Recommended Linux shell stack:

- `GTK`
- `WebKitGTK`
- Linux `libmpv`

This keeps the shell native and close in architecture to the current desktop app instead of rewriting the product around a different app stack.

### 3. Kai Overlay Assembly

The build pipeline should stage a Linux bundle by combining:

1. pinned upstream source checkout
2. Linux shell additions and upstream patching
3. Kai assets from this repository
4. Linux-only overrides for Windows-specific config values

Kai-controlled assets remain portable-style and bundled with the app:

- `portable_config`
- webmods
- mpv scripts
- settings defaults
- metadata enhancements

### 4. Linux-Specific Overrides

Some current assets assume Windows behavior and need Linux-adapted versions.

Known in-repo example:

- `portable_config/script-opts/thumbfast.conf` currently enables Windows-native I/O and hardcodes `portable_config/mpv/mpv.exe`

Linux overrides should preserve feature behavior while replacing:

- executable paths
- named pipe assumptions
- `%localappdata%` and backslash paths
- Windows-only installer/runtime references

Windows support must remain intact. Linux-specific changes should live in explicit Linux overlay files unless a shared cross-platform fix is clearly better.

## Feature Parity Targets

The following are required for Linux v1:

- Kai webmods and UI customizations
- native mpv playback with Kai profiles
- skip intro notifications
- smart track selection
- hover-seek thumbnails
- metadata enhancements and settings UI
- local file playback
- magnet handling
- drag-and-drop subtitles
- persistent Kai settings and `portable_config`

The following may use Linux-native implementations while keeping equivalent user-facing behavior:

- embedded browser runtime
- runtime/server supervision
- update/install mechanism
- app launcher and desktop integration

## Packaging Model

### Debian Package

The `.deb` should install a self-contained app directory that includes:

- shell binary
- Linux runtime payload
- Kai `portable_config`
- desktop entry
- icon assets
- launch wrapper

The package should avoid requiring a separate user-managed Stremio installation.

### Portable Tarball

The tarball should mirror the same assembled app directory and be runnable from an extracted folder.

## Runtime Model

The Linux launcher should:

- resolve bundled paths reliably
- expose writable config/cache locations
- initialize the embedded web runtime
- start the streaming runtime process
- hand off playback to bundled or resolved Linux `libmpv`
- preserve the Kai directory model so scripts and settings behave predictably

## Release Flow

1. Resolve pinned upstream source.
2. Apply Linux shell changes.
3. Assemble Kai overlay and Linux overrides.
4. Build Linux shell and stage runtime payload.
5. Package `.deb` and `.tar.gz`.
6. Run smoke tests on Ubuntu.
7. Publish Linux artifacts alongside existing Windows assets.
8. Update docs/site metadata to advertise Linux downloads.

## Error Handling

The Linux build and runtime must fail clearly when required pieces are missing.

Examples:

- upstream checkout mismatch
- missing Linux runtime payload
- missing `libmpv`
- unwritable config/cache path
- failed embedded web runtime startup
- invalid Kai overlay contents

Failures should emit Linux-specific diagnostics instead of generic Windows-oriented crash behavior.

## Risks

### Upstream Scope Risk

`stremio-community-v5` currently ships a Windows-first shell. Linux support will require non-trivial shell work.

Mitigation:

- pin upstream
- isolate Linux-specific changes
- patch minimally where possible

### Feature Parity Risk

Some Windows-only integrations may not map one-to-one on Ubuntu.

Mitigation:

- treat user-facing parity as the requirement
- allow Linux-native substitutions internally
- document any unavoidable gaps explicitly

### Release Maintenance Risk

A Linux release can drift if it is not reproducible.

Mitigation:

- script the full assembly pipeline
- validate package contents in CI
- build from pinned upstream revisions only

## Success Criteria

This design is successful when:

- Ubuntu users can download Stremio Kai directly as `.deb` or tarball
- no separate Stremio install is required
- Kai webmods, mpv behavior, and automation features work with Linux-native substitutions where necessary
- package assembly is scripted and reproducible
- docs and release metadata expose Linux artifacts clearly
