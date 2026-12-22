#!/usr/bin/env node
import fs from "node:fs";
import path from "node:path";

const root = process.cwd();
const themeFile = path.join(root, "mobile/lib/core/theme/dsaialap_theme_ext.dart");
const featuresDir = path.join(root, "mobile/lib/features");

function lum(hex) {
  const n = parseInt(hex.replace("#", ""), 16);
  const c = [(n >> 16) & 255, (n >> 8) & 255, n & 255].map((v) => {
    const s = v / 255;
    return s <= 0.03928 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4);
  });
  return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2];
}

function contrast(a, b) {
  const l1 = lum(a);
  const l2 = lum(b);
  return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05);
}

function parsePalette(src, name) {
  const re = new RegExp(`static const DsaialapThemeExt ${name} = DsaialapThemeExt\\(([\\s\\S]*?)\\);`);
  const match = src.match(re);
  if (!match) throw new Error(`Palette ${name} not found in dsaialap_theme_ext.dart`);
  const map = {};
  for (const line of match[1].matchAll(/(\w+):\s*Color\(0xFF([0-9A-Fa-f]{6})\)/g)) {
    map[line[1]] = `#${line[2].toUpperCase()}`;
  }
  return map;
}

function walkFiles(dir, ext) {
  const out = [];
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) out.push(...walkFiles(full, ext));
    else if (entry.name.endsWith(ext)) out.push(full);
  }
  return out;
}

const src = fs.readFileSync(themeFile, "utf8");
const palettes = {
  light: parsePalette(src, "light"),
  dark: parsePalette(src, "dark"),
};

let failures = 0;
const textTokens = [
  "textPrimary",
  "textSecondary",
  "primaryAccent",
  "success",
  "warn",
  "danger",
  "info",
  "mesh",
  "voip",
  "gsm",
];
const surfaces = ["canvas", "surface", "surfaceRaised"];

for (const [mode, t] of Object.entries(palettes)) {
  console.log(`\n=== ${mode.toUpperCase()} CONTRAST AUDIT ===`);
  for (const bg of surfaces) {
    for (const fg of textTokens) {
      const ratio = contrast(t[fg], t[bg]);
      const ok = ratio >= 4.5;
      if (!ok) failures += 1;
      console.log(`  ${ok ? "PASS" : "FAIL"}  ${fg} (${t[fg]}) on ${bg} (${t[bg]}) = ${ratio.toFixed(2)}:1 (min 4.5:1)`);
    }
    const borderRatio = contrast(t.borderStrong, t[bg]);
    const borderOk = borderRatio >= 3.0;
    if (!borderOk) failures += 1;
    console.log(`  ${borderOk ? "PASS" : "FAIL"}  borderStrong (${t.borderStrong}) on ${bg} (${t[bg]}) = ${borderRatio.toFixed(2)}:1 (min 3.0:1)`);
  }
  for (const [fg, bg] of [
    ["onPrimaryAccent", "primaryAccent"],
    ["onDanger", "danger"],
    ["onSuccess", "success"],
    ["onGsm", "gsm"],
    ["textPrimary", "bubbleMine"],
    ["textPrimary", "bubbleOther"],
    ["textSecondary", "bubbleMine"],
    ["textSecondary", "bubbleOther"],
  ]) {
    const ratio = contrast(t[fg], t[bg]);
    const ok = ratio >= 4.5;
    if (!ok) failures += 1;
    console.log(`  ${ok ? "PASS" : "FAIL"}  ${fg} (${t[fg]}) on ${bg} (${t[bg]}) = ${ratio.toFixed(2)}:1 (min 4.5:1)`);
  }
}

console.log("\n=== RAW COLOR / LEGACY APPTOKENS AUDIT (mobile/lib/features/) ===");
const dartFiles = walkFiles(featuresDir, ".dart");
const rawHits = [];
for (const file of dartFiles) {
  const rel = path.relative(root, file);
  const lines = fs.readFileSync(file, "utf8").split("\n");
  lines.forEach((line, idx) => {
    const trimmed = line.trim();
    if (trimmed.startsWith("//")) return;
    if (/Color\(0x[0-9A-Fa-f]+\)|AppTokens\./.test(line)) {
      rawHits.push(`${rel}:${idx + 1}: ${trimmed}`);
    }
  });
}

if (rawHits.length > 0) {
  failures += rawHits.length;
  console.log(`FAIL  Found ${rawHits.length} raw Color(0x...) / AppTokens.* hit(s):`);
  rawHits.forEach((h) => console.log(`  ${h}`));
} else {
  console.log(`PASS  0 raw Color(0x...) or AppTokens.* references across ${dartFiles.length} feature files.`);
}

console.log("\n=== ARB PARITY AUDIT ===");
const enArb = JSON.parse(fs.readFileSync(path.join(root, "mobile/lib/l10n/app_en.arb"), "utf8"));
const bnArb = JSON.parse(fs.readFileSync(path.join(root, "mobile/lib/l10n/app_bn.arb"), "utf8"));
const enKeys = Object.keys(enArb).filter((k) => !k.startsWith("@"));
const bnKeys = Object.keys(bnArb).filter((k) => !k.startsWith("@"));
const missingInBn = enKeys.filter((k) => !bnKeys.includes(k));
const missingInEn = bnKeys.filter((k) => !enKeys.includes(k));
if (missingInBn.length || missingInEn.length) {
  failures += missingInBn.length + missingInEn.length;
  console.log("FAIL  ARB mismatch", { missingInBn, missingInEn });
} else {
  console.log(`PASS  ARB parity verified: en=${enKeys.length}, bn=${bnKeys.length}`);
}

if (failures > 0) {
  console.error(`\nDESIGN TOKEN AUDIT FAILED (${failures} issue(s))`);
  process.exit(1);
}
console.log("\nDESIGN TOKEN AUDIT PASSED");
