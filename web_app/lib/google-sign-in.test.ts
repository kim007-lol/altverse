import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import ts from 'typescript';
import { en } from './i18n/en.ts';

// Pola harness sama dengan payment-flow.test.ts: transpile TypeScript lalu
// jalankan handler komponen asli tanpa DOM dan tanpa dependensi baru.
// Hanya React hooks/JSX, router, toast, store, dan layanan browser yang diganti.

const componentFile = '../components/shared/google-sign-in-button.tsx';
const nativeFetch = globalThis.fetch;

function harness(file: string, overrides: Record<string, any> = {}) {
  const slots: any[] = [];
  let cursor = 0;
  let effectCursor = 0;
  const effectRecords: Array<{
    effect: () => any;
    deps: any[] | undefined;
    cleanup?: (() => void) | void;
    dirty: boolean;
  }> = [];
  let isDark = false;
  const jsx = (type: any, props: any) => ({ type, props });
  const react = {
    useState(initial: any) {
      const i = cursor++;
      if (!(i in slots))
        slots[i] = typeof initial === 'function' ? initial() : initial;
      return [
        slots[i],
        (next: any) => {
          slots[i] = typeof next === 'function' ? next(slots[i]) : next;
        },
      ];
    },
    useRef(initial: any) {
      const i = cursor++;
      if (!(i in slots)) slots[i] = { current: initial };
      return slots[i];
    },
    useEffect(effect: () => any, deps?: any[]) {
      const i = effectCursor++;
      const prev = effectRecords[i];
      const changed =
        !prev ||
        !deps ||
        !prev.deps ||
        deps.length !== prev.deps.length ||
        deps.some((d, idx) => !Object.is(d, prev.deps![idx]));
      effectRecords[i] = {
        effect,
        deps,
        cleanup: prev?.cleanup,
        dirty: changed,
      };
    },
  };
  const toasts: { error: string[]; success: string[] } = {
    error: [],
    success: [],
  };
  const routerCalls: string[] = [];
  const refreshCalls: boolean[] = [];
  const authCalls: { setUser: any[]; setActiveMode: any[] } = {
    setUser: [],
    setActiveMode: [],
  };
  const modules: Record<string, any> = {
    react,
    'react/jsx-runtime': { jsx, jsxs: jsx, Fragment: 'fragment' },
    sonner: {
      toast: {
        error: (m: string) => toasts.error.push(m),
        success: (m: string) => toasts.success.push(m),
        info() {},
      },
    },
    'next/navigation': {
      useRouter: () => ({
        push: (target: string) => routerCalls.push(target),
        replace: (target: string) => routerCalls.push(target),
        refresh: () => refreshCalls.push(true),
      }),
    },
    '@/lib/auth-store': {
      useAuthStore: () => ({
        setUser: (user: any) => authCalls.setUser.push(user),
        setActiveMode: (mode: any) => authCalls.setActiveMode.push(mode),
      }),
    },
    '@/lib/theme-store': {
      useThemeStore: (select: any) =>
        select({
          tokens: {
            isDark,
            border: '#C9B699',
            danger: '#B91C1C',
            surfaceAlt: '#EED9C4',
          },
        }),
    },
    '@/lib/use-translation': {
      useTranslation: () => ({
        locale: 'en',
        t: en,
        tr: (enText: string) => enText,
        isEn: true,
        isId: false,
      }),
    },
    ...overrides,
  };
  const source = readFileSync(new URL(file, import.meta.url), 'utf8');
  const compiled = ts.transpileModule(source, {
    compilerOptions: {
      module: ts.ModuleKind.CommonJS,
      jsx: ts.JsxEmit.ReactJSX,
      esModuleInterop: true,
    },
  }).outputText;
  const exports: any = {};
  new Function('require', 'exports', compiled)((name: string) => {
    assert.ok(name in modules, `Unexpected dependency: ${name}`);
    return modules[name];
  }, exports);
  const Component = exports.default;
  const runEffects = async () => {
    for (const record of effectRecords) {
      if (!record.dirty) continue;
      if (typeof record.cleanup === 'function') record.cleanup();
      record.cleanup = record.effect();
      record.dirty = false;
    }
    await new Promise<void>((resolve) => setImmediate(resolve));
  };
  return {
    toasts,
    routerCalls,
    refreshCalls,
    authCalls,
    exports,
    setThemeDark(next: boolean) {
      isDark = next;
    },
    render(props: any = {}) {
      cursor = 0;
      effectCursor = 0;
      return Component(props);
    },
    mountEffects: runEffects,
    syncEffects: runEffects,
  };
}

