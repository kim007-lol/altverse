import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import ts from "typescript";
import { en } from "./i18n/en.ts";

// Pola harness sama dengan payment-flow.test.ts dan google-sign-in.test.ts:
// transpile TypeScript lalu jalankan handler komponen asli tanpa DOM dan tanpa
// dependensi baru. Hanya React hooks/JSX, router, toast, store, dan fetch yang
// diganti; logika forgot/reset password tidak ditiru ulang.

const loginFile = "../app/login/page.tsx";
const resetFile = "../app/reset-password/page.tsx";
const nativeFetch = globalThis.fetch;

const FORGOT_SUCCESS_MESSAGE = en.auth.forgotSuccessUniform;
const SMTP_503_MESSAGE = "Password reset is not configured on the server yet.";
const INVALID_LINK_MESSAGE = en.auth.resetInvalidLinkMessage;
const RESET_SUCCESS_MESSAGE = en.auth.resetSuccessMessage;
const NETWORK_ERROR_MESSAGE = en.auth.resetNetworkErrorMessage;

function harness(file: string, overrides: Record<string, any> = {}, search = "") {
  const slots: any[] = [];
  let cursor = 0;
  const effects: (() => any)[] = [];
  let mounting = true;
  const jsx = (type: any, props: any) => ({ type, props });
  const react = {
    Suspense: "suspense",
    useState(initial: any) {
      const i = cursor++;
      if (!(i in slots)) slots[i] = typeof initial === "function" ? initial() : initial;
      return [slots[i], (next: any) => { slots[i] = typeof next === "function" ? next(slots[i]) : next; }];
    },
    useRef(initial: any) {
      const i = cursor++;
      if (!(i in slots)) slots[i] = { current: initial };
      return slots[i];
    },
    useEffect(effect: () => any) { if (mounting) effects.push(effect); },
  };
  const toasts: { error: string[]; success: string[] } = { error: [], success: [] };
  const routerCalls: string[] = [];
  const modules: Record<string, any> = {
    react,
    "react/jsx-runtime": { jsx, jsxs: jsx, Fragment: "fragment" },
    "next/link": { __esModule: true, default: "link" },
    "next/navigation": {
      useRouter: () => ({
        push: (target: string) => routerCalls.push(target),
        replace: (target: string) => routerCalls.push(target),
      }),
      useSearchParams: () => new URLSearchParams(search),
    },
    "lucide-react": new Proxy({}, { get: (_, name) => String(name) }),
    sonner: {
      toast: {
        error: (m: string) => toasts.error.push(m),
        success: (m: string) => toasts.success.push(m),
        info() {},
      },
    },
    "@/lib/auth-store": {
      useAuthStore: () => ({ setUser() {}, setActiveMode() {} }),
    },
    "@/lib/theme-store": {
      useThemeStore: (select: any) =>
        select({
          tokens: {
            isDark: false,
            surface: "#FFF0DB",
            surfaceAlt: "#EED9C4",
            border: "#C9B699",
            accent: "#9E673B",
            textSecondary: "#6B5A4C",
            danger: "#B91C1C",
          },
        }),
    },
    "@/lib/api-client": { apiGet: async () => ({ success: true, data: null }) },
    "@/lib/use-translation": {
      useTranslation: () => ({
        locale: "en",
        t: en,
        tr: (enText: string) => enText,
        isEn: true,
        isId: false,
      }),
    },
    "@/components/shared/language-switcher": {
      LanguageSwitcher: () => null,
    },
    "@/components/shared/google-sign-in-button": { __esModule: true, default: "google-sign-in" },
    ...overrides,
  };
  const source = readFileSync(new URL(file, import.meta.url), "utf8");
  const compiled = ts.transpileModule(source, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX, esModuleInterop: true },
  }).outputText;
  const exports: any = {};
  new Function("require", "exports", compiled)((name: string) => {
    assert.ok(name in modules, `Unexpected dependency: ${name}`);
    return modules[name];
  }, exports);
  let Component = exports.default;
  if (file === resetFile) {
    // Halaman reset membungkus form dengan Suspense (wajib untuk
    // useSearchParams di Next 16); buka bungkusnya untuk menguji komponen asli.
    const shell = Component({});
    assert.equal(shell.type, "suspense", "reset page must wrap useSearchParams in Suspense");
    Component = shell.props.children.type;
  }
  return {
    toasts, routerCalls,
    render(props: any = {}) { cursor = 0; const tree = Component(props); mounting = false; return tree; },
    async mountEffects() { for (const effect of effects) effect(); await new Promise<void>(resolve => setImmediate(resolve)); },
  };
}

