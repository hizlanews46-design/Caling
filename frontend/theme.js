// Shared dynamic theme switcher for dsaialap web pages.
// Modes: "dark" (OLED true-black) <-> "light" (high-contrast white).
// Persists user choice under localStorage["dsaialap-docs-theme"] and respects
// prefers-color-scheme when no explicit preference is stored.
(function () {
  "use strict";

  var STORAGE_KEY = "dsaialap-docs-theme";
  var META_COLORS = {
    dark: "#000000",
    light: "#ffffff",
  };

  function getSavedTheme() {
    try {
      var saved = window.localStorage.getItem(STORAGE_KEY);
      if (saved === "light" || saved === "dark") return saved;
    } catch (_) {}
    return null;
  }

  function resolveInitialTheme() {
    var saved = getSavedTheme();
    if (saved) return saved;
    if (window.matchMedia && window.matchMedia("(prefers-color-scheme: light)").matches) {
      return "light";
    }
    return "dark";
  }

  function getTheme() {
    return document.documentElement.getAttribute("data-theme") === "light" ? "light" : "dark";
  }

  function syncUI(theme) {
    var isLight = theme === "light";
    var meta = document.querySelector('meta[name="theme-color"]');
    if (meta) {
      meta.setAttribute("content", isLight ? META_COLORS.light : META_COLORS.dark);
    }

    var buttons = document.querySelectorAll("[data-theme-toggle], #theme-toggle");
    for (var i = 0; i < buttons.length; i++) {
      var btn = buttons[i];
      btn.setAttribute(
        "aria-label",
        isLight ? "Switch to OLED dark mode" : "Switch to high contrast light mode"
      );
      btn.setAttribute("aria-pressed", isLight ? "true" : "false");
      btn.setAttribute(
        "title",
        isLight ? "Switch to OLED dark mode" : "Switch to high contrast light mode"
      );
      var label = btn.querySelector(".theme-label");
      if (label) {
        label.textContent = isLight ? "OLED Dark" : "High Contrast";
      }
    }
  }

  function applyTheme(theme, persist) {
    var normalized = theme === "light" ? "light" : "dark";
    document.documentElement.setAttribute("data-theme", normalized);
    if (persist) {
      try {
        window.localStorage.setItem(STORAGE_KEY, normalized);
      } catch (_) {}
    }
    syncUI(normalized);
    return normalized;
  }

  function toggleTheme() {
    return applyTheme(getTheme() === "light" ? "dark" : "light", true);
  }

  // Apply immediately when loaded.
  applyTheme(resolveInitialTheme(), false);

  function bindControls() {
    var buttons = document.querySelectorAll("[data-theme-toggle], #theme-toggle");
    for (var i = 0; i < buttons.length; i++) {
      var btn = buttons[i];
      if (btn.getAttribute("data-theme-bound") === "true") continue;
      btn.setAttribute("data-theme-bound", "true");
      btn.addEventListener("click", toggleTheme);
    }
    syncUI(getTheme());
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", bindControls);
  } else {
    bindControls();
  }

  // Track OS color-scheme changes when user hasn't explicitly chosen a mode.
  if (window.matchMedia) {
    var mq = window.matchMedia("(prefers-color-scheme: light)");
    var onSchemeChange = function (e) {
      if (getSavedTheme() !== null) return;
      applyTheme(e.matches ? "light" : "dark", false);
    };
    if (typeof mq.addEventListener === "function") {
      mq.addEventListener("change", onSchemeChange);
    } else if (typeof mq.addListener === "function") {
      mq.addListener(onSchemeChange);
    }
  }

  // Sync theme across open tabs.
  window.addEventListener("storage", function (e) {
    if (e.key === STORAGE_KEY && (e.newValue === "light" || e.newValue === "dark")) {
      applyTheme(e.newValue, false);
    }
  });

  window.dsaialapTheme = {
    get: getTheme,
    set: function (t) { return applyTheme(t, true); },
    toggle: toggleTheme,
    sync: function () { syncUI(getTheme()); },
  };
})();