function nodes(tree: any): any[] {
  if (!tree || typeof tree !== 'object') return [];
  if (Array.isArray(tree)) return tree.flatMap(nodes);
  return [tree, ...nodes(tree.props?.children)];
}
function text(tree: any): string {
  if (typeof tree === 'string' || typeof tree === 'number') return String(tree);
  if (!tree) return '';
  if (Array.isArray(tree)) return tree.map(text).join(' ');
  return text(tree.props?.children);
}
function button(tree: any, label: string) {
  const found = nodes(tree).find(
    (n) => n.type === 'button' && text(n).includes(label),
  );
  assert.ok(found, `Missing button: ${label}`);
  return found.props;
}
function deferred() {
  let resolve!: (value: any) => void;
  const promise = new Promise<any>((r) => {
    resolve = r;
  });
  return { promise, resolve };
}
function tick() {
  return new Promise<void>((resolve) => setImmediate(resolve));
}

// Stub browser minimal: window, document (injeksi skrip), dan fetch.
// Perilaku skrip bisa diubah di tengah test untuk menguji tombol "Coba lagi".
function installBrowser(behavior: 'load' | 'error' | 'hang', fetchImpl: any) {
  const gis = { initializeCalls: [] as any[], renderButtonCalls: [] as any[] };
  const id = {
    initialize: (cfg: any) => {
      gis.initializeCalls.push(cfg);
    },
    renderButton: (parent: any, options: any) => {
      gis.renderButtonCalls.push({ parent, options });
    },
  };
  const appended: any[] = [];
  const state = { behavior };
  const win: any = {};
  const doc: any = {
    getElementById: () => null,
    createElement: () => ({ remove() {} }),
    head: {
      appendChild(script: any) {
        appended.push(script);
        if (state.behavior === 'load') {
          queueMicrotask(() => {
            win.google = { accounts: { id } };
            script.onload?.();
          });
        } else if (state.behavior === 'error') {
          queueMicrotask(() => script.onerror?.());
        }
        return script;
      },
    },
  };
  (globalThis as any).window = win;
  (globalThis as any).document = doc;
  (globalThis as any).fetch = fetchImpl;
  return { gis, appended, win, state };
}
function cleanupBrowser() {
  delete (globalThis as any).window;
  delete (globalThis as any).document;
  (globalThis as any).fetch = nativeFetch;
}

const WEB_CONFIG = {
  web_enabled: true,
  enabled: true,
  client_id: 'web-client-id.apps.googleusercontent.com',
};

function okResponse(user: any, newAccount = false) {
  return {
    ok: true,
    status: 200,
    json: async () => ({
      success: true,
      message: 'Login berhasil',
      data: { user, new_account: newAccount },
    }),
  };
}

// React memasang ref sebelum efek berjalan; tiru itu dengan mengisi ref
// yang ditemukan di pohon render (slot luar dulu, lalu kontainer GIS).
function attachRefs(tree: any, slotWidth = 360) {
  const refNodes = nodes(tree).filter((n) => n.props && n.props.ref);
  assert.equal(refNodes.length, 2, 'Expected slot ref and GIS container ref');
  refNodes[0].props.ref.current = { clientWidth: slotWidth };
  refNodes[1].props.ref.current = { innerHTML: '' };
  return refNodes[1].props.ref.current;
}