function nodes(tree: any): any[] {
  if (!tree || typeof tree !== "object") return [];
  if (Array.isArray(tree)) return tree.flatMap(nodes);
  return [tree, ...nodes(tree.props?.children)];
}
function text(tree: any): string {
  if (typeof tree === "string" || typeof tree === "number") return String(tree);
  if (!tree) return "";
  if (Array.isArray(tree)) return tree.map(text).join(" ");
  return text(tree.props?.children);
}
function button(tree: any, label: string) {
  const found = nodes(tree).find(n => n.type === "button" && text(n).includes(label));
  assert.ok(found, `Missing button: ${label}`);
  return found.props;
}
function deferred() {
  let resolve!: (value: any) => void;
  const promise = new Promise<any>(r => { resolve = r; });
  return { promise, resolve };
}
function tick() {
  return new Promise<void>(resolve => setImmediate(resolve));
}
function jsonResponse(status: number, body: any) {
  return { ok: status >= 200 && status < 300, status, json: async () => body };
}
function installFetch(impl: (url: string, init: any) => any) {
  const calls: { url: string; init: any }[] = [];
  (globalThis as any).fetch = async (url: string, init: any) => {
    calls.push({ url, init });
    return impl(url, init);
  };
  return calls;
}
function cleanupFetch() {
  (globalThis as any).fetch = nativeFetch;
}

// ---------- Forgot password (modal di halaman login) ----------

function forgotForm(tree: any) {
  const found = nodes(tree).find(n => n.type === "form" && text(n).includes("Send Reset Link"));
  assert.ok(found, "Missing forgot password form");
  return found;
}
function openForgot(h: ReturnType<typeof harness>) {
  button(h.render(), "Forgot Password?").onClick();
  return h.render();
}
function setForgotEmail(tree: any, value: string) {
  const input = nodes(forgotForm(tree)).find(n => n.type === "input");
  assert.ok(input, "Missing forgot email input");
  input.props.onChange({ target: { value } });
}
function submitForgot(tree: any) {
  return forgotForm(tree).props.onSubmit({ preventDefault() {} });
}

test("forgot form POST {email} ke path proxy yang benar", async (t) => {
  const calls = installFetch(async () => jsonResponse(200, { success: true, message: FORGOT_SUCCESS_MESSAGE }));
  t.after(cleanupFetch);
  const h = harness(loginFile);
  const tree = openForgot(h);
  setForgotEmail(tree, "  sobat@altverse.web.id  ");
  await submitForgot(h.render());
  assert.equal(calls.length, 1);
  assert.equal(calls[0].url, "/api/proxy/auth/forgot-password");
  assert.equal(calls[0].init.method, "POST");
  assert.equal(calls[0].init.credentials, "same-origin");
  assert.equal(calls[0].init.headers["Content-Type"], "application/json");
  assert.deepEqual(JSON.parse(calls[0].init.body), { email: "sobat@altverse.web.id" });
});

test("forgot sukses: pesan seragam backend + catatan spam + Tutup, modal tetap terbuka", async (t) => {
  installFetch(async () => jsonResponse(200, { success: true, message: FORGOT_SUCCESS_MESSAGE }));
  t.after(cleanupFetch);
  const h = harness(loginFile);
  let tree = openForgot(h);
  setForgotEmail(tree, "sobat@altverse.web.id");
  await submitForgot(h.render());
  tree = h.render();
  const content = text(tree);
  assert.ok(content.includes(FORGOT_SUCCESS_MESSAGE));
  assert.ok(content.includes("spam"));
  assert.ok(nodes(tree).some(n => n.props?.role === "dialog"), "modal stays open");
  button(tree, "Close");
  // Anti-enumeration: tidak pernah menyebut email tidak terdaftar.
  assert.ok(!content.includes("not registered"));
  assert.ok(!content.includes("support@altverse.web.id"));
});

test("forgot sukses tanpa message backend: fallback pesan seragam", async (t) => {
  installFetch(async () => jsonResponse(200, { success: true }));
  t.after(cleanupFetch);
  const h = harness(loginFile);
  const tree = openForgot(h);
  setForgotEmail(tree, "sobat@altverse.web.id");
  await submitForgot(h.render());
  assert.ok(text(h.render()).includes(FORGOT_SUCCESS_MESSAGE));
});

