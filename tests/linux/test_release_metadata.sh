#!/usr/bin/env bash
set -euo pipefail

workflow=".github/workflows/linux-release.yml"

test -f "$workflow"

grep -Eq 'ubuntu-(latest|[0-9]+\.[0-9]+)' "$workflow"
grep -q 'build/linux/build_linux_bundle.sh' "$workflow"
grep -q 'build/linux/package_linux.sh' "$workflow"
grep -Eq 'stremio-kai_.*_amd64\.deb' "$workflow"
grep -Eq 'stremio-kai_.*_linux_x64\.tar\.gz' "$workflow"
grep -q 'upload-artifact' "$workflow"