test('GIS initialize memakai client_id web, popup, tanpa auto_select; renderButton sesuai slot', async (t) => {
  const { gis, appended } = installBrowser('load', async () =>
    okResponse({ id: 1, role: 'reader' }),
  );
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  const container = attachRefs(h.render({ config: WEB_CONFIG }));
  await h.mountEffects();
  assert.equal(appended.length, 1);
  assert.equal(appended[0].src, 'https://accounts.google.com/gsi/client');
  assert.equal(appended[0].async, true);
  assert.equal(gis.initializeCalls.length, 1);
  const init = gis.initializeCalls[0];
  assert.equal(init.client_id, WEB_CONFIG.client_id);
  assert.equal(init.ux_mode, 'popup');
  assert.equal(init.auto_select, false);
  assert.equal(init.itp_support, true);
  assert.equal(typeof init.callback, 'function');
  assert.equal(gis.renderButtonCalls.length, 1);
  assert.equal(gis.renderButtonCalls[0].parent, container);
  const options = gis.renderButtonCalls[0].options;
  assert.equal(options.size, 'large');
  assert.equal(options.text, 'signin_with');
  assert.equal(options.logo_alignment, 'left');
  assert.equal(options.theme, 'outline');
  assert.equal(options.width, 360);
});

test('callback GIS pada login mengirim token dengan penanda signup false', async (t) => {
  const fetchCalls: any[] = [];
  const fetchImpl = async (url: string, init: any) => {
    fetchCalls.push({ url, init });
    return okResponse({ id: 7, role: 'reader', display_name: 'Zeta' });
  };
  const { gis } = installBrowser('load', fetchImpl);
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  attachRefs(h.render({ config: WEB_CONFIG }));
  await h.mountEffects();
  gis.initializeCalls[0].callback({
    credential: 'google-jwt-abc',
    select_by: 'user',
  });
  await tick();
  assert.equal(fetchCalls.length, 1);
  assert.equal(fetchCalls[0].url, '/api/auth/login');
  assert.equal(fetchCalls[0].init.method, 'POST');
  assert.equal(fetchCalls[0].init.credentials, 'same-origin');
  assert.equal(fetchCalls[0].init.headers['Content-Type'], 'application/json');
  assert.deepEqual(JSON.parse(fetchCalls[0].init.body), {
    id_token: 'google-jwt-abc',
    signup: false,
  });
});

test('callback GIS lama tidak dapat mendaftar setelah persetujuan dibatalkan', async (t) => {
  let requests = 0;
  const { gis } = installBrowser('load', async () => {
    requests++;
    return okResponse({ id: 7, role: 'reader' });
  });
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  attachRefs(h.render({ config: WEB_CONFIG, variant: 'signup', signupConsent: true }));
  await h.mountEffects();
  h.render({ config: WEB_CONFIG, variant: 'signup', signupConsent: false });
  gis.initializeCalls[0].callback({ credential: 'jwt-revoked-consent' });
  await tick();
  assert.equal(requests, 0);
});

test('sukses reader: setUser, setActiveMode, toast, dan redirect ke /', async (t) => {
  const user = { id: 7, role: 'reader', display_name: 'Zeta' };
  const { gis } = installBrowser('load', async () => okResponse(user));
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  attachRefs(h.render({ config: WEB_CONFIG }));
  await h.mountEffects();
  gis.initializeCalls[0].callback({ credential: 'jwt-reader' });
  await tick();
  assert.deepEqual(h.authCalls.setUser, [user]);
  assert.deepEqual(h.authCalls.setActiveMode, ['reader']);
  assert.deepEqual(h.routerCalls, ['/']);
  assert.equal(h.toasts.success.length, 1);
  assert.ok(h.toasts.success[0].includes('Welcome back, Zeta!'));
  assert.equal(h.toasts.error.length, 0);
});

