#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

test -f "$repo_root/README.md"
test -f "$repo_root/docs/index.html"
test -f "$repo_root/docs/script.js"

readme_header_section="$(awk '
/^---$/ { exit }
{ print }
' "$repo_root/README.md")"
printf '%s\n' "$readme_header_section" | grep -q 'https://github.com/Shigakuresama/Stremio-Kai-Linux/releases'
if printf '%s\n' "$readme_header_section" | grep -q 'releases/latest'; then
  echo "README header download link should point to the releases list, not /releases/latest" >&2
  exit 1
fi

grep -q 'Ubuntu' "$repo_root/README.md"
grep -q 'Ubuntu / Debian' "$repo_root/README.md"
grep -q '\.deb' "$repo_root/README.md"
grep -q '\.tar.gz' "$repo_root/README.md"
grep -q 'Windows + Linux' "$repo_root/docs/index.html"
grep -q 'Is Linux supported\?' "$repo_root/docs/index.html"
grep -q '"downloadUrl": "https://github.com/Shigakuresama/Stremio-Kai-Linux/releases"' "$repo_root/docs/index.html"
grep -q 'download-linux-deb' "$repo_root/docs/index.html"
grep -q 'download-linux-portable' "$repo_root/docs/index.html"
grep -q 'download-installer' "$repo_root/docs/index.html"
grep -q 'download-portable' "$repo_root/docs/index.html"
grep -q 'const RELEASES_URL = "https://github.com/Shigakuresama/Stremio-Kai-Linux/releases";' "$repo_root/docs/script.js"

linux_readme_section="$(awk '
/Option 4: Ubuntu \/ Debian/ { in_section = 1 }
/### 🔧 Configuration & Usage:/ { in_section = 0 }
in_section { print }
' "$repo_root/README.md")"
printf '%s\n' "$linux_readme_section" | grep -q 'https://github.com/Shigakuresama/Stremio-Kai-Linux/releases'
if printf '%s\n' "$linux_readme_section" | grep -q 'releases/latest'; then
  echo "Linux README section should point to the releases list, not /releases/latest" >&2
  exit 1
fi

REPO_ROOT="$repo_root" node --input-type=module <<'NODE'
import fs from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';

const repoRoot = process.env.REPO_ROOT;
const scriptPath = `${repoRoot}/docs/script.js`;
const htmlPath = `${repoRoot}/docs/index.html`;
const code = fs.readFileSync(scriptPath, 'utf8');
const html = fs.readFileSync(htmlPath, 'utf8');

assert.match(html, /id="download-linux-deb"[^>]*\shidden(?:\s|>)/);
assert.match(html, /id="download-linux-portable"[^>]*\shidden(?:\s|>)/);

function createElements() {
  return new Map([
    ['version-info', { textContent: '', innerHTML: '' }],
    ['download-installer', { href: '', hidden: false }],
    ['download-portable', { href: '', hidden: false }],
    ['download-linux-deb', { href: '', hidden: true }],
    ['download-linux-portable', { href: '', hidden: true }],
    ['download-count', { innerHTML: '' }],
  ]);
}

async function runScenario(releaseData) {
  const elements = createElements();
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
  return elements;
}

const fullRelease = await runScenario([
  {
    tag_name: 'v9.9.9',
    html_url: 'https://example.invalid/releases/v9.9.9',
    assets: [
      {
        name: 'stremio-kai_9.9.9_arm64.deb',
        browser_download_url: 'https://example.invalid/linux-arm64.deb',
        download_count: 9,
      },
      {
        name: 'stremio-kai_9.9.9_amd64.deb',
        browser_download_url: 'https://example.invalid/linux.deb',
        download_count: 10,
      },
      {
        name: 'stremio-kai_9.9.9_linux_arm64.tar.gz',
        browser_download_url: 'https://example.invalid/linux-arm64.tar.gz',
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
]);

assert.equal(fullRelease.get('version-info').textContent, 'Latest: v9.9.9');
assert.equal(fullRelease.get('download-installer').href, 'https://example.invalid/windows.exe');
assert.equal(fullRelease.get('download-portable').href, 'https://example.invalid/windows.7z');
assert.equal(fullRelease.get('download-linux-deb').href, 'https://example.invalid/linux.deb');
assert.equal(fullRelease.get('download-linux-portable').href, 'https://example.invalid/linux.tar.gz');
assert.equal(fullRelease.get('download-linux-deb').hidden, false);
assert.equal(fullRelease.get('download-linux-portable').hidden, false);

const windowsOnlyRelease = await runScenario([
  {
    tag_name: 'v9.9.8',
    html_url: 'https://example.invalid/releases/v9.9.8',
    assets: [
      {
        name: 'Stremio-Kai-Installer.exe',
        browser_download_url: 'https://example.invalid/windows-only.exe',
        download_count: 3,
      },
      {
        name: 'Stremio-Kai.7z',
        browser_download_url: 'https://example.invalid/windows-only.7z',
        download_count: 4,
      },
    ],
  },
]);

assert.equal(windowsOnlyRelease.get('download-installer').href, 'https://example.invalid/windows-only.exe');
assert.equal(windowsOnlyRelease.get('download-portable').href, 'https://example.invalid/windows-only.7z');
assert.equal(windowsOnlyRelease.get('download-linux-deb').hidden, true);
assert.equal(windowsOnlyRelease.get('download-linux-portable').hidden, true);
NODE
