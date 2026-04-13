#!/usr/bin/env bash
set -euo pipefail

test -f build/linux/upstream-source.json
test -f build/linux/fetch_upstream.sh
grep -q '"repo": "https://github.com/Zaarrg/stremio-community-v5.git"' build/linux/upstream-source.json
grep -q '"ref": "' build/linux/upstream-source.json
grep -q 'git clone' build/linux/fetch_upstream.sh
grep -q 'git checkout' build/linux/fetch_upstream.sh