test('sukses author: redirect ke /author/dashboard dengan mode author', async (t) => {
  const user = { id: 9, role: 'author', name: 'Kreator' };
  const { gis } = installBrowser('load', async () => okResponse(user));
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  attachRefs(h.render({ config: WEB_CONFIG }));
  await h.mountEffects();
  gis.initializeCalls[0].callback({ credential: 'jwt-author' });
  await tick();
  assert.deepEqual(h.authCalls.setUser, [user]);
  assert.deepEqual(h.authCalls.setActiveMode, ['author']);
  assert.deepEqual(h.routerCalls, ['/author/dashboard']);
});

const BACKEND_403_MESSAGE =
  'Email Google ini sudah dipakai akun dengan kata sandi. Silakan masuk dengan kata sandi lebih dulu, lalu tautkan Google dari menu Profil.';

test('403 email_requires_password: pesan backend tampil, tanpa redirect dan tanpa setUser', async (t) => {
  const fetchImpl = async () => ({
    ok: false,
    status: 403,
    json: async () => ({ success: false, message: BACKEND_403_MESSAGE }),
  });
  const { gis } = installBrowser('load', fetchImpl);
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  attachRefs(h.render({ config: WEB_CONFIG }));
  await h.mountEffects();
  gis.initializeCalls[0].callback({ credential: 'jwt-403' });
  await tick();
  assert.deepEqual(h.routerCalls, []);
  assert.deepEqual(h.authCalls.setUser, []);
  assert.deepEqual(h.toasts.error, [BACKEND_403_MESSAGE]);
  const tree = h.render({ config: WEB_CONFIG });
  assert.ok(text(tree).includes('Silakan masuk dengan kata sandi lebih dulu'));
  // Tombol GIS tetap tersedia supaya user bisa mencoba lagi setelah login password.
  assert.equal(h.toasts.success.length, 0);
});

test('403 tanpa pesan backend: fallback tetap menyuruh login password dulu', async (t) => {
  const fetchImpl = async () => ({
    ok: false,
    status: 403,
    json: async () => ({ success: false, code: 'email_requires_password' }),
  });
  const { gis } = installBrowser('load', fetchImpl);
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  attachRefs(h.render({ config: WEB_CONFIG }));
  await h.mountEffects();
  gis.initializeCalls[0].callback({ credential: 'jwt-403' });
  await tick();
  assert.deepEqual(h.routerCalls, []);
  assert.equal(h.toasts.error.length, 1);
  assert.ok(
    h.toasts.error[0].includes(
      'sign in with your email and password first',
    ),
  );
});

test('gagal jaringan: pesan retry generik, tanpa redirect', async (t) => {
  const fetchImpl = async () => {
    throw new Error('offline');
  };
  const { gis } = installBrowser('load', fetchImpl);
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  attachRefs(h.render({ config: WEB_CONFIG }));
  await h.mountEffects();
  gis.initializeCalls[0].callback({ credential: 'jwt-offline' });
  await tick();
  assert.deepEqual(h.routerCalls, []);
  assert.equal(h.toasts.error.length, 1);
  assert.ok(h.toasts.error[0].includes('Could not reach the authentication server'));
  assert.ok(h.toasts.error[0].includes('try again'));
});

test('5xx tanpa pesan: pesan retry generik server', async (t) => {
  const fetchImpl = async () => ({
    ok: false,
    status: 500,
    json: async () => ({ success: false, message: '' }),
  });
  const { gis } = installBrowser('load', fetchImpl);
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  attachRefs(h.render({ config: WEB_CONFIG }));
  await h.mountEffects();
  gis.initializeCalls[0].callback({ credential: 'jwt-500' });
  await tick();
  assert.deepEqual(h.routerCalls, []);
  assert.deepEqual(h.toasts.error, [
    'Server is experiencing issues. Please try again shortly.',
  ]);
});

