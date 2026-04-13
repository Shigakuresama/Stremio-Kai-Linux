#include "kai_bridge.h"

#include <array>
#include <cctype>
#include <filesystem>
#include <sstream>
#include <string_view>
#include <unordered_map>

#include "../core/globals.h"

namespace stremio {
namespace {

constexpr std::string_view kKaiSchemePrefix = "stremio-kai://assets/";
constexpr std::string_view kKaiBridgePrefix = "stremio-kai://bridge/";

const std::array<const char*, 14> kStyleUrls = {
    "stremio-kai://assets/webmods/Theme/Main.css",
    "stremio-kai://assets/webmods/Theme/Board.css",
    "stremio-kai://assets/webmods/Theme/Discover.css",
    "stremio-kai://assets/webmods/Theme/Library.css",
    "stremio-kai://assets/webmods/Theme/Episodes.css",
    "stremio-kai://assets/webmods/Theme/Calendar.css",
    "stremio-kai://assets/webmods/Theme/Addons.css",
    "stremio-kai://assets/webmods/Theme/Settings.css",
    "stremio-kai://assets/webmods/UI/details-enhancer.css",
    "stremio-kai://assets/webmods/UI/hover-popup.css",
    "stremio-kai://assets/webmods/UI/seekbar-hover-time.css",
    "stremio-kai://assets/webmods/UI/update-notification.css",
    "stremio-kai://assets/webmods/UI/welcome-wizard.css",
    "stremio-kai://assets/webmods/UI/Hero%20Banner/HeroBanner.css",
};

const std::array<const char*, 40> kScriptUrls = {
    "stremio-kai://assets/webmods/Utilities/navigation.js",
    "stremio-kai://assets/webmods/Settings/custom-shortcuts.js",
    "stremio-kai://assets/webmods/Settings/auto-fullscreen.js",
    "stremio-kai://assets/webmods/Settings/oled-theme-toggle.js",
    "stremio-kai://assets/webmods/Settings/mpv-settings.js",
    "stremio-kai://assets/webmods/Settings/enhanced-metadata.js",
    "stremio-kai://assets/webmods/Metadata/config.js",
    "stremio-kai://assets/webmods/Metadata/Utils/ratings-utils.js",
    "stremio-kai://assets/webmods/Metadata/Utils/fetch-utils.js",
    "stremio-kai://assets/webmods/Metadata/Utils/title-utils.js",
    "stremio-kai://assets/webmods/Metadata/Utils/id-conversion.js",
    "stremio-kai://assets/webmods/Metadata/Fetchers/title-search.js",
    "stremio-kai://assets/webmods/Metadata/Utils/id-lookup.js",
    "stremio-kai://assets/webmods/Metadata/Utils/preferences.js",
    "stremio-kai://assets/webmods/Metadata/Utils/route-detector.js",
    "stremio-kai://assets/webmods/Metadata/Utils/anime-detection.js",
    "stremio-kai://assets/webmods/Metadata/Services/rate-limiter.js",
    "stremio-kai://assets/webmods/Metadata/Fetchers/tmdb-fetcher.js",
    "stremio-kai://assets/webmods/Metadata/Fetchers/mdblist-fetcher.js",
    "stremio-kai://assets/webmods/Metadata/Fetchers/metadata-fetcher.js",
    "stremio-kai://assets/webmods/Metadata/Services/api-keys.js",
    "stremio-kai://assets/webmods/Metadata/Services/metadata-storage.js",
    "stremio-kai://assets/webmods/Metadata/Services/dom-processor.js",
    "stremio-kai://assets/webmods/UI/hover-popup.js",
    "stremio-kai://assets/webmods/Metadata/Services/metadata-service.js",
    "stremio-kai://assets/webmods/UI/donation-manager.js",
    "stremio-kai://assets/webmods/Metadata/main.js",
    "stremio-kai://assets/webmods/UI/details-enhancer.js",
    "stremio-kai://assets/webmods/UI/seekbar-hover-time.js",
    "stremio-kai://assets/webmods/UI/update-notification.js",
    "stremio-kai://assets/webmods/UI/welcome-wizard.js",
    "stremio-kai://assets/webmods/UI/Hero%20Banner/modules/config.js",
    "stremio-kai://assets/webmods/UI/Hero%20Banner/modules/state.js",
    "stremio-kai://assets/webmods/UI/Hero%20Banner/modules/cache.js",
    "stremio-kai://assets/webmods/UI/Hero%20Banner/modules/catalog-service.js",
    "stremio-kai://assets/webmods/UI/Hero%20Banner/modules/ui.js",
    "stremio-kai://assets/webmods/UI/Hero%20Banner/modules/main.js",
    "stremio-kai://assets/webmods/UI/Hero%20Banner/bootstrapper.js",
    "stremio-kai://assets/webmods/Metadata/Services/mpv-bridge.js",
    "stremio-kai://assets/webmods/Metadata/bootstrapper.js",
};

const std::array<const char*, 6> kRewritePrefixes = {
    "https://stremio.zarg.me/webmods/",
    "http://stremio.zarg.me/webmods/",
    "https://web.stremio.com/webmods/",
    "http://web.stremio.com/webmods/",
    "https://zaarrg.github.io/stremio-web-shell-fixes/webmods/",
    "http://zaarrg.github.io/stremio-web-shell-fixes/webmods/",
};

const std::array<const char*, 2> kBridgeRewritePrefixes = {
    "http://127.0.0.1:11470/",
    "http://localhost:11470/",
};

const std::unordered_map<std::string, std::string> kAssetAliases = {
    {"webmods/Theme/settings-ui.css", "webmods/Theme/Settings.css"},
    {"webmods/UI/seekbar-hover-time.plugin.css", "webmods/UI/seekbar-hover-time.css"},
};

bool StartsWith(const std::string& value, std::string_view prefix) {
  return value.size() >= prefix.size() &&
         value.compare(0, prefix.size(), prefix) == 0;
}

std::string PercentDecode(std::string_view value) {
  std::string decoded;
  decoded.reserve(value.size());
  for (size_t i = 0; i < value.size(); ++i) {
    if (value[i] == '%' && i + 2 < value.size() &&
        std::isxdigit(static_cast<unsigned char>(value[i + 1])) &&
        std::isxdigit(static_cast<unsigned char>(value[i + 2]))) {
      const std::string hex(value.substr(i + 1, 2));
      decoded.push_back(static_cast<char>(std::stoi(hex, nullptr, 16)));
      i += 2;
      continue;
    }
    decoded.push_back(value[i] == '+' ? ' ' : value[i]);
  }
  return decoded;
}

std::string JoinQuoted(const std::vector<std::string>& values) {
  std::ostringstream out;
  bool first = true;
  for (const auto& value : values) {
    if (!first) {
      out << ", ";
    }
    first = false;
    out << '"' << value << '"';
  }
  return out.str();
}

std::string NormalizeRelativePath(const std::string& request_path) {
  std::string path = request_path;
  if (StartsWith(path, kKaiSchemePrefix)) {
    path = path.substr(kKaiSchemePrefix.size());
  } else if (StartsWith(path, kKaiBridgePrefix)) {
    return {};
  }

  while (!path.empty() && path.front() == '/') {
    path.erase(path.begin());
  }
  if (StartsWith(path, "assets/")) {
    path = path.substr(7);
  }
  path = PercentDecode(path);

  if (path.empty()) {
    return {};
  }

  const std::filesystem::path normalized = std::filesystem::path(path).lexically_normal();
  if (normalized.empty() || normalized.is_absolute()) {
    return {};
  }

  const std::string generic = normalized.generic_string();
  if (generic == "." || StartsWith(generic, "../") || generic.find("/../") != std::string::npos) {
    return {};
  }

  const auto alias = kAssetAliases.find(generic);
  return alias == kAssetAliases.end() ? generic : alias->second;
}

}  // namespace

KaiWebModsManifestData KaiWebModsManifest() {
  KaiWebModsManifestData manifest;
  manifest.style_urls.assign(kStyleUrls.begin(), kStyleUrls.end());
  manifest.script_urls.assign(kScriptUrls.begin(), kScriptUrls.end());
  return manifest;
}

std::string KaiBridgeBootstrapScript() {
  std::ostringstream out;
  out << R"JS((() => {
  if (window.__stremioKaiBridge?.installed) {
    return;
  }

  if (!window.location.hash && window.location.pathname === "/") {
    window.location.hash = "#/";
  }

  const objectListeners = new Set();
  const legacyListeners = new Set();
  const bridgePrefixes = [
    "http://127.0.0.1:11470/",
    "http://localhost:11470/",
  ];

  const normalizeArgs = (args) => {
    if (Array.isArray(args)) {
      return args;
    }
    if (args == null) {
      return [];
    }
    return [args];
  };

  const normalizePayload = (raw) => {
    let parsed = raw;
    if (typeof parsed === "string") {
      try {
        parsed = JSON.parse(parsed);
      } catch (_) {
        return { event: "__raw_message__", args: [raw] };
      }
    }

    if (!parsed || typeof parsed !== "object") {
      return { event: "__unsupported_message__", args: [parsed] };
    }

    if (typeof parsed.event === "string") {
      return { event: parsed.event, args: normalizeArgs(parsed.args) };
    }

    if (
      parsed.type === 6 &&
      (parsed.method === "handleInboundJSON" || parsed.method === "onEvent") &&
      Array.isArray(parsed.args) &&
      typeof parsed.args[0] === "string"
    ) {
      const event = parsed.args[0];
      const payload = parsed.args.length > 1 ? parsed.args[1] : [];
      return { event, args: normalizeArgs(payload) };
    }

    if (parsed.type === 3) {
      return { event: "__transport_init__", args: [] };
    }

    return { event: "__unsupported_message__", args: [parsed] };
  };

  const sendNativeEvent = (event, args = []) => {
    window.webkit.messageHandlers.stremioBridge.postMessage({
      event,
      args: normalizeArgs(args),
    });
  };

  const rewriteBridgeUrl = (url) => {
    if (typeof url !== "string") {
      return url;
    }
    for (const prefix of bridgePrefixes) {
      if (url.startsWith(prefix)) {
        return `stremio-kai://bridge/${url.slice(prefix.length)}`;
      }
    }
    return url;
  };

  const rewriteRequestInput = (input) => {
    if (typeof input === "string") {
      return rewriteBridgeUrl(input);
    }
    if (typeof URL !== "undefined" && input instanceof URL) {
      return rewriteBridgeUrl(input.toString());
    }
    return input;
  };

  const cloneRequestForBridge = async (input) => {
    if (typeof Request !== "undefined" && input instanceof Request) {
      const rewrittenUrl = rewriteBridgeUrl(input.url);
      if (rewrittenUrl === input.url) {
        return input;
      }

      const init = {
        method: input.method,
        headers: new Headers(input.headers),
        cache: input.cache,
        credentials: input.credentials,
        integrity: input.integrity,
        keepalive: input.keepalive,
        mode: input.mode,
        redirect: input.redirect,
        referrer: input.referrer,
        referrerPolicy: input.referrerPolicy,
        signal: input.signal,
      };
      if ("duplex" in input && input.duplex != null) {
        init.duplex = input.duplex;
      }

      if (input.method !== "GET" && input.method !== "HEAD") {
        const bodyBuffer = await input.arrayBuffer();
        if (bodyBuffer.byteLength > 0) {
          init.body = bodyBuffer;
        }
      }

      return new Request(rewrittenUrl, init);
    }
    return input;
  };

  if (typeof window.fetch === "function") {
    const nativeFetch = window.fetch.bind(window);
    window.fetch = async (input, init) =>
      nativeFetch(await cloneRequestForBridge(rewriteRequestInput(input)), init);
  }

  if (typeof window.XMLHttpRequest?.prototype?.open === "function") {
    const nativeOpen = window.XMLHttpRequest.prototype.open;
    window.XMLHttpRequest.prototype.open = function(method, url, ...rest) {
      return nativeOpen.call(this, method, rewriteBridgeUrl(url), ...rest);
    };
  }

  if (
    typeof window.Worker === "function" &&
    typeof Blob === "function" &&
    typeof URL !== "undefined" &&
    typeof URL.createObjectURL === "function"
  ) {
    const NativeWorker = window.Worker;
    const patchWorkerSource = (source, originalUrl) => {
      const quotedUrl = JSON.stringify(originalUrl);
      let patched = source.replace(
        'n.g.importScripts&&(e=n.g.location+"");',
        `n.g.importScripts&&(e=${quotedUrl});`,
      );
      patched = patched.replace(
        "self.document={baseURI:self.location.href}",
        `self.document={baseURI:${quotedUrl}}`,
      );

      return `(() => {
  const nativePostMessage = self.postMessage.bind(self);
  const forward = (level, args) => {
    try {
      nativePostMessage({
        __stremioKaiWorkerConsole: true,
        level,
        args: Array.from(args, (value) => {
          if (typeof value === "string") {
            return value;
          }
          try {
            return JSON.stringify(value);
          } catch (_) {
            return String(value);
          }
        }),
      });
    } catch (_) {}
  };
  const nativeConsoleError = console.error.bind(console);
  console.error = (...args) => {
    nativeConsoleError(...args);
    forward("error", args);
  };
  self.addEventListener("error", (event) => {
    forward("error", [event.message, event.filename, event.lineno]);
  });
  self.addEventListener("unhandledrejection", (event) => {
    forward("error", ["unhandledrejection", event.reason]);
  });
  const bridgePrefixes = ["http://127.0.0.1:11470/", "http://localhost:11470/"];
  const rewriteBridgeUrl = (url) => {
    if (typeof url !== "string") {
      return url;
    }
    for (const prefix of bridgePrefixes) {
      if (url.startsWith(prefix)) {
        return \`stremio-kai://bridge/\${url.slice(prefix.length)}\`;
      }
    }
    return url;
  };
  if (typeof self.fetch === "function") {
    const nativeFetch = self.fetch.bind(self);
    const cloneRequestForBridge = async (input) => {
      if (typeof Request !== "undefined" && input instanceof Request) {
        const rewrittenUrl = rewriteBridgeUrl(input.url);
        if (rewrittenUrl === input.url) {
          return input;
        }

        const init = {
          method: input.method,
          headers: new Headers(input.headers),
          cache: input.cache,
          credentials: input.credentials,
          integrity: input.integrity,
          keepalive: input.keepalive,
          mode: input.mode,
          redirect: input.redirect,
          referrer: input.referrer,
          referrerPolicy: input.referrerPolicy,
          signal: input.signal,
        };
        if ("duplex" in input && input.duplex != null) {
          init.duplex = input.duplex;
        }

        if (input.method !== "GET" && input.method !== "HEAD") {
          const bodyBuffer = await input.arrayBuffer();
          if (bodyBuffer.byteLength > 0) {
            init.body = bodyBuffer;
          }
        }

        return new Request(rewrittenUrl, init);
      }
      return input;
    };
    self.fetch = async (input, init) => {
      if (typeof URL !== "undefined" && input instanceof URL) {
        return nativeFetch(rewriteBridgeUrl(input.toString()), init);
      }
      return nativeFetch(
        await cloneRequestForBridge(rewriteBridgeUrl(input)),
        init,
      );
    };
  }
  if (typeof self.XMLHttpRequest?.prototype?.open === "function") {
    const nativeOpen = self.XMLHttpRequest.prototype.open;
    self.XMLHttpRequest.prototype.open = function(method, url, ...rest) {
      return nativeOpen.call(this, method, rewriteBridgeUrl(url), ...rest);
    };
  }
})();
${patched}`;
    };

    window.Worker = class extends NativeWorker {
      constructor(scriptURL, options) {
        let targetUrl = scriptURL;
        let blobUrl = null;
        let originalUrl = String(scriptURL);
        if (typeof URL !== "undefined") {
          try {
            originalUrl =
              scriptURL instanceof URL
                ? scriptURL.toString()
                : new URL(String(scriptURL), document.baseURI).toString();
          } catch (_) {
            originalUrl = String(scriptURL);
          }
        }

        if (originalUrl.includes("/scripts/worker.js")) {
          try {
            const request = new XMLHttpRequest();
            request.open("GET", originalUrl, false);
            request.send();
            if (request.status >= 200 && request.status < 400 && request.responseText) {
              const patchedSource = patchWorkerSource(request.responseText, originalUrl);
              blobUrl = URL.createObjectURL(
                new Blob([patchedSource], { type: "application/javascript" }),
              );
              targetUrl = blobUrl;
            }
          } catch (error) {
            console.error("[KaiBridge] Failed to patch worker bootstrap", error);
          }
        }

        super(targetUrl, options);
        this.__stremioKaiWorkerBlobUrl = blobUrl;
        this.addEventListener("message", (event) => {
          const payload = event.data;
          if (!payload || payload.__stremioKaiWorkerConsole !== true) {
            return;
          }
          const args = Array.isArray(payload.args) ? payload.args : [];
          if (payload.level === "warn") {
            console.warn("[KaiBridge][Worker]", ...args);
          } else {
            console.error("[KaiBridge][Worker]", ...args);
          }
        });
      }

      terminate() {
        try {
          return super.terminate();
        } finally {
          if (this.__stremioKaiWorkerBlobUrl) {
            URL.revokeObjectURL(this.__stremioKaiWorkerBlobUrl);
            this.__stremioKaiWorkerBlobUrl = null;
          }
        }
      }
    };
  }

  const dispatchMessageToListeners = (targetListeners, payload) => {
    const event = { data: payload };
    targetListeners.forEach((listener) => {
      try {
        listener(event);
      } catch (error) {
        console.error("[KaiBridge] Listener error", error);
      }
    });
  };

  const dispatchNativeMessage = (message) => {
    const event = { data: message };
    dispatchMessageToListeners(objectListeners, message);
    if (message && typeof message.type === "string") {
      dispatchMessageToListeners(
        legacyListeners,
        JSON.stringify({
          type: 1,
          args: [message.type, message],
        }),
      );
    }
    if (typeof webview.onmessage === "function") {
      try {
        webview.onmessage(event);
      } catch (error) {
        console.error("[KaiBridge] onmessage error", error);
      }
    }
  };

  const postMessage = (raw) => {
    const payload = normalizePayload(raw);
    window.webkit.messageHandlers.stremioBridge.postMessage(payload);
  };

  const webview = {
    onmessage: null,
    postMessage,
    addEventListener(type, listener) {
      if (type === "message" && typeof listener === "function") {
        const listenerSource = Function.prototype.toString.call(listener);
        if (listenerSource.includes("JSON.parse")) {
          legacyListeners.add(listener);
        } else {
          objectListeners.add(listener);
        }
      }
    },
    removeEventListener(type, listener) {
      if (type === "message" && typeof listener === "function") {
        objectListeners.delete(listener);
        legacyListeners.delete(listener);
      }
    },
  };

  window.chrome = window.chrome || {};
  window.chrome.webview = webview;
  window.addEventListener("error", (event) => {
    console.error("[KaiBridge] window error", event.message, event.filename, event.lineno);
  });
  window.addEventListener("unhandledrejection", (event) => {
    console.error("[KaiBridge] unhandled rejection", event.reason);
  });
  window.__stremioKai = {
    assetBase: "stremio-kai://assets/",
    kaiVersion: ")JS"
      << kKaiVersion
      << R"JS(",
    shellVersion: ")JS"
      << kAppVersion
      << R"JS("
  };
  window.__stremioKaiBridge = {
    installed: true,
    dispatchNativeMessage,
  };
  window.__stremioKaiNativeDispatch = dispatchNativeMessage;

  const nativeWindowOpen =
    typeof window.open === "function" ? window.open.bind(window) : null;
  window.open = (url, target, features) => {
    if (typeof url === "string" && url.length > 0) {
      try {
        const resolvedUrl = new URL(url, window.location.href);
        if (["http:", "https:", "mailto:"].includes(resolvedUrl.protocol)) {
          sendNativeEvent("open-external", [resolvedUrl.toString()]);
          return null;
        }
      } catch (error) {
        console.error("[KaiBridge] window.open failed", error);
      }
    }
    return nativeWindowOpen ? nativeWindowOpen(url, target, features) : null;
  };

  document.addEventListener(
    "click",
    (event) => {
      const anchor = event.target?.closest?.("a[href]");
      if (!anchor) {
        return;
      }

      const href = anchor.getAttribute("href");
      if (!href || href.startsWith("#") || href.startsWith("javascript:")) {
        return;
      }

      try {
        const resolvedUrl = new URL(anchor.href, window.location.href);
        const shouldOpenExternally =
          anchor.target === "_blank" ||
          resolvedUrl.origin !== window.location.origin;
        if (
          shouldOpenExternally &&
          ["http:", "https:", "mailto:"].includes(resolvedUrl.protocol)
        ) {
          event.preventDefault();
          sendNativeEvent("open-external", [resolvedUrl.toString()]);
        }
      } catch (error) {
        console.error("[KaiBridge] anchor external navigation failed", error);
      }
    },
    true,
  );

  let initShellCommImpl =
    typeof window.initShellComm === "function" ? window.initShellComm : null;
  try {
    Object.defineProperty(window, "initShellComm", {
      configurable: false,
      enumerable: false,
      get() {
        return initShellCommImpl;
      },
      set(value) {
        initShellCommImpl = typeof value === "function" ? value : null;
      },
    });
  } catch (error) {
    console.error("[KaiBridge] Failed to install initShellComm shim", error);
  }

  const notifyShellComm = () => {
    if (typeof window.initShellComm === "function") {
      try {
        window.initShellComm();
      } catch (error) {
        console.error("[KaiBridge] initShellComm failed", error);
      }
      return true;
    }
    return false;
  };

  const shellCommTimer = window.setInterval(() => {
    if (window.qt) {
      window.clearInterval(shellCommTimer);
      return;
    }
    notifyShellComm();
  }, 50);
  window.addEventListener(
    "load",
    () => {
      notifyShellComm();
      if (window.qt) {
        window.clearInterval(shellCommTimer);
      }
    },
    { once: true },
  );
})();)JS";
  return out.str();
}

