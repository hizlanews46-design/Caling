#!/usr/bin/env node
// Playwright + axe-core verification script for /developers.
// Viewports: 360, 768, 1280px in both light and dark modes.
// Run in CI via .github/workflows/web-ux-verify.yml against http://127.0.0.1:3000.

import fs from "node:fs";
import path from "node:path";
import { chromium } from "playwright";
import AxeBuilder from "@axe-core/playwright";

const baseUrl = process.env.UX_BASE_URL || "http://127.0.0.1:3000";
const outDir = path.join(process.cwd(), "artifacts/web-ux");
fs.mkdirSync(outDir, { recursive: true });

const viewports = [
  { name: "mobile-360", width: 360, height: 780 },
  { name: "tablet-768", width: 768, height: 1024 },
  { name: "desktop-1280", width: 1280, height: 800 },
];

const themes = ["dark", "light"];
let violations = 0;

const browser = await chromium.launch();
try {
  for (const theme of themes) {
    for (const vp of viewports) {
      const context = await browser.newContext({
        viewport: { width: vp.width, height: vp.height },
        colorScheme: theme,
      });
      const page = await context.newPage();
      await page.goto(`${baseUrl}/developers`, { waitUntil: "networkidle" });
      await page.evaluate((t) => {
        document.documentElement.setAttribute("data-theme", t);
      }, theme);

      const overflow = await page.evaluate(
        () => document.documentElement.scrollWidth > window.innerWidth + 1,
      );
      if (overflow) {
        console.error(`FAIL horizontal overflow on ${vp.name} (${theme})`);
        violations += 1;
      }

      // Check mobile/tablet header rules: at <=768px only logo, menu button, and theme toggle are visible.
      if (vp.width <= 768) {
        const headerCheck = await page.evaluate(() => {
          const isVisible = (sel) => {
            const el = document.querySelector(sel);
            if (!el) return false;
            const style = window.getComputedStyle(el);
            return style.display !== "none" && style.visibility !== "hidden" && el.getBoundingClientRect().width > 0;
          };
          const menuRect = document.getElementById("menu-toggle")?.getBoundingClientRect();
          const themeRect = document.getElementById("theme-toggle")?.getBoundingClientRect();
          return {
            navHidden: !isVisible(".desktop-nav"),
            statusHidden: !isVisible("#api-status"),
            menuVisible: isVisible("#menu-toggle"),
            themeVisible: isVisible("#theme-toggle"),
            menuTargetOk: Boolean(menuRect && menuRect.width >= 48 && menuRect.height >= 48),
            themeTargetOk: Boolean(themeRect && themeRect.width >= 48 && themeRect.height >= 48),
            stickyTocVisible: isVisible(".mobile-toc-bar"),
          };
        });
        for (const [k, ok] of Object.entries(headerCheck)) {
          if (!ok) {
            console.error(`FAIL ${vp.name} (${theme}) header check: ${k}`);
            violations += 1;
          }
        }
      }

      // Check public hero & status badge do not expose memory / free-tier sleep / Zero-Paid-Keys copy.
      const leakCheck = await page.evaluate(() => {
        const hero = document.querySelector(".hero")?.textContent || "";
        const status = document.querySelector("#status")?.textContent || "";
        const pill = document.querySelector("#api-status-text")?.textContent || "";
        const combined = `${hero} ${status} ${pill}`;
        const forbidden = /\b(512\s*MB|RSS|Zero-Paid-Keys|free-tier sleep)\b/i;
        return forbidden.test(combined);
      });
      if (leakCheck) {
        console.error(`FAIL public hero/status leaked operator terms on ${vp.name} (${theme})`);
        violations += 1;
      }

      const axe = await new AxeBuilder({ page })
        .withTags(["wcag2a", "wcag2aa"])
        .analyze();
      const serious = axe.violations.filter(
        (v) => v.impact === "critical" || v.impact === "serious",
      );
      if (serious.length > 0) {
        violations += serious.length;
        console.error(`FAIL axe on ${vp.name} (${theme}): ${serious.length} serious/critical issue(s):`);
        for (const s of serious) console.error(`  - ${s.id}: ${s.help}`);
      } else {
        console.log(`PASS axe on ${vp.name} (${theme}): 0 critical/serious violations`);
      }

      const shotPath = path.join(outDir, `developers-${vp.name}-${theme}.png`);
      await page.screenshot({ path: shotPath, fullPage: true });
      console.log(`Captured ${shotPath}`);

      if (vp.width === 360) {
        // Test slide-in drawer open/close with Escape key.
        await page.click("#menu-toggle");
        const openAfterClick = await page.locator("#mobile-drawer").evaluate((el) => !el.hidden && el.classList.contains("open"));
        if (!openAfterClick) {
          console.error(`FAIL mobile drawer did not open on ${vp.name} (${theme})`);
          violations += 1;
        } else {
          await page.keyboard.press("Escape");
          const closedAfterEsc = await page.locator("#mobile-drawer").evaluate((el) => !el.classList.contains("open"));
          if (!closedAfterEsc) {
            console.error(`FAIL mobile drawer did not close on Escape (${theme})`);
            violations += 1;
          }
        }
      }

      if (vp.width === 1280) {
        const rightTocVisible = await page.locator(".sidebar-right").isVisible();
        if (!rightTocVisible) {
          console.error(`FAIL desktop right-hand TOC not visible (${theme})`);
          violations += 1;
        }

        // Verify search dialog opens via keyboard shortcut.
        await page.keyboard.press("Control+k");
        const isOpen = await page.locator("#search-dialog").evaluate((el) => el.open);
        if (!isOpen) {
          console.error(`FAIL search dialog did not open with Ctrl+K (${theme})`);
          violations += 1;
        } else {
          await page.keyboard.press("Escape");
        }
      }

      await context.close();
    }
  }
} finally {
  await browser.close();
}

if (violations > 0) {
  console.error(`WEB UX VERIFY FAILED (${violations} issue(s))`);
  process.exit(1);
}
console.log("WEB UX VERIFY PASSED");