for (const [label, config] of Object.entries({
  'enabled false': { enabled: false, client_id: 'web-id' },
  'web_enabled false': {
    web_enabled: false,
    enabled: true,
    client_id: 'web-id',
  },
  'client_id kosong': { web_enabled: true, enabled: true, client_id: '  ' },
  'config null': null,
  'config kosong': {},
})) {
  test(`config disabled (${label}): tidak ada kontrol GIS dan tidak ada injeksi skrip`, async (t) => {
    const { gis, appended } = installBrowser('load', async () =>
      okResponse({ id: 1 }),
    );
    t.after(cleanupBrowser);
    const h = harness(componentFile);
    assert.equal(h.render({ config }), null);
    await h.mountEffects();
    assert.equal(appended.length, 0);
    assert.equal(gis.initializeCalls.length, 0);
    assert.equal(gis.renderButtonCalls.length, 0);
  });
}

test('fallback backend lama: enabled true + client_id tetap menampilkan tombol', async (t) => {
  const { gis } = installBrowser('load', async () => okResponse({ id: 1 }));
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  const tree = h.render({
    config: { enabled: true, client_id: 'legacy-web-id' },
  });
  assert.ok(tree, 'Legacy config should render the slot');
  attachRefs(tree);
  await h.mountEffects();
  assert.equal(gis.initializeCalls.length, 1);
  assert.equal(gis.initializeCalls[0].client_id, 'legacy-web-id');
});

test('web_enabled true menjadi gate utama meski enabled false', async (t) => {
  const { gis } = installBrowser('load', async () => okResponse({ id: 1 }));
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  attachRefs(
    h.render({
      config: { enabled: false, web_enabled: true, client_id: 'web-id' },
    }),
  );
  await h.mountEffects();
  assert.equal(gis.initializeCalls.length, 1);
  assert.equal(gis.initializeCalls[0].client_id, 'web-id');
});

test('window.google sudah termuat: tidak menyuntik skrip lagi', async (t) => {
  const { gis, appended, win } = installBrowser('load', async () =>
    okResponse({ id: 1 }),
  );
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  attachRefs(h.render({ config: WEB_CONFIG }));
  // GIS sudah ada di window sebelum efek berjalan (mis. dimuat halaman lain).
  const preloaded = {
    initialize: (cfg: any) => {
      gis.initializeCalls.push(cfg);
    },
    renderButton: (parent: any, options: any) => {
      gis.renderButtonCalls.push({ parent, options });
    },
  };
  win.google = { accounts: { id: preloaded } };
  await h.mountEffects();
  assert.equal(appended.length, 0);
  assert.equal(gis.initializeCalls.length, 1);
});

test('skrip gagal dimuat: state error tanpa throw, login password tetap ada, retry berhasil', async (t) => {
  const fetchCalls: any[] = [];
  const fetchImpl = async (...args: any[]) => {
    fetchCalls.push(args);
    return okResponse({ id: 1 });
  };
  const { gis, appended, state } = installBrowser('error', fetchImpl);
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  attachRefs(h.render({ config: WEB_CONFIG }));
  await h.mountEffects();
  const tree = h.render({ config: WEB_CONFIG });
  assert.ok(text(tree).includes('Failed to load Google sign-in'));
  assert.ok(
    text(tree).includes('Email and password sign-in remains available'),
  );
  assert.equal(fetchCalls.length, 0);
  assert.equal(gis.initializeCalls.length, 0);
  // Retry: jaringan pulih, skrip berhasil dimuat, tombol GIS muncul.
  state.behavior = 'load';
  button(tree, 'Try again').onClick();
  await tick();
  assert.equal(appended.length, 2);
  assert.equal(gis.initializeCalls.length, 1);
  assert.equal(gis.renderButtonCalls.length, 1);
  const readyTree = h.render({ config: WEB_CONFIG });
  assert.ok(!text(readyTree).includes('Failed to load Google sign-in'));
});

test('popup dibatalkan (credential kosong): kembali idle tanpa error dan tanpa fetch', async (t) => {
  const fetchCalls: any[] = [];
  const fetchImpl = async (...args: any[]) => {
    fetchCalls.push(args);
    return okResponse({ id: 1 });
  };
  const { gis } = installBrowser('load', fetchImpl);
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  attachRefs(h.render({ config: WEB_CONFIG }));
  await h.mountEffects();
  gis.initializeCalls[0].callback({ credential: '' });
  gis.initializeCalls[0].callback({});
  await tick();
  assert.equal(fetchCalls.length, 0);
  assert.equal(h.toasts.error.length, 0);
  assert.equal(h.routerCalls.length, 0);
  const tree = h.render({ config: WEB_CONFIG });
  assert.ok(!text(tree).includes('Failed'));
  assert.ok(!text(tree).includes('Processing'));
});