std::string KaiWebModsLoaderScript() {
  const auto manifest = KaiWebModsManifest();
  std::ostringstream out;
  out << "(() => {\n"
         "  const styles = ["
      << JoinQuoted(manifest.style_urls)
      << "];\n"
         "  const scripts = ["
      << JoinQuoted(manifest.script_urls)
      << R"JS(];

  const appendStyle = (href) => {
    if (document.querySelector(`link[data-kai-style="${href}"]`)) {
      return;
    }
    const link = document.createElement("link");
    link.rel = "stylesheet";
    link.href = href;
    link.dataset.kaiStyle = href;
    (document.head || document.documentElement).appendChild(link);
  };

  const appendScript = (src) =>
    new Promise((resolve, reject) => {
      if (document.querySelector(`script[data-kai-script="${src}"]`)) {
        resolve();
        return;
      }
      const script = document.createElement("script");
      script.src = src;
      script.async = false;
      script.dataset.kaiScript = src;
      script.onload = () => resolve();
      script.onerror = () => reject(new Error(`Failed to load ${src}`));
      (document.head || document.documentElement).appendChild(script);
    });

  const loadKaiAssets = () => {
    styles.forEach(appendStyle);
    let chain = Promise.resolve();
    scripts.forEach((src) => {
      chain = chain.then(() => appendScript(src));
    });
    chain.catch((error) => console.error("[KaiBridge] Failed to load Kai webmods", error));
  };

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", loadKaiAssets, { once: true });
  } else {
    loadKaiAssets();
  }
})();)JS";
  return out.str();
}

