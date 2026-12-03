#!/usr/bin/env node
/**
 * AltVerse Bilingual System (EN Default / ID Switch) Compliance Guard
 *
 * Usage:
 *   node scripts/check-i18n-compliance.mjs           # Validates docs + any present i18n dictionaries
 *   node scripts/check-i18n-compliance.mjs --strict  # Requires all Web, Flutter, and Go l10n artifacts to exist
 */

import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const ROOT_DIR = path.resolve(__dirname, "..");

const args = new Set(process.argv.slice(2));
const STRICT_MODE = args.has("--strict");

const EM_DASH = String.fromCharCode(0x2014);
const EMOJI_REGEX =
  /[\u{1F300}-\u{1FAFF}\u{1F1E6}-\u{1F1FF}\u{2600}-\u{27BF}\u{1F900}-\u{1F9FF}]/u;

const errors = [];
const warnings = [];
const checks = [];

function relPath(absPath) {
  return path.relative(ROOT_DIR, absPath).replace(/\\/g, "/");
}

function recordPass(label, detail = "") {
  checks.push({ status: "PASS", label, detail });
}

function recordPending(label, detail = "") {
  checks.push({ status: "PENDING", label, detail });
  if (STRICT_MODE) {
    errors.push(`[STRICT] Missing required artifact: ${label} (${detail})`);
  } else {
    warnings.push(`Pending artifact: ${label} (${detail})`);
  }
}

function recordFail(label, detail = "") {
  checks.push({ status: "FAIL", label, detail });
  errors.push(`${label}: ${detail}`);
}

function findLineNumbersWithChar(content, targetChar) {
  const lines = content.split(/\r?\n/);
  const hitLines = [];
  for (let i = 0; i < lines.length; i++) {
    if (lines[i].includes(targetChar)) {
      hitLines.push(i + 1);
    }
  }
  return hitLines;
}

function findLineNumbersWithRegex(content, regex) {
  const lines = content.split(/\r?\n/);
  const hitLines = [];
  for (let i = 0; i < lines.length; i++) {
    if (regex.test(lines[i])) {
      hitLines.push(i + 1);
    }
  }
  return hitLines;
}

function checkNoEmDash(absPath, content) {
  const rPath = relPath(absPath);
  const hitLines = findLineNumbersWithChar(content, EM_DASH);
  if (hitLines.length > 0) {
    recordFail(
      `Zero Em-Dash (${rPath})`,
      `Found U+2014 em-dash on line(s): ${hitLines.slice(0, 10).join(", ")}`
    );
    return false;
  }
  recordPass(`Zero Em-Dash (${rPath})`, "0 occurrences of U+2014");
  return true;
}

function checkNoEmoji(absPath, content) {
  const rPath = relPath(absPath);
  const hitLines = findLineNumbersWithRegex(content, EMOJI_REGEX);
  if (hitLines.length > 0) {
    recordFail(
      `Zero Emoji (${rPath})`,
      `Found emoji character(s) on line(s): ${hitLines.slice(0, 10).join(", ")}`
    );
    return false;
  }
  recordPass(`Zero Emoji (${rPath})`, "0 emojis");
  return true;
}