test("forgot 503: pesan backend SMTP tampil inline dan form bisa retry", async (t) => {
  installFetch(async () => jsonResponse(503, { success: false, message: SMTP_503_MESSAGE }));
  t.after(cleanupFetch);
  const h = harness(loginFile);
  let tree = openForgot(h);
  setForgotEmail(tree, "sobat@altverse.web.id");
  await submitForgot(h.render());
  tree = h.render();
  assert.ok(text(tree).includes(SMTP_503_MESSAGE));
  assert.equal(button(tree, "Send Reset Link").disabled, false);
  assert.ok(nodes(tree).some(n => n.props?.role === "dialog"));
});

test("forgot 429: pesan backend rate limit tampil inline", async (t) => {
  const message = "Terlalu banyak permintaan reset password. Coba lagi dalam 15 menit.";
  installFetch(async () => jsonResponse(429, { success: false, message }));
  t.after(cleanupFetch);
  const h = harness(loginFile);
  const tree = openForgot(h);
  setForgotEmail(tree, "sobat@altverse.web.id");
  await submitForgot(h.render());
  assert.ok(text(h.render()).includes(message));
});

test("forgot 422: field errors backend diekstrak menjadi pesan inline", async (t) => {
  installFetch(async () =>
    jsonResponse(422, { success: false, message: "Validation failed", errors: { email: ["Format email tidak valid."] } })
  );
  t.after(cleanupFetch);
  const h = harness(loginFile);
  const tree = openForgot(h);
  setForgotEmail(tree, "bukan-email");
  await submitForgot(h.render());
  assert.ok(text(h.render()).includes("Format email tidak valid."));
});

test("forgot gagal jaringan: pesan retry generik", async (t) => {
  installFetch(async () => { throw new Error("offline"); });
  t.after(cleanupFetch);
  const h = harness(loginFile);
  const tree = openForgot(h);
  setForgotEmail(tree, "sobat@altverse.web.id");
  await submitForgot(h.render());
  const content = text(h.render());
  assert.ok(content.includes("Could not reach the server"));
  assert.ok(content.includes("try again"));
});

test("forgot email kosong: diblok di client tanpa fetch", async (t) => {
  const calls = installFetch(async () => jsonResponse(200, { success: true }));
  t.after(cleanupFetch);
  const h = harness(loginFile);
  openForgot(h);
  await submitForgot(h.render());
  assert.equal(calls.length, 0);
  assert.ok(text(h.render()).includes("Email is required"));
});

test("forgot double submit: dua klik cepat hanya menghasilkan satu request", async (t) => {
  const pending = deferred();
  let count = 0;
  installFetch(() => { count++; return pending.promise; });
  t.after(cleanupFetch);
  const h = harness(loginFile);
  let tree = openForgot(h);
  setForgotEmail(tree, "sobat@altverse.web.id");
  tree = h.render();
  const submit = forgotForm(tree).props.onSubmit;
  const first = submit({ preventDefault() {} });
  const second = submit({ preventDefault() {} });
  assert.ok(text(h.render()).includes("Sending..."));
  pending.resolve(jsonResponse(200, { success: true, message: FORGOT_SUCCESS_MESSAGE }));
  await Promise.all([first, second]);
  assert.equal(count, 1);
});

test("forgot Close menutup modal, buka lagi kembali ke form idle", async (t) => {
  installFetch(async () => jsonResponse(200, { success: true, message: FORGOT_SUCCESS_MESSAGE }));
  t.after(cleanupFetch);
  const h = harness(loginFile);
  let tree = openForgot(h);
  setForgotEmail(tree, "sobat@altverse.web.id");
  await submitForgot(h.render());
  button(h.render(), "Close").onClick();
  tree = h.render();
  assert.ok(!nodes(tree).some(n => n.props?.role === "dialog"));
  tree = openForgot(h);
  assert.ok(text(tree).includes("Send Reset Link"));
  assert.ok(!text(tree).includes(FORGOT_SUCCESS_MESSAGE));
});

// ---------- Reset password (halaman /reset-password?token=...) ----------

function fillResetForm(tree: any, pass: string, confirm: string) {
  const inputs = nodes(tree).filter(n => n.type === "input");
  assert.equal(inputs.length, 2, "reset form must have password + confirmation inputs");
  inputs[0].props.onChange({ target: { value: pass } });
  inputs[1].props.onChange({ target: { value: confirm } });
}
function submitReset(tree: any) {
  const form = nodes(tree).find(n => n.type === "form");
  assert.ok(form, "Missing reset form");
  return form.props.onSubmit({ preventDefault() {} });
}
const validTokenResponse = async () => jsonResponse(200, { success: true, data: { valid: true } });

