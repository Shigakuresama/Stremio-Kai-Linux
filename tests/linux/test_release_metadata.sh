#!/usr/bin/env bash
set -euo pipefail

workflow=".github/workflows/linux-release.yml"

test -f "$workflow"

grep -q 'workflow_dispatch:' "$workflow"
grep -q 'inputs:' "$workflow"
grep -q 'release_version:' "$workflow"
grep -Fq "      - '[0-9]*'" "$workflow"
grep -Eq 'ubuntu-(latest|[0-9]+\.[0-9]+)' "$workflow"
grep -q 'build/linux/build_linux_bundle.sh' "$workflow"
grep -q 'build/linux/package_linux.sh' "$workflow"
grep -Eq '0\.0\.0~dev\$\{GITHUB_RUN_NUMBER\}' "$workflow"
grep -Fq 'dpkg --validate-version "$version"' "$workflow"
grep -Eq 'stremio-kai_.*_amd64\.deb' "$workflow"
grep -Eq 'stremio-kai_.*_linux_x64\.tar\.gz' "$workflow"
grep -q 'upload-artifact' "$workflow"
! grep -q 'raw.githubusercontent.com/Zaarrg/stremio-community-v5' "$workflow"