// ---------------------------------------------------------------------------
// 1. Documentation & Governance Rule Checks
// ---------------------------------------------------------------------------
function checkGovernanceDocs() {
  const standardPath = path.join(ROOT_DIR, "docs", "I18N_LANGUAGE_STANDARD.md");
  const claudePath = path.join(ROOT_DIR, "CLAUDE.md");
  const docsReadmePath = path.join(ROOT_DIR, "docs", "README.md");
  const selfScriptPath = path.join(
    ROOT_DIR,
    "scripts",
    "check-i18n-compliance.mjs"
  );

  if (fs.existsSync(selfScriptPath)) {
    const selfContent = fs.readFileSync(selfScriptPath, "utf8");
    checkNoEmDash(selfScriptPath, selfContent);
    checkNoEmoji(selfScriptPath, selfContent);
  }

  if (!fs.existsSync(standardPath)) {
    recordFail(
      "docs/I18N_LANGUAGE_STANDARD.md",
      "File does not exist"
    );
  } else {
    const content = fs.readFileSync(standardPath, "utf8");
    checkNoEmDash(standardPath, content);
    checkNoEmoji(standardPath, content);

    const requiredMarkers = [
      "Default Language",
      "Switchable Language",
      "web_admin/",
      "AltVerse",
      "Author Studio",
      "web_app/lib/i18n/",
      "frontend/lib/core/l10n/",
      "backend_golang/pkg/l10n/catalog.go",
      "Definition of Done",
    ];
    const missing = requiredMarkers.filter((m) => !content.includes(m));
    if (missing.length > 0) {
      recordFail(
        "Standard Coverage (docs/I18N_LANGUAGE_STANDARD.md)",
        `Missing required sections/terms: ${missing.join(", ")}`
      );
    } else {
      recordPass(
        "Standard Coverage (docs/I18N_LANGUAGE_STANDARD.md)",
        "All mandatory sections, glossary terms, and DoD items present"
      );
    }
  }

  if (!fs.existsSync(claudePath)) {
    recordFail("CLAUDE.md", "File does not exist");
  } else {
    const content = fs.readFileSync(claudePath, "utf8");
    checkNoEmDash(claudePath, content);
    checkNoEmoji(claudePath, content);

    const requiredClaudeMarkers = [
      "MANDATORY BILINGUAL SYSTEM RULE",
      "docs/I18N_LANGUAGE_STANDARD.md",
      "scripts/check-i18n-compliance.mjs",
    ];
    const missing = requiredClaudeMarkers.filter((m) => !content.includes(m));
    if (missing.length > 0) {
      recordFail(
        "Workspace Mandate (CLAUDE.md)",
        `Missing required mandate references: ${missing.join(", ")}`
      );
    } else {
      recordPass(
        "Workspace Mandate (CLAUDE.md)",
        "Bilingual EN-default / ID-switch mandate and compliance script registered"
      );
    }
  }

  if (!fs.existsSync(docsReadmePath)) {
    recordFail("docs/README.md", "File does not exist");
  } else {
    const content = fs.readFileSync(docsReadmePath, "utf8");
    checkNoEmDash(docsReadmePath, content);
    checkNoEmoji(docsReadmePath, content);

    if (!content.includes("I18N_LANGUAGE_STANDARD.md")) {
      recordFail(
        "Docs Index (docs/README.md)",
        "Missing link to I18N_LANGUAGE_STANDARD.md"
      );
    } else {
      recordPass(
        "Docs Index (docs/README.md)",
        "I18N_LANGUAGE_STANDARD.md indexed in active documentation table"
      );
    }
  }
}

