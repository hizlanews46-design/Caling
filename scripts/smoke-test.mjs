#!/usr/bin/env node
// Production/local smoke test script for dsaialap.
// Usage: BASE_URL=https://your-host.example node scripts/smoke-test.mjs
// Defaults to http://127.0.0.1:3000.

const baseUrl = (process.env.BASE_URL || "http://127.0.0.1:3000").replace(/\/+$/, "");

const checks = [
  {
    name: "GET / returns 200 HTML with SEO metadata & JSON-LD",
    path: "/",
    expectStatus: 200,
    expectContentType: "text/html",
    expectBodyContains: ['property="og:title"', 'application/ld+json', '"SoftwareApplication"', '"FAQPage"'],
    expectHeaders: ["x-content-type-options", "referrer-policy", "permissions-policy", "content-security-policy"],
  },
  {
    name: "GET /developers returns 200 HTML with OG meta",
    path: "/developers",
    expectStatus: 200,
    expectContentType: "text/html",
    expectBodyContains: ['property="og:image"', 'id="operations"', 'id="mobile-drawer"'],
  },
  {
    name: "GET /b2b returns 200 HTML with canonical URL",
    path: "/b2b",
    expectStatus: 200,
    expectContentType: "text/html",
    expectBodyContains: ['rel="canonical"'],
  },
  {
    name: "GET /tokens.css returns 200 CSS",
    path: "/tokens.css",
    expectStatus: 200,
    expectContentType: "text/css",
    expectBodyContains: ["--accent:", "--font-sans:"],
  },
  {
    name: "GET /favicon.svg returns 200 SVG",
    path: "/favicon.svg",
    expectStatus: 200,
    expectContentType: "image/svg+xml",
  },
  {
    name: "GET /og-image.svg returns 200 SVG",
    path: "/og-image.svg",
    expectStatus: 200,
    expectContentType: "image/svg+xml",
  },
  {
    name: "GET /robots.txt returns 200 with Googlebot, AI bot rules & Sitemap",
    path: "/robots.txt",
    expectStatus: 200,
    expectBodyContains: ["Googlebot", "OAI-SearchBot", "PerplexityBot", "GPTBot", "Google-Extended", "Sitemap:"],
  },
  {
    name: "GET /sitemap.xml returns 200 XML",
    path: "/sitemap.xml",
    expectStatus: 200,
    expectBodyContains: ["<urlset", "<lastmod>"],
  },
  {
    name: "GET /llms.txt returns 200 Markdown index",
    path: "/llms.txt",
    expectStatus: 200,
    expectBodyContains: ["# dsaialap", "/developers", "/b2b"],
  },
  {
    name: "GET /.well-known/security.txt returns 200 RFC 9116 file",
    path: "/.well-known/security.txt",
    expectStatus: 200,
    expectBodyContains: ["Contact:", "Expires:"],
  },
  {
    name: "GET unknown route returns real 404 HTML",
    path: "/__nonexistent_launch_check__",
    expectStatus: 404,
    expectContentType: "text/html",
  },
  {
    name: "GET /health returns 200 ok:true",
    path: "/health",
    expectStatus: 200,
    expectJson: (data) => data && data.ok === true && data.cpaasEnabled === false && data.telecomEnabled === false,
  },
  {
    name: "GET /api/meta/limits returns 200 tiers",
    path: "/api/meta/limits",
    expectStatus: 200,
    expectJson: (data) => data && data.ok === true && data.data && data.data.tiers && typeof data.data.tiers.starter === "number",
  },
  {
    name: "Auth gate: GET /api/calls/history returns 401 without token",
    path: "/api/calls/history",
    expectStatus: 401,
  },
  {
    name: "TURN endpoint: GET /api/calls/ice-servers returns 401 without token",
    path: "/api/calls/ice-servers",
    expectStatus: 401,
  },
  {
    name: "Socket.io Engine.IO v4 handshake returns 200",
    path: "/socket.io/?EIO=4&transport=polling",
    expectStatus: 200,
    expectBodyContains: ['"sid"'],
  },
];

let failed = 0;

for (const check of checks) {
  const url = `${baseUrl}${check.path}`;
  try {
    const res = await fetch(url, { redirect: "follow" });
    const ct = res.headers.get("content-type") || "";
    const text = await res.text();
    const errors = [];

    if (res.status !== check.expectStatus) {
      errors.push(`expected status ${check.expectStatus}, got ${res.status}`);
    }
    if (check.expectContentType && !ct.toLowerCase().includes(check.expectContentType)) {
      errors.push(`expected content-type containing ${check.expectContentType}, got ${ct || "(empty)"}`);
    }
    if (check.expectHeaders) {
      for (const h of check.expectHeaders) {
        if (!res.headers.get(h)) errors.push(`missing header ${h}`);
      }
    }
    if (check.expectBodyContains) {
      for (const needle of check.expectBodyContains) {
        if (!text.includes(needle)) errors.push(`body missing ${needle}`);
      }
    }
    if (check.expectJson) {
      try {
        const parsed = JSON.parse(text);
        if (!check.expectJson(parsed)) errors.push("JSON predicate returned false");
      } catch (err) {
        errors.push(`invalid JSON: ${err.message}`);
      }
    }

    if (errors.length > 0) {
      failed += 1;
      console.error(`FAIL ${check.name} (${url}): ${errors.join("; ")}`);
    } else {
      console.log(`PASS ${check.name} (${res.status})`);
    }
  } catch (err) {
    failed += 1;
    console.error(`FAIL ${check.name} (${url}): ${err.message}`);
  }
}

if (failed > 0) {
  console.error(`\nSMOKE TEST FAILED (${failed}/${checks.length}) against ${baseUrl}`);
  process.exit(1);
}
console.log(`\nSMOKE TEST PASSED (${checks.length}/${checks.length}) against ${baseUrl}`);
