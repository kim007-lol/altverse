import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";
import ts from "typescript";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const WEB_APP_ROOT = path.resolve(__dirname, "..", "..");
const nodeRequire = createRequire(import.meta.url);

function loadWebTsModule(entryAbsPath: string) {
  const cache = new Map<string, { exports: any }>();

  function resolveLocal(fromDir: string, specifier: string): string | null {
    let base: string;
    if (specifier.startsWith("@/")) {
      base = path.join(WEB_APP_ROOT, specifier.slice(2));
    } else if (specifier.startsWith(".")) {
      base = path.resolve(fromDir, specifier);
    } else {
      return null;
    }
    const candidates = [
      base,
      `${base}.ts`,
      `${base}.tsx`,
      path.join(base, "index.ts"),
    ];
    for (const c of candidates) {
      if (fs.existsSync(c) && fs.statSync(c).isFile()) {
        return c;
      }
    }
    return null;
  }

  function exec(filePath: string): any {
    const normalized = path.normalize(filePath);
    if (cache.has(normalized)) {
      return cache.get(normalized)!.exports;
    }
    const source = fs.readFileSync(normalized, "utf8");
    const transpiled = ts.transpileModule(source, {
      compilerOptions: {
        module: ts.ModuleKind.CommonJS,
        target: ts.ScriptTarget.ES2022,
        esModuleInterop: true,
      },
      fileName: normalized,
    }).outputText;

    const mod = { exports: {} as any };
    cache.set(normalized, mod);

    const customRequire = (specifier: string) => {
      const local = resolveLocal(path.dirname(normalized), specifier);
      if (local) return exec(local);
      return nodeRequire(specifier);
    };

    const fn = new Function(
      "exports",
      "require",
      "module",
      "__filename",
      "__dirname",
      transpiled
    );
    fn(mod.exports, customRequire, mod, normalized, path.dirname(normalized));
    return mod.exports;
  }

  return exec(entryAbsPath);
}

const i18nMod = loadWebTsModule(path.join(__dirname, "index.ts"));
const languageStoreMod = loadWebTsModule(
  path.join(WEB_APP_ROOT, "lib", "language-store.ts")
);

const {
  DEFAULT_LOCALE,
  en,
  id,
  legalEn,
  legalId,
  getActiveLocale,
  getDictionary,
  getLegalDictionary,
  normalizeLocale,
  setActiveLocale,
  translateServerMessage,
  formatCurrencyIDR,
  formatDate,
  formatNumber,
} = i18nMod;
const { useLanguageStore } = languageStoreMod;

const EM_DASH = "\u2014";

function collectLeafValues(
  obj: unknown,
  prefix = "",
  out: Map<string, unknown> = new Map()
): Map<string, unknown> {
  if (obj === null || obj === undefined) {
    out.set(prefix, obj);
    return out;
  }
  if (typeof obj === "function" || typeof obj !== "object") {
    out.set(prefix, obj);
    return out;
  }
  if (Array.isArray(obj)) {
    out.set(prefix, `array[${obj.length}]`);
    obj.forEach((item, idx) => {
      collectLeafValues(item, `${prefix}[${idx}]`, out);
    });
    return out;
  }
  for (const [k, v] of Object.entries(obj)) {
    const next = prefix ? `${prefix}.${k}` : k;
    collectLeafValues(v, next, out);
  }
  return out;
}

test("DEFAULT_LOCALE is English ('en') and normalizeLocale falls back to 'en'", () => {
  assert.equal(DEFAULT_LOCALE, "en");
  assert.equal(normalizeLocale(undefined), "en");
  assert.equal(normalizeLocale(""), "en");
  assert.equal(normalizeLocale("en-US"), "en");
  assert.equal(normalizeLocale("id"), "id");
  assert.equal(normalizeLocale("id-ID"), "id");
  assert.equal(normalizeLocale("fr-FR"), "en");
});

test("en and id dictionaries have 100% key parity, zero empty strings, and zero em-dashes", () => {
  const enLeaves = collectLeafValues(en);
  const idLeaves = collectLeafValues(id);

  assert.ok(enLeaves.size > 100, "en dictionary must contain substantial keys");

  const missingInId = [...enLeaves.keys()].filter((k) => !idLeaves.has(k));
  const missingInEn = [...idLeaves.keys()].filter((k) => !enLeaves.has(k));
  assert.deepEqual(
    missingInId,
    [],
    `Missing keys in id.ts: ${missingInId.join(", ")}`
  );
  assert.deepEqual(
    missingInEn,
    [],
    `Missing keys in en.ts: ${missingInEn.join(", ")}`
  );

  for (const [key, val] of enLeaves.entries()) {
    const idVal = idLeaves.get(key);
    assert.equal(typeof val, typeof idVal, `Type mismatch at key ${key}`);
    if (typeof val === "string") {
      assert.ok(val.trim().length > 0, `Empty string in en.ts at ${key}`);
      assert.ok(!val.includes(EM_DASH), `Em-dash found in en.ts at ${key}`);
    }
    if (typeof idVal === "string") {
      assert.ok(idVal.trim().length > 0, `Empty string in id.ts at ${key}`);
      assert.ok(!idVal.includes(EM_DASH), `Em-dash found in id.ts at ${key}`);
    }
  }
});

