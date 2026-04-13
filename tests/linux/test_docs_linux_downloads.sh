#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

test -f "$repo_root/README.md"
test -f "$repo_root/docs/index.html"
test -f "$repo_root/docs/script.js"

grep -q 'Ubuntu' "$repo_root/README.md"
grep -q 'Ubuntu / Debian' "$repo_root/README.md"
grep -q '\.deb' "$repo_root/README.md"
grep -q '\.tar.gz' "$repo_root/README.md"
grep -q 'Windows + Linux' "$repo_root/docs/index.html"
grep -q 'Is Linux supported\?' "$repo_root/docs/index.html"
grep -q 'download-linux-deb' "$repo_root/docs/index.html"
grep -q 'download-linux-portable' "$repo_root/docs/index.html"

REPO_ROOT="$repo_root" node --input-type=module <<'NODE'
import fs from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';

const repoRoot = process.env.REPO_ROOT;
const scriptPath = `${repoRoot}/docs/script.js`;
const code = fs.readFileSync(scriptPath, 'utf8');

const elements = new Map([
  ['version-info', { textContent: '', innerHTML: '' }],
  ['download-installer', { href: '' }],
  ['download-portable', { href: '' }],
  ['download-linux-deb', { href: '' }],
  ['download-linux-portable', { href: '' }],
  ['download-count', { innerHTML: '' }],
]);

const releaseData = [
  {
    tag_name: 'v9.9.9',
    html_url: 'https://example.invalid/releases/v9.9.9',
    assets: [
      {
        name: 'stremio-kai_9.9.9_amd64.deb',
        browser_download_url: 'https://example.invalid/linux.deb',
        download_count: 10,
      },
      {
        name: 'stremio-kai_9.9.9_linux_x64.tar.gz',
        browser_download_url: 'https://example.invalid/linux.tar.gz',
        download_count: 11,
      },
      {
        name: 'Stremio-Kai-Installer.exe',
        browser_download_url: 'https://example.invalid/windows.exe',
        download_count: 12,
      },
      {
        name: 'Stremio-Kai.7z',
        browser_download_url: 'https://example.invalid/windows.7z',
        download_count: 13,
      },
    ],
  },
];

const context = vm.createContext({
  console,
  Date,
  JSON,
  sessionStorage: {
    getItem() {
      return null;
    },
    setItem() {},
    removeItem() {},
  },
  fetch: async () => ({
    ok: true,
    json: async () => releaseData,
  }),
  document: {
    getElementById(id) {
      return elements.get(id) || null;
    },
    querySelectorAll() {
      return [];
    },
    querySelector() {
      return null;
    },
    addEventListener() {},
    body: { style: {} },
  },
  IntersectionObserver: class {},
});

vm.runInContext(code, context, { filename: scriptPath });
await context.fetchReleaseData();

assert.equal(elements.get('version-info').textContent, 'Latest: v9.9.9');
assert.equal(elements.get('download-installer').href, 'https://example.invalid/windows.exe');
assert.equal(elements.get('download-portable').href, 'https://example.invalid/windows.7z');
assert.equal(elements.get('download-linux-deb').href, 'https://example.invalid/linux.deb');
assert.equal(elements.get('download-linux-portable').href, 'https://example.invalid/linux.tar.gz');
NODE