test("reset memvalidasi token lewat GET proxy saat mount", async (t) => {
  const calls = installFetch(validTokenResponse);
  t.after(cleanupFetch);
  const h = harness(resetFile, {}, "token=abc123");
  h.render();
  await h.mountEffects();
  assert.equal(calls.length, 1);
  assert.equal(calls[0].url, "/api/proxy/auth/reset-password/validate?token=abc123");
  assert.equal(calls[0].init.method, "GET");
  assert.equal(calls[0].init.credentials, "same-origin");
  const tree = h.render();
  assert.equal(nodes(tree).filter(n => n.type === "input").length, 2);
  button(tree, "Save New Password");
});

test("reset token khusus karakter: di-encode pada URL validasi", async (t) => {
  const calls = installFetch(validTokenResponse);
  t.after(cleanupFetch);
  // Link email membawa token percent-encoded; URLSearchParams mendekodenya.
  const h = harness(resetFile, {}, "token=a%2Bb%2Fc%3D");
  h.render();
  await h.mountEffects();
  assert.equal(calls[0].url, `/api/proxy/auth/reset-password/validate?token=${encodeURIComponent("a+b/c=")}`);
});

test("reset token tidak valid: state invalid dengan pesan + link ke /login, tanpa form", async (t) => {
  installFetch(async () => jsonResponse(200, { success: true, data: { valid: false } }));
  t.after(cleanupFetch);
  const h = harness(resetFile, {}, "token=expired");
  h.render();
  await h.mountEffects();
  const tree = h.render();
  assert.ok(text(tree).includes(INVALID_LINK_MESSAGE));
  assert.ok(nodes(tree).some(n => n.type === "link" && n.props.href === "/login"));
  assert.equal(nodes(tree).filter(n => n.type === "input").length, 0);
});

test("reset tanpa token di URL: langsung invalid tanpa panggilan jaringan", async (t) => {
  const calls = installFetch(validTokenResponse);
  t.after(cleanupFetch);
  const h = harness(resetFile, {}, "");
  h.render();
  await h.mountEffects();
  assert.equal(calls.length, 0);
  assert.ok(text(h.render()).includes(INVALID_LINK_MESSAGE));
});

test("reset konfirmasi tidak cocok: diblok di client tanpa POST", async (t) => {
  const calls = installFetch(validTokenResponse);
  t.after(cleanupFetch);
  const h = harness(resetFile, {}, "token=abc123");
  h.render();
  await h.mountEffects();
  fillResetForm(h.render(), "password123", "password124");
  await submitReset(h.render());
  assert.equal(calls.length, 1, "only the validate GET, no reset POST");
  const tree = h.render();
  assert.ok(text(tree).includes("Password confirmation does not match."));
  button(tree, "Save New Password");
});

test("reset password kurang dari 8 karakter: diblok di client tanpa POST", async (t) => {
  const calls = installFetch(validTokenResponse);
  t.after(cleanupFetch);
  const h = harness(resetFile, {}, "token=abc123");
  h.render();
  await h.mountEffects();
  fillResetForm(h.render(), "short", "short");
  await submitReset(h.render());
  assert.equal(calls.length, 1);
  assert.ok(text(h.render()).includes("Password must be at least 8 characters."));
});

test("reset sukses: POST {token,password}, toast, dan redirect ke /login", async (t) => {
  const calls = installFetch(async (url: string) => {
    if (url.startsWith("/api/proxy/auth/reset-password/validate")) return validTokenResponse();
    return jsonResponse(200, { success: true, message: RESET_SUCCESS_MESSAGE });
  });
  t.after(cleanupFetch);
  const h = harness(resetFile, {}, "token=abc123");
  h.render();
  await h.mountEffects();
  fillResetForm(h.render(), "password123", "password123");
  await submitReset(h.render());
  const post = calls.find(c => c.init?.method === "POST");
  assert.ok(post, "reset POST must be issued");
  assert.equal(post!.url, "/api/proxy/auth/reset-password");
  assert.equal(post!.init.credentials, "same-origin");
  assert.equal(post!.init.headers["Content-Type"], "application/json");
  assert.deepEqual(JSON.parse(post!.init.body), { token: "abc123", password: "password123" });
  assert.deepEqual(h.routerCalls, ["/login"]);
  assert.deepEqual(h.toasts.success, [RESET_SUCCESS_MESSAGE]);
  const content = text(h.render());
  assert.ok(content.includes(RESET_SUCCESS_MESSAGE));
  assert.ok(content.includes("Redirecting to sign-in page"));
});