test("legalEn and legalId dictionaries have 100% key parity, zero empty strings, and zero em-dashes", () => {
  const enLeaves = collectLeafValues(legalEn);
  const idLeaves = collectLeafValues(legalId);

  const missingInId = [...enLeaves.keys()].filter((k) => !idLeaves.has(k));
  const missingInEn = [...idLeaves.keys()].filter((k) => !enLeaves.has(k));
  assert.deepEqual(
    missingInId,
    [],
    `Missing keys in legal-id.ts: ${missingInId.join(", ")}`
  );
  assert.deepEqual(
    missingInEn,
    [],
    `Missing keys in legal-en.ts: ${missingInEn.join(", ")}`
  );

  for (const [label, leaves] of [
    ["legalEn", enLeaves],
    ["legalId", idLeaves],
  ] as const) {
    for (const [key, val] of leaves.entries()) {
      if (typeof val === "string") {
        assert.ok(val.trim().length > 0, `Empty string in ${label} at ${key}`);
        assert.ok(!val.includes(EM_DASH), `Em-dash found in ${label} at ${key}`);
      }
    }
  }
});

test("useLanguageStore defaults to 'en', switches to 'id' and back to 'en', and persists", () => {
  const storage = new Map<string, string>();
  const fakeWindow: any = {
    localStorage: {
      getItem: (k: string) => storage.get(k) ?? null,
      setItem: (k: string, v: string) => storage.set(k, v),
    },
  };
  const fakeDocument: any = {
    cookie: "",
    documentElement: { lang: "en" },
  };
  const prevWindow = (globalThis as any).window;
  const prevDocument = (globalThis as any).document;
  (globalThis as any).window = fakeWindow;
  (globalThis as any).document = fakeDocument;

  try {
    setActiveLocale("en");
    useLanguageStore.setState({ locale: "en", isHydrated: false });

    assert.equal(useLanguageStore.getState().locale, "en");
    assert.equal(getActiveLocale(), "en");
    assert.equal(getDictionary("en").nav.home, "Home");
    assert.equal(getDictionary("id").nav.home, "Beranda");
    assert.ok(getLegalDictionary("en").deleteAccount.form.confirmKeywordLabel.includes("DELETE"));
    assert.ok(getLegalDictionary("id").deleteAccount.form.confirmKeywordLabel.includes("HAPUS"));

    useLanguageStore.getState().setLocale("id", { syncServer: false });
    assert.equal(useLanguageStore.getState().locale, "id");
    assert.equal(getActiveLocale(), "id");
    assert.equal(storage.get("altverse_lang"), "id");
    assert.equal(fakeDocument.documentElement.lang, "id");
    assert.ok(fakeDocument.cookie.includes("altverse_lang=id"));

    useLanguageStore.getState().toggleLocale();
    assert.equal(useLanguageStore.getState().locale, "en");
    assert.equal(getActiveLocale(), "en");
    assert.equal(storage.get("altverse_lang"), "en");
    assert.equal(fakeDocument.documentElement.lang, "en");
  } finally {
    (globalThis as any).window = prevWindow;
    (globalThis as any).document = prevDocument;
  }
});

test("translateServerMessage and formatters support both 'en' and 'id'", () => {
  assert.equal(
    translateServerMessage("Email atau password salah", "en"),
    "Invalid email or password"
  );
  assert.equal(
    translateServerMessage("Invalid email or password", "id"),
    "Email atau password salah"
  );
  assert.ok(formatCurrencyIDR(15000, "en").includes("15,000"));
  assert.ok(formatCurrencyIDR(15000, "id").includes("15.000"));
  assert.equal(formatNumber(1234, "en"), "1,234");
  assert.equal(formatNumber(1234, "id"), "1.234");
  assert.ok(formatDate("2026-11-21T00:00:00Z", "en").length > 0);
  assert.ok(formatDate("2026-11-21T00:00:00Z", "id").length > 0);
});