// ---------------------------------------------------------------------------
// 2. Next.js Web i18n Dictionary Checks (web_app/lib/i18n/)
// ---------------------------------------------------------------------------
function stripComments(source) {
  return source
    .replace(/\/\*[\s\S]*?\*\//g, "")
    .replace(/\/\/.*$/gm, "");
}

function collectObjectLeafPaths(obj, prefix = "", out = new Map()) {
  if (obj === null || obj === undefined) {
    return out;
  }
  if (typeof obj === "function") {
    out.set(prefix, "function");
    return out;
  }
  if (typeof obj !== "object") {
    out.set(prefix, typeof obj);
    return out;
  }
  if (Array.isArray(obj)) {
    out.set(prefix, `array[${obj.length}]`);
    obj.forEach((item, idx) => {
      if (item && typeof item === "object") {
        collectObjectLeafPaths(item, `${prefix}[${idx}]`, out);
      }
    });
    return out;
  }
  const keys = Object.keys(obj);
  if (keys.length === 0 && prefix) {
    out.set(prefix, "empty_object");
  }
  for (const key of keys) {
    const nextPath = prefix ? `${prefix}.${key}` : key;
    const val = obj[key];
    if (val !== null && typeof val === "object" && !Array.isArray(val)) {
      collectObjectLeafPaths(val, nextPath, out);
    } else if (Array.isArray(val)) {
      out.set(nextPath, `array[${val.length}]`);
    } else {
      out.set(nextPath, typeof val);
    }
  }
  return out;
}

function loadTsModuleWithTypeScript(entryPath) {
  const webAppPkg = path.join(ROOT_DIR, "web_app", "package.json");
  if (!fs.existsSync(webAppPkg)) return null;

  let ts;
  try {
    const req = createRequire(webAppPkg);
    ts = req("typescript");
  } catch {
    return null;
  }

  const cache = new Map();

  function resolveTsFile(baseDir, specifier) {
    let candidateBase;
    if (specifier.startsWith("@/")) {
      candidateBase = path.join(ROOT_DIR, "web_app", specifier.slice(2));
    } else if (specifier.startsWith(".")) {
      candidateBase = path.resolve(baseDir, specifier);
    } else {
      return null;
    }

    const candidates = [
      candidateBase,
      `${candidateBase}.ts`,
      `${candidateBase}.tsx`,
      path.join(candidateBase, "index.ts"),
    ];
    for (const c of candidates) {
      if (fs.existsSync(c) && fs.statSync(c).isFile()) {
        return c;
      }
    }
    return null;
  }

  function execFile(filePath) {
    const normalized = path.normalize(filePath);
    if (cache.has(normalized)) {
      return cache.get(normalized).exports;
    }
    const source = fs.readFileSync(normalized, "utf8");
    const transpiled = ts.transpileModule(source, {
      compilerOptions: {
        module: ts.ModuleKind.CommonJS,
        target: ts.ScriptTarget.ES2022,
        esModuleInterop: true,
      },
      fileName: normalized,
    });

    const moduleObj = { exports: {} };
    cache.set(normalized, moduleObj);

    const customRequire = (specifier) => {
      const resolved = resolveTsFile(path.dirname(normalized), specifier);
      if (resolved) {
        return execFile(resolved);
      }
      throw new Error(`Cannot resolve import "${specifier}" from ${normalized}`);
    };

    const wrapper = vm.runInNewContext(
      `(function(exports, require, module, __filename, __dirname) { ${transpiled.outputText}\n})`,
      { console }
    );
    wrapper(
      moduleObj.exports,
      customRequire,
      moduleObj,
      normalized,
      path.dirname(normalized)
    );
    return moduleObj.exports;
  }

  return execFile(entryPath);
}

function extractKeysFallbackFromTsSource(source) {
  const cleaned = stripComments(source);
  const paths = new Map();
  const stack = [];
  const lines = cleaned.split(/\r?\n/);

  for (const rawLine of lines) {
    const line = rawLine.trim();
    if (!line || line.startsWith("import ") || line.startsWith("export type ") || line.startsWith("type ")) {
      continue;
    }

    const objStartMatch = line.match(
      /^(?:export\s+const\s+\w+(?:\s*:\s*[\w<>]+)?\s*=\s*|\s*(['"]?[a-zA-Z0-9_]+['"]?)\s*:\s*)\{/
    );
    if (objStartMatch) {
      const keyName = objStartMatch[1]
        ? objStartMatch[1].replace(/^['"]|['"]$/g, "")
        : null;
      if (keyName) {
        stack.push(keyName);
      }
      const openCount = (line.match(/\{/g) || []).length;
      const closeCount = (line.match(/\}/g) || []).length;
      const net = openCount - closeCount;
      if (net <= 0 && keyName) {
        stack.pop();
      }
      continue;
    }

    const propMatch = line.match(/^(['"]?[a-zA-Z0-9_]+['"]?)\s*:\s*(.+)$/);
    if (propMatch && !line.startsWith("return ")) {
      const propName = propMatch[1].replace(/^['"]|['"]$/g, "");
      const fullPath = [...stack, propName].join(".");
      paths.set(fullPath, "property");
    }

    const closeBraces = (line.match(/\}/g) || []).length;
    const openBraces = (line.match(/\{/g) || []).length;
    if (closeBraces > openBraces) {
      const diff = closeBraces - openBraces;
      for (let i = 0; i < diff && stack.length > 0; i++) {
        stack.pop();
      }
    }
  }

  return paths;
}

function extractDictionaryMap(tsFilePath) {
  try {
    const exported = loadTsModuleWithTypeScript(tsFilePath);
    if (exported && typeof exported === "object") {
      const rootObj =
        exported.en ||
        exported.id ||
        exported.default ||
        Object.values(exported).find(
          (v) => v && typeof v === "object" && !Array.isArray(v)
        );
      if (rootObj && typeof rootObj === "object") {
        return collectObjectLeafPaths(rootObj);
      }
    }
  } catch {
    // Fall back to static key extraction if runtime evaluation fails
  }
  const source = fs.readFileSync(tsFilePath, "utf8");
  return extractKeysFallbackFromTsSource(source);
}

function checkWebI18n() {
  const i18nDir = path.join(ROOT_DIR, "web_app", "lib", "i18n");
  const enPath = path.join(i18nDir, "en.ts");
  const idPath = path.join(i18nDir, "id.ts");

  if (!fs.existsSync(enPath) || !fs.existsSync(idPath)) {
    recordPending(
      "Web i18n Dictionaries (web_app/lib/i18n/en.ts & id.ts)",
      "Waiting for web_app/lib/i18n/en.ts and id.ts to be created"
    );
    return;
  }

  // Check all .ts files in web_app/lib/i18n for zero em-dashes
  const i18nFiles = fs
    .readdirSync(i18nDir)
    .filter((f) => f.endsWith(".ts") || f.endsWith(".tsx"))
    .map((f) => path.join(i18nDir, f));

  for (const file of i18nFiles) {
    const content = fs.readFileSync(file, "utf8");
    checkNoEmDash(file, content);
  }

  const enMap = extractDictionaryMap(enPath);
  const idMap = extractDictionaryMap(idPath);

  if (enMap.size === 0 || idMap.size === 0) {
    recordFail(
      "Web i18n Key Parity",
      `Could not extract keys (en=${enMap.size}, id=${idMap.size})`
    );
    return;
  }

  const missingInId = [];
  const missingInEn = [];

  for (const key of enMap.keys()) {
    if (!idMap.has(key)) {
      missingInId.push(key);
    }
  }
  for (const key of idMap.keys()) {
    if (!enMap.has(key)) {
      missingInEn.push(key);
    }
  }

  if (missingInId.length > 0 || missingInEn.length > 0) {
    const details = [];
    if (missingInId.length > 0) {
      details.push(
        `Missing in id.ts (${missingInId.length}): ${missingInId.slice(0, 8).join(", ")}`
      );
    }
    if (missingInEn.length > 0) {
      details.push(
        `Missing in en.ts (${missingInEn.length}): ${missingInEn.slice(0, 8).join(", ")}`
      );
    }
    recordFail("Web i18n Key Parity (en.ts <-> id.ts)", details.join(" | "));
  } else {
    recordPass(
      "Web i18n Key Parity (en.ts <-> id.ts)",
      `${enMap.size} keys matched 1:1 across English and Indonesian`
    );
  }
}

// ---------------------------------------------------------------------------
// 3. Flutter l10n Contract & Parity Checks (frontend/lib/core/l10n/)
// ---------------------------------------------------------------------------
function extractDartClassMembers(dartSource, className) {
  const cleaned = stripComments(dartSource);
  const classRegex = new RegExp(
    `(?:abstract\\s+)?class\\s+${className}\\b[^{]*\\{`,
    "m"
  );
  const match = classRegex.exec(cleaned);
  if (!match) return new Set();

  const startIdx = match.index + match[0].length;
  let depth = 1;
  let classBody = "";

  for (let i = startIdx; i < cleaned.length; i++) {
    const ch = cleaned[i];
    if (ch === "{") {
      depth++;
    } else if (ch === "}") {
      depth--;
      if (depth === 0) {
        break;
      }
    }
    if (depth === 1) {
      classBody += ch;
    } else if (depth > 1 && ch === "\n") {
      classBody += "\n";
    }
  }

  const members = new Set();
  const excluded = new Set([
    className,
    "AppStrings",
    "AppStringsEn",
    "AppStringsId",
    "forCode",
    "of",
    "if",
    "for",
    "while",
    "switch",
    "return",
  ]);

  // Match getters: e.g. `String get homeTitle`
  const getterRegex = /\bget\s+([a-zA-Z][a-zA-Z0-9_]*)\b/g;
  let m;
  while ((m = getterRegex.exec(classBody)) !== null) {
    const name = m[1];
    if (!name.startsWith("_") && !excluded.has(name)) {
      members.add(`get:${name}`);
    }
  }

  // Match methods: e.g. `String episodeNumber(int n)`
  const methodRegex =
      /\b(?:String|List<\s*String\s*>|Map<[^>]+>)\s+([a-zA-Z][a-zA-Z0-9_]*)\s*\(/g;
  while ((m = methodRegex.exec(classBody)) !== null) {
    const name = m[1];
    if (!name.startsWith("_") && !excluded.has(name)) {
      members.add(`fn:${name}`);
    }
  }

  return members;
}

function checkFlutterL10n() {
  const l10nDir = path.join(ROOT_DIR, "frontend", "lib", "core", "l10n");
  const contractPath = path.join(l10nDir, "app_strings.dart");
  const enPath = path.join(l10nDir, "app_strings_en.dart");
  const idPath = path.join(l10nDir, "app_strings_id.dart");

  if (
    !fs.existsSync(contractPath) ||
    !fs.existsSync(enPath) ||
    !fs.existsSync(idPath)
  ) {
    recordPending(
      "Flutter l10n Dictionaries (frontend/lib/core/l10n/app_strings*.dart)",
      "Waiting for app_strings.dart, app_strings_en.dart, and app_strings_id.dart"
    );
    return;
  }

  const files = [contractPath, enPath, idPath];
  const contents = new Map();
  for (const file of files) {
    const content = fs.readFileSync(file, "utf8");
    contents.set(file, content);
    checkNoEmDash(file, content);
    checkNoEmoji(file, content);
  }

  const contractMembers = extractDartClassMembers(
    contents.get(contractPath),
    "AppStrings"
  );
  const enMembers = extractDartClassMembers(
    contents.get(enPath),
    "AppStringsEn"
  );
  const idMembers = extractDartClassMembers(
    contents.get(idPath),
    "AppStringsId"
  );

  if (enMembers.size === 0 || idMembers.size === 0) {
    recordFail(
      "Flutter l10n Member Parity",
      `Failed to parse members (AppStringsEn=${enMembers.size}, AppStringsId=${idMembers.size})`
    );
    return;
  }

  const missingInId = [...enMembers].filter((x) => !idMembers.has(x));
  const missingInEn = [...idMembers].filter((x) => !enMembers.has(x));
  const missingFromContract = [...contractMembers].filter(
    (x) => !enMembers.has(x) || !idMembers.has(x)
  );

  if (
    missingInId.length > 0 ||
    missingInEn.length > 0 ||
    missingFromContract.length > 0
  ) {
    const details = [];
    if (missingInId.length > 0) {
      details.push(
        `Missing in AppStringsId (${missingInId.length}): ${missingInId.slice(0, 8).join(", ")}`
      );
    }
    if (missingInEn.length > 0) {
      details.push(
        `Missing in AppStringsEn (${missingInEn.length}): ${missingInEn.slice(0, 8).join(", ")}`
      );
    }
    if (missingFromContract.length > 0) {
      details.push(
        `Unimplemented from AppStrings (${missingFromContract.length}): ${missingFromContract.slice(0, 8).join(", ")}`
      );
    }
    recordFail("Flutter l10n Member Parity", details.join(" | "));
  } else {
    recordPass(
      "Flutter l10n Member Parity (AppStrings / AppStringsEn / AppStringsId)",
      `${enMembers.size} members matched 1:1 across contract, English, and Indonesian`
    );
  }
}

// ---------------------------------------------------------------------------
// 4. Backend Go l10n Catalog Checks (backend_golang/pkg/l10n/catalog.go)
// ---------------------------------------------------------------------------
function checkGoL10n() {
  const catalogPath = path.join(
    ROOT_DIR,
    "backend_golang",
    "pkg",
    "l10n",
    "catalog.go"
  );
  if (!fs.existsSync(catalogPath)) {
    recordPending(
      "Backend Go l10n Catalog (backend_golang/pkg/l10n/catalog.go)",
      "Waiting for backend_golang/pkg/l10n/catalog.go"
    );
    return;
  }

  const content = fs.readFileSync(catalogPath, "utf8");
  checkNoEmDash(catalogPath, content);

  const requiredGoSymbols = ["ParseAcceptLanguage", "TranslateMessage"];
  const missing = requiredGoSymbols.filter((s) => !content.includes(s));
  if (missing.length > 0) {
    recordFail(
      "Backend Go l10n Catalog (backend_golang/pkg/l10n/catalog.go)",
      `Missing required symbols: ${missing.join(", ")}`
    );
  } else {
    recordPass(
      "Backend Go l10n Catalog (backend_golang/pkg/l10n/catalog.go)",
      "ParseAcceptLanguage and TranslateMessage verified"
    );
  }
}

// ---------------------------------------------------------------------------
// Run all checks and print report
// ---------------------------------------------------------------------------
checkGovernanceDocs();
checkWebI18n();
checkFlutterL10n();
checkGoL10n();

console.log("======================================================================");
console.log(
  `ALTVERSE BILINGUAL (EN DEFAULT / ID SWITCH) COMPLIANCE REPORT${STRICT_MODE ? " [STRICT]" : ""}`
);
console.log("======================================================================");

for (const item of checks) {
  const badge =
    item.status === "PASS"
      ? "[PASS]   "
      : item.status === "PENDING"
        ? "[PENDING]"
        : "[FAIL]   ";
  console.log(`${badge} ${item.label}${item.detail ? ` - ${item.detail}` : ""}`);
}

console.log("----------------------------------------------------------------------");
const passCount = checks.filter((c) => c.status === "PASS").length;
const pendingCount = checks.filter((c) => c.status === "PENDING").length;
const failCount = checks.filter((c) => c.status === "FAIL").length;
console.log(
  `Summary: ${passCount} passed, ${pendingCount} pending, ${failCount} failed`
);

if (errors.length > 0) {
  console.error("\nCompliance Violations:");
  for (const err of errors) {
    console.error(`  - ${err}`);
  }
  process.exit(1);
}

console.log("\nResult: COMPLIANT (exit code 0)");
process.exit(0);