test('double submit: dua callback saat exchange berjalan hanya menghasilkan satu fetch', async (t) => {
  const pending = deferred();
  let count = 0;
  const fetchImpl = () => {
    count++;
    return pending.promise;
  };
  const { gis } = installBrowser('load', fetchImpl);
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  attachRefs(h.render({ config: WEB_CONFIG }));
  await h.mountEffects();
  const callback = gis.initializeCalls[0].callback;
  callback({ credential: 'jwt-double' });
  callback({ credential: 'jwt-double' });
  const busyTree = h.render({ config: WEB_CONFIG });
  assert.ok(text(busyTree).includes('Processing Google sign-in...'));
  pending.resolve(okResponse({ id: 3, role: 'reader', name: 'Tiga' }));
  await tick();
  assert.equal(count, 1);
  assert.deepEqual(h.routerCalls, ['/']);
});

test('halaman login & register memakai komponen GIS tanpa anchor legacy /auth/google/url', () => {
  const loginSource = readFileSync(
    new URL('../app/login/page.tsx', import.meta.url),
    'utf8',
  );
  assert.ok(loginSource.includes('GoogleSignInButton'));
  assert.ok(loginSource.includes('readSafeNextPathFromLocation'));
  assert.ok(!loginSource.includes('/api/proxy/auth/google/url'));
  assert.ok(loginSource.includes('auth/google/config'));

  const registerSource = readFileSync(
    new URL('../app/register/page.tsx', import.meta.url),
    'utf8',
  );
  assert.ok(registerSource.includes('GoogleSignInButton'));
  assert.ok(registerSource.includes('auth/google/config'));
  assert.ok(registerSource.includes('variant="signup"'));
  assert.ok(registerSource.includes('preferredRole={role}'));
  assert.ok(registerSource.includes('readSafeNextPathFromLocation'));
});

test('GIS initialize hanya dipanggil sekali walau tema berubah dark/light; callback tetap aktif', async (t) => {
  const { gis } = installBrowser('load', async () =>
    okResponse({ id: 12, role: 'reader', name: 'Nova' }),
  );
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  attachRefs(h.render({ config: WEB_CONFIG }));
  await h.mountEffects();
  assert.equal(gis.initializeCalls.length, 1);
  assert.equal(gis.renderButtonCalls[0].options.theme, 'outline');

  h.setThemeDark(true);
  h.render({ config: WEB_CONFIG });
  await h.syncEffects();
  assert.equal(
    gis.initializeCalls.length,
    1,
    'GIS initialize tidak boleh dipanggil ulang',
  );
  assert.equal(gis.renderButtonCalls.length, 2);
  assert.equal(gis.renderButtonCalls[1].options.theme, 'filled_black');

  gis.initializeCalls[0].callback({ credential: 'jwt-after-theme' });
  await tick();
  assert.deepEqual(h.routerCalls, ['/']);
  assert.equal(h.refreshCalls.length, 1);
});

test('kontainer tombol GIS dirender tanpa display: none agar iframe selalu terukur valid', async (t) => {
  installBrowser('load', async () => okResponse({ id: 1 }));
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  const tree = h.render({ config: WEB_CONFIG });
  const refNodes = nodes(tree).filter((n) => n.props && n.props.ref);
  assert.equal(refNodes.length, 2);
  assert.notEqual(refNodes[1].props?.style?.display, 'none');
});