std::string RewriteKaiAssetRequestUri(const std::string& request_uri) {
  for (const auto* prefix : kBridgeRewritePrefixes) {
    if (StartsWith(request_uri, prefix)) {
      return std::string(kKaiBridgePrefix) +
             request_uri.substr(std::char_traits<char>::length(prefix));
    }
  }

  for (const auto* prefix : kRewritePrefixes) {
    if (StartsWith(request_uri, prefix)) {
      return std::string(kKaiSchemePrefix) + "webmods/" +
             request_uri.substr(std::char_traits<char>::length(prefix));
    }
  }
  return {};
}

std::string ResolveKaiAssetRelativePath(const std::string& request_path) {
  return NormalizeRelativePath(request_path);
}

std::string KaiAssetMimeType(const std::string& asset_path) {
  if (asset_path.ends_with(".css")) {
    return "text/css";
  }
  if (asset_path.ends_with(".js")) {
    return "application/javascript";
  }
  if (asset_path.ends_with(".json")) {
    return "application/json";
  }
  if (asset_path.ends_with(".svg")) {
    return "image/svg+xml";
  }
  if (asset_path.ends_with(".png")) {
    return "image/png";
  }
  if (asset_path.ends_with(".jpg") || asset_path.ends_with(".jpeg")) {
    return "image/jpeg";
  }
  return "application/octet-stream";
}

}  // namespace stremio