test("reset 400: pesan backend tampil inline, tanpa redirect, form tetap bisa dipakai", async (t) => {
  installFetch(async (url: string) => {
    if (url.startsWith("/api/proxy/auth/reset-password/validate")) return validTokenResponse();
    return jsonResponse(400, { success: false, message: INVALID_LINK_MESSAGE });
  });
  t.after(cleanupFetch);
  const h = harness(resetFile, {}, "token=abc123");
  h.render();
  await h.mountEffects();
  fillResetForm(h.render(), "password123", "password123");
  await submitReset(h.render());
  const tree = h.render();
  assert.ok(text(tree).includes(INVALID_LINK_MESSAGE));
  assert.deepEqual(h.routerCalls, []);
  assert.equal(button(tree, "Save New Password").disabled, false);
});

test("reset 422: pesan backend tampil inline", async (t) => {
  const message = "Password must be at least 8 characters.";
  installFetch(async (url: string) => {
    if (url.startsWith("/api/proxy/auth/reset-password/validate")) return validTokenResponse();
    return jsonResponse(422, { success: false, message });
  });
  t.after(cleanupFetch);
  const h = harness(resetFile, {}, "token=abc123");
  h.render();
  await h.mountEffects();
  fillResetForm(h.render(), "password123", "password123");
  await submitReset(h.render());
  assert.ok(text(h.render()).includes(message));
  assert.deepEqual(h.routerCalls, []);
});

test("reset gagal jaringan saat validasi: panel retry, Try again memvalidasi ulang", async (t) => {
  const state = { offline: true };
  const calls = installFetch(async () => {
    if (state.offline) throw new Error("offline");
    return validTokenResponse();
  });
  t.after(cleanupFetch);
  const h = harness(resetFile, {}, "token=abc123");
  h.render();
  await h.mountEffects();
  let tree = h.render();
  assert.ok(text(tree).includes(NETWORK_ERROR_MESSAGE));
  state.offline = false;
  button(tree, "Try again").onClick();
  await tick();
  assert.equal(calls.length, 2);
  tree = h.render();
  assert.equal(nodes(tree).filter(n => n.type === "input").length, 2);
});

test("reset double submit: dua klik cepat hanya menghasilkan satu POST", async (t) => {
  const pending = deferred();
  let postCount = 0;
  installFetch(async (url: string) => {
    if (url.startsWith("/api/proxy/auth/reset-password/validate")) return validTokenResponse();
    postCount++;
    return pending.promise;
  });
  t.after(cleanupFetch);
  const h = harness(resetFile, {}, "token=abc123");
  h.render();
  await h.mountEffects();
  fillResetForm(h.render(), "password123", "password123");
  const form = nodes(h.render()).find(n => n.type === "form");
  const first = form.props.onSubmit({ preventDefault() {} });
  const second = form.props.onSubmit({ preventDefault() {} });
  assert.ok(text(h.render()).includes("Saving..."));
  pending.resolve(jsonResponse(200, { success: true, message: RESET_SUCCESS_MESSAGE }));
  await Promise.all([first, second]);
  assert.equal(postCount, 1);
  assert.deepEqual(h.routerCalls, ["/login"]);
});

// ---------- Aturan keras sumber (tanpa emoji/em-dash, tanpa localStorage) ----------

test("sumber login dan reset memenuhi aturan keras UI", () => {
  const loginSource = readFileSync(new URL(loginFile, import.meta.url), "utf8");
  const resetSource = readFileSync(new URL(resetFile, import.meta.url), "utf8");
  assert.ok(loginSource.includes("/api/proxy/auth/forgot-password"));
  assert.ok(loginSource.includes("sendResetLinkBtn"));
  assert.ok(!loginSource.includes("support@altverse.web.id"));
  assert.ok(!loginSource.includes("sedang disiapkan"));
  assert.ok(resetSource.includes("useSearchParams"));
  assert.ok(resetSource.includes("Suspense"));
  assert.ok(resetSource.includes("/api/proxy/auth/reset-password"));
  for (const source of [loginSource, resetSource]) {
    assert.ok(!source.includes("localStorage"), "no tokens/secrets in localStorage");
    assert.ok(!source.includes("\u2014"), "no em-dash characters");
    assert.ok(!/[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{FE0F}]/u.test(source), "no emojis");
  }
});