test('variant signup: renderButton memakai signup_with; akun baru reader ke /onboarding', async (t) => {
  const user = { id: 21, role: 'reader', name: 'Daftar Baru' };
  const { gis } = installBrowser('load', async () => okResponse(user, true));
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  attachRefs(
    h.render({
      config: WEB_CONFIG,
      variant: 'signup',
      signupConsent: true,
      preferredRole: 'reader',
    }),
  );
  await h.mountEffects();
  assert.equal(gis.renderButtonCalls[0].options.text, 'signup_with');
  gis.initializeCalls[0].callback({ credential: 'jwt-new-reader' });
  await tick();
  assert.deepEqual(h.authCalls.setUser, [user]);
  assert.deepEqual(h.authCalls.setActiveMode, ['reader']);
  assert.deepEqual(h.routerCalls, ['/onboarding']);
  assert.equal(h.refreshCalls.length, 1);
  assert.ok(h.toasts.success[0].includes('Google account created'));
});

test('register Google sebagai author (new_account: true): panggil /api/auth/switch-role lalu ke /onboarding', async (t) => {
  const fetchCalls: any[] = [];
  const baseUser = { id: 22, role: 'reader', name: 'Calon Author' };
  const promotedUser = { id: 22, role: 'author', name: 'Calon Author' };
  const fetchImpl = async (url: string, init: any) => {
    fetchCalls.push({ url, init });
    if (url === '/api/auth/login') {
      return okResponse(baseUser, true);
    }
    if (url === '/api/auth/switch-role') {
      return {
        ok: true,
        status: 200,
        json: async () => ({
          success: true,
          data: { user: promotedUser, role: 'author' },
        }),
      };
    }
    throw new Error(`Unexpected url: ${url}`);
  };
  const { gis } = installBrowser('load', fetchImpl);
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  attachRefs(
    h.render({
      config: WEB_CONFIG,
      variant: 'signup',
      signupConsent: true,
      preferredRole: 'author',
    }),
  );
  await h.mountEffects();
  gis.initializeCalls[0].callback({ credential: 'jwt-new-author' });
  await tick();
  assert.equal(fetchCalls.length, 2);
  assert.equal(fetchCalls[0].url, '/api/auth/login');
  assert.deepEqual(JSON.parse(fetchCalls[0].init.body), {
    id_token: 'jwt-new-author',
    signup: true,
    tos_accepted: true,
    age_confirmed: true,
  });
  assert.equal(fetchCalls[1].url, '/api/auth/switch-role');
  assert.deepEqual(JSON.parse(fetchCalls[1].init.body), { role: 'author' });
  assert.deepEqual(h.authCalls.setUser, [promotedUser]);
  assert.deepEqual(h.authCalls.setActiveMode, ['author']);
  assert.deepEqual(h.routerCalls, ['/onboarding']);
});

test('akun Google lama (new_account: false) lewat halaman /register: tidak memaksa switch-role', async (t) => {
  const fetchCalls: any[] = [];
  const existingUser = { id: 23, role: 'reader', name: 'User Lama' };
  const fetchImpl = async (url: string, init: any) => {
    fetchCalls.push({ url, init });
    return okResponse(existingUser, false);
  };
  const { gis } = installBrowser('load', fetchImpl);
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  attachRefs(
    h.render({
      config: WEB_CONFIG,
      variant: 'signup',
      signupConsent: true,
      preferredRole: 'author',
    }),
  );
  await h.mountEffects();
  gis.initializeCalls[0].callback({ credential: 'jwt-existing' });
  await tick();
  assert.equal(fetchCalls.length, 1);
  assert.deepEqual(h.authCalls.setActiveMode, ['reader']);
  assert.deepEqual(h.routerCalls, ['/']);
});

test('?next= valid dipakai untuk redirect dan open redirect berbahaya ditolak', async (t) => {
  const user = { id: 30, role: 'reader', name: 'Tamu' };
  const { gis } = installBrowser('load', async () => okResponse(user, false));
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  const { resolveSafeNextPath } = h.exports;
  assert.equal(
    resolveSafeNextPath('/author/series?tab=1'),
    '/author/series?tab=1',
  );
  assert.equal(resolveSafeNextPath('//evil.com'), null);
  assert.equal(resolveSafeNextPath('https://evil.com/phish'), null);
  assert.equal(resolveSafeNextPath('/login'), null);
  assert.equal(resolveSafeNextPath('/login/?tab=1'), null);
  assert.equal(resolveSafeNextPath('/api'), null);
  assert.equal(resolveSafeNextPath('/register?foo=1'), null);

  attachRefs(
    h.render({
      config: WEB_CONFIG,
      nextPath: '/author/series?sync=classic-playground',
    }),
  );
  await h.mountEffects();
  gis.initializeCalls[0].callback({ credential: 'jwt-next' });
  await tick();
  assert.deepEqual(h.routerCalls, ['/author/series?sync=classic-playground']);
});

test('header COOP same-origin-allow-popups terpasang dan BFF /api/auth/login meneruskan new_account', () => {
  const nextConfig = readFileSync(
    new URL('../next.config.ts', import.meta.url),
    'utf8',
  );
  assert.ok(nextConfig.includes('Cross-Origin-Opener-Policy'));
  assert.ok(nextConfig.includes('same-origin-allow-popups'));

  const loginRoute = readFileSync(
    new URL('../app/api/auth/login/route.ts', import.meta.url),
    'utf8',
  );
  assert.ok(loginRoute.includes('new_account'));
});

test('mode link mem-POST ke /api/proxy/auth/google/link tanpa redirect auth dan memanggil onLinked', async (t) => {
  const fetchCalls: any[] = [];
  const linkedEmails: Array<string | undefined> = [];
  const fetchImpl = async (url: string, init: any) => {
    fetchCalls.push({ url, init });
    return {
      ok: true,
      status: 200,
      json: async () => ({
        success: true,
        message: 'Akun Google berhasil ditautkan',
        data: { linked: true, email: 'pembaca@gmail.com' },
      }),
    };
  };
  const { gis } = installBrowser('load', fetchImpl);
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  attachRefs(
    h.render({
      config: WEB_CONFIG,
      variant: 'continue',
      mode: 'link',
      onLinked: (email?: string) => linkedEmails.push(email),
    }),
  );
  await h.mountEffects();
  gis.initializeCalls[0].callback({ credential: 'jwt-link' });
  await tick();
  assert.equal(fetchCalls.length, 1);
  assert.equal(fetchCalls[0].url, '/api/proxy/auth/google/link');
  assert.deepEqual(linkedEmails, ['pembaca@gmail.com']);
  assert.deepEqual(h.routerCalls, []);
  assert.deepEqual(h.authCalls.setUser, []);
  assert.equal(h.toasts.success.length, 1);
});

test('login Google 403 signup_required menampilkan tombol CTA ke /register sambil mempertahankan ?next=', async (t) => {
  const { gis } = installBrowser('load', async () => ({
    ok: false,
    status: 403,
    json: async () => ({
      success: false,
      code: 'signup_required',
      message: 'This Google account is not registered yet. Please create an account on the sign-up page.',
    }),
  }));
  t.after(cleanupBrowser);
  const h = harness(componentFile);
  attachRefs(h.render({ config: WEB_CONFIG, variant: 'signin', nextPath: '/series/99' }));
  await h.mountEffects();
  gis.initializeCalls[0].callback({ credential: 'jwt-unregistered' });
  await tick();
  const tree = h.render({ config: WEB_CONFIG, variant: 'signin', nextPath: '/series/99' });
  const cta = button(tree, en.auth.googleGoToSignupCta);
  cta.onClick();
  assert.deepEqual(h.routerCalls, ['/register?next=%2Fseries%2F99']);
});

test('/register menampilkan gerbang daftar Google sebelum persetujuan dicentang', () => {
  const registerSource = readFileSync(
    new URL('../app/register/page.tsx', import.meta.url),
    'utf8',
  );
  assert.ok(registerSource.includes('resolveWebClientId(googleConfig)'));
  assert.ok(registerSource.includes('googleConsentGateBtn'));
  assert.ok(registerSource.includes('googleConsentGateHint'));
});
