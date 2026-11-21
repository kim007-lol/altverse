// Run: node --test web_app/components/reader/modern-phone-player.test.cjs
// Dependency-free shallow hook harness: execute the real TSX and handlers while
// replacing browser/network boundaries. No DOM, server, or production requests.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require('typescript');
const React = require('react');

const root = path.resolve(__dirname, '../..');
const playerFile = path.join(__dirname, 'modern-phone-player.tsx');
const canonicalFile = path.join(__dirname, 'modern-story-player.tsx');
const studioFile = path.join(root, 'app/author/episodes/[id]/modern-studio/page.tsx');
const studioHook = path.join(root, 'components/studio/modern/use-modern-document.ts');
const canonicalStudio = path.join(root, 'components/studio/modern/modern-studio.tsx');
const compiled = new Map();
function compile(file) {
  if (!compiled.has(file)) compiled.set(file, ts.transpileModule(fs.readFileSync(file, 'utf8'), {
    fileName: file,
    compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.React, esModuleInterop: true },
  }).outputText);
  return compiled.get(file);
}

function harness(file = playerFile, saved = {}, apiOverrides = {}, injectedModules = {}) {
  const slots = [];
  let cursor = 0, pending = [], dirty = false, tree, component, props;
  const stored = new Map(Object.entries(saved));
  const writes = [];
  const navigation = { href: '/author/episodes/7/modern-studio' };
  const history = { length: 1, calls: 0, back() { this.calls++; } };
  const storage = {
    getItem: (key) => stored.get(key) ?? null,
    setItem: (key, value) => { writes.push(key); stored.set(key, value); },
    removeItem: (key) => stored.delete(key),
  };
  const same = (a, b) => a && b && a.length === b.length && a.every((v, i) => Object.is(v, b[i]));
  const hooks = {
    ...React,
    useState(initial) {
      const index = cursor++;
      if (!(index in slots)) slots[index] = typeof initial === 'function' ? initial() : initial;
      return [slots[index], (next) => {
        const value = typeof next === 'function' ? next(slots[index]) : next;
        if (!Object.is(value, slots[index])) { slots[index] = value; dirty = true; }
      }];
    },
    useRef(initial) {
      const index = cursor++;
      return slots[index] ??= { current: initial };
    },
    useMemo(factory, deps) {
      const index = cursor++;
      if (!slots[index] || !same(slots[index].deps, deps)) slots[index] = { deps, value: factory() };
      return slots[index].value;
    },
    useCallback(callback, deps) {
      return hooks.useMemo(() => callback, deps);
    },
    useEffect(effect, deps) {
      const index = cursor++;
      if (!slots[index] || !same(slots[index].deps, deps)) {
        const previous = slots[index];
        slots[index] = { deps };
        pending.push(() => { previous?.cleanup?.(); slots[index].cleanup = effect(); });
      }
    },
  };
  const noNetwork = () => { throw new Error('Network access forbidden in regression tests'); };
  const modules = {
    react: hooks,
    'lucide-react': new Proxy({}, { get: (_, key) => String(key) }),
    sonner: { toast: { success() {}, info() {}, error() {} } },
    '@/lib/api-client': {
      apiGet: noNetwork, apiPost: noNetwork, apiPut: noNetwork, apiPatch: noNetwork,
      parseJsonSafe: (value, fallback) => typeof value === 'string' ? JSON.parse(value) : value || fallback,
      resolveMediaUrl: (value) => value || '',
      safeCssUrl: (value) => (value ? `url("${value}")` : 'none'),
      ...apiOverrides,
    },
    '@/components/reader/app-icons': { AppIcon: 'AppIcon' },
    './app-icons': { AppIcon: 'AppIcon' },
    './modern-story-player.module.css': { __esModule: true, default: new Proxy({}, { get: (_, key) => key }) },
    './modern-story-player': { ModernStoryPlayer: 'ModernStoryPlayer' },
    '@/components/reader/modern-phone-player': { ModernPhonePlayer: 'ModernPhonePlayer', IosRealIcon: 'IosRealIcon' },
    '@/components/layout/app-shell': { AppShell: 'AppShell' },
    '@/components/shared/episode-music-panel': { EpisodeMusicPanel: 'EpisodeMusicPanel' },
    '@/components/studio/ai/ai-story-partner': { AIStoryPartner: 'AIStoryPartner' },
    '@/lib/error-helper': { formatApiErrorMessage: String },
    '@/lib/theme-store': { useThemeStore: (select) => select({ tokens: {} }) },
    '@/lib/auth-store': { useAuthStore: (select) => {
      const state = { user: { id: "author" }, isInitialized: true };
      return select ? select(state) : state;
    } },
    'next/navigation': {
      useParams: () => ({ id: '7' }),
      useSearchParams: () => new URLSearchParams('seriesId=9'),
      useRouter: () => ({ push: noNetwork, back: noNetwork }),
    },
    ...injectedModules,
  };
  function load(sourceFile) {
    const exports = {};
    vm.runInNewContext(compile(sourceFile), {
      exports,
      require(name) {
        if (name === '@/lib/au-schema') return load(path.join(root, 'lib/au-schema.ts'));
        if ([studioHook, canonicalFile, canonicalStudio].includes(file) && name.startsWith('@/lib/modern-')) return load(path.join(root, name.slice(2) + '.ts'));
        if ([studioHook, canonicalFile, canonicalStudio].includes(file) && name.startsWith('./') && name.endsWith('.ts')) return load(path.resolve(path.dirname(sourceFile), name));
        if (name.endsWith('.json')) return JSON.parse(fs.readFileSync(path.resolve(path.dirname(sourceFile), name), 'utf8'));
        assert.ok(name in modules, `unmocked import: ${name}`);
        return modules[name];
      },
      window: { localStorage: storage, location: navigation, history, setTimeout: () => 1, clearTimeout() {}, addEventListener() {}, removeEventListener() {} },
      localStorage: storage,
      URL,
      setTimeout: () => 1,
      clearTimeout() {},
      setInterval: () => 1,
      clearInterval() {},
      console,
    }, { filename: sourceFile });
    return exports;
  }
  const exports = load(file);
  component = exports.LegacyModernPhonePlayer || exports.ModernPhonePlayer || exports.ModernStoryPlayer || exports.ModernStudio || (exports.useModernDocument && ((input) => exports.useModernDocument(input?.episodeId ?? 7, input?.userId ?? "author"))) || exports.default().props.children.type;
  function render(nextProps = props) {
    props = nextProps;
    for (let pass = 0; pass < 10; pass++) {
      cursor = 0; pending = []; dirty = false;
      tree = component(props);
      // Studio fetching is outside these regressions; never execute its effects.
      if ([playerFile, studioHook, canonicalFile].includes(file)) pending.forEach((effect) => effect());
      if (!dirty) return tree;
    }
    throw new Error('Hook render did not settle');
  }
  return { render, get tree() { return tree; }, navigation, history, stored, writes };
}

function nodes(tree) {
  if (Array.isArray(tree)) return tree.flatMap(nodes);
  if (!tree || typeof tree !== 'object') return [];
  return [tree, ...nodes(tree.props?.children)];
}
function text(tree) {
  if (Array.isArray(tree)) return tree.map(text).join('');
  if (tree == null || typeof tree === 'boolean') return '';
  return typeof tree === 'object' ? text(tree.props?.children) : String(tree);
}
function click(h, label) {
  const button = nodes(h.tree).find((n) => n.type === 'button' && text(n) === label);
  assert.ok(button, `button not found: ${label}`);
  button.props.onClick();
  h.render();
}
const script = { checkpoints: [{ title: 'Checkpoint 1', scenes: [{ text: 'First' }, { text: 'Second' }] }] };
const xPosts = [];
const config = (pin, extra = {}) => ({ passcode: pin, x_posts: xPosts, ...extra });
const playerProps = (pin, extra = {}) => ({ seriesId: 9, episodeId: 7, isTestRig: true, phoneConfig: config(pin), auScript: script, ...extra });
const pinVisible = (h) => text(h.tree).includes('Masukkan Kode Sandi');
function unlock(h, pin) {
  click(h, 'Swipe up to open');
  assert.ok(pinVisible(h));
  for (const digit of pin) click(h, digit);
  assert.equal(pinVisible(h), false);
}

for (const nested of [false, true]) test(`late-loaded ${nested ? 'device' : 'flat'} PIN locks the already mounted test rig`, () => {
  const h = harness();
  h.render(playerProps(''));
  h.render(playerProps('', { phoneConfig: config('', nested ? { device: { passcode: '1234' } } : { passcode: '1234' }) }));
  click(h, 'Swipe up to open');
  assert.equal(pinVisible(h), true, 'loaded PIN must not inherit the initial unlocked state');
  assert.equal(h.writes.length, 0, 'test rig must not persist reader progress');
});

test('changed PIN relocks an unlocked preview; unrelated story edits do not', () => {
  const h = harness();
  h.render(playerProps('1234'));
  unlock(h, '1234');
  const edited = playerProps('1234', { phoneConfig: config('1234', { city: 'Bandung' }), auScript: { ...script } });
  h.render(edited);
  assert.equal(text(h.tree).includes('Swipe up to open'), false, 'ordinary edits must not reset the screen');
  h.render({ ...edited, phoneConfig: config('5678') });
  assert.ok(text(h.tree).includes('Swipe up to open'), 'changed PIN must return to lockscreen');
  unlock(h, '5678');
});

test('changed PIN clears partial digits, and removing the PIN restores no-PIN access', () => {
  const h = harness();
  h.render(playerProps('1234'));
  click(h, 'Swipe up to open');
  click(h, '1');
  h.render(playerProps('5678'));
  unlock(h, '5678');
  h.render(playerProps(''));
  click(h, 'Swipe up to open');
  assert.equal(pinVisible(h), false);
});

test('preview identity change relocks even when the PIN stays the same', () => {
  const h = harness();
  h.render(playerProps('1234'));
  unlock(h, '1234');
  h.render(playerProps('1234', { episodeId: 8 }));
  click(h, 'Swipe up to open');
  assert.equal(pinVisible(h), true);
});

test('production hydration and progress survive configuration/story edits', () => {
  const key = 'au_modern_state_9_7';
  const saved = { screen: 'messages', unlockedPin: true, activeCheckpointIdx: 0, revealedCount: 2, unlockedNotes: ['note-1'], selectedReplyByScene: { 0: 'yes' }, isDarkAppearance: false };
  const h = harness(playerFile, { [key]: JSON.stringify(saved) });
  h.render(playerProps('1234', { isTestRig: false }));
  h.render(playerProps('5678', { isTestRig: false, auScript: { ...script } }));
  assert.deepEqual(JSON.parse(h.stored.get(key)), saved);
});

test('custom passcode clue remains visible without exposing the PIN', () => {
  const h = harness();
  h.render(playerProps('1234', { phoneConfig: config('1234', { passcode_clue: 'Tanggal pertemuan pertama' }) }));
  click(h, 'Swipe up to open');
  assert.ok(text(h.tree).includes('Tanggal pertemuan pertama'));
  assert.equal(text(h.tree).includes('PIN: 1234'), false);
});

test('canonical reader ignores a saved PIN unlock and installs the verified reader document', async () => {
  const key = 'altverse_modern_graph_author_9_7';
  const saved = { [key]: JSON.stringify({ screen: 'home', pin_unlocked: true, flow_state: {} }) };
  const readerDocument = {
    format_version: 2,
    phone: { format_version: 2, has_passcode: true, passcode_length: 4, device: { frame: 'iphone', has_passcode: true, passcode_length: 4 } },
    script: { format_version: 2, flow: { start: 'start', scenes: [{ id: 'start', type: 'chat', messages: [{ text: 'Cerita terbuka' }] }] } },
  };
  let request;
  let installed;
  const h = harness(canonicalFile, saved, {
    apiPost: async (path, body) => {
      request = { path, body };
      return { success: true, data: { valid: true, reader_document: readerDocument } };
    },
  });
  h.render({
    phoneConfig: { format_version: 2, has_passcode: true, passcode_length: 4, device: { frame: 'iphone', has_passcode: true, passcode_length: 4 } },
    auScript: {},
    seriesId: 9,
    episodeId: 7,
    onReaderDocumentLoaded: (doc) => { installed = doc; },
  });
  assert.ok(text(h.tree).includes('Buka ponsel'), 'stale local unlock must not expose an empty home screen');
  const open = nodes(h.tree).find((n) => n.type === 'button' && text(n).startsWith('Buka ponsel'));
  open.props.onClick();
  h.render();
  assert.ok(text(h.tree).includes('Masukkan PIN cerita'));
  for (const digit of ['1', '2', '3', '4']) click(h, digit);
  await new Promise(setImmediate);
  assert.deepEqual(JSON.parse(JSON.stringify(request)), {
    path: 'reader/series/9/verify-passcode',
    body: { passcode: '1234', episode_id: 7 },
  });
  assert.equal(installed, readerDocument);
  h.render();
  assert.equal(text(h.tree).includes('Masukkan PIN cerita'), false);
  assert.equal(JSON.parse(h.stored.get(key)).flow_state.scene_id, 'start');
  h.render({
    phoneConfig: { format_version: 2, has_passcode: true, passcode_length: 4 },
    auScript: {},
    seriesId: 9,
    episodeId: 8,
  });
  assert.equal(text(h.tree).includes('Cerita terbuka'), false);
  nodes(h.tree).find((n) => n.type === 'button' && text(n).startsWith('Buka ponsel')).props.onClick();
  h.render();
  assert.ok(text(h.tree).includes('Masukkan PIN cerita'), 'a new episode cannot reuse the previous verified document');
});

test('protected legacy reader loads its story only after verifying the episode PIN', async () => {
  const key = 'au_modern_state_9_7';
  const phone = config('', { has_passcode: true, passcode_length: 4 });
  const characters = [{ id: 'reader-character' }];
  const requests = [];
  const h = harness(playerFile, { [key]: JSON.stringify({ screen: 'homescreen', unlockedPin: true }) }, {
    apiPost: async (path, body) => {
      requests.push({ path, body });
      return { success: true, data: requests.length === 1
        ? { valid: true }
        : { valid: true, phone_config: phone, characters, au_script: script } };
    },
  });
  let loaded;
  h.render(playerProps('', {
    isTestRig: false,
    legacyPasscodeRequired: true,
    auScript: {},
    phoneConfig: phone,
    onLegacyStoryLoaded: (body) => { loaded = body; },
  }));
  click(h, 'Swipe up to open');
  assert.ok(pinVisible(h));
  for (const digit of '1234') click(h, digit);
  await new Promise(setImmediate);
  h.render();
  assert.ok(pinVisible(h), 'a valid flag alone cannot unlock a protected legacy story');
  for (const digit of '1234') click(h, digit);
  await new Promise(setImmediate);
  h.render();
  assert.equal(pinVisible(h), false);
  assert.deepEqual(JSON.parse(JSON.stringify(requests[1])), {
    path: 'reader/series/9/verify-passcode', body: { passcode: '1234', episode_id: 7 },
  });
  assert.deepEqual(JSON.parse(JSON.stringify(loaded)), { phone, script, characters });
});

test('canonical metadata-only reader stays locked when verification omits the document', async () => {
  const h = harness(canonicalFile, {}, {
    apiPost: async () => ({ success: true, data: { valid: true } }),
  });
  h.render({
    phoneConfig: { has_passcode: true, passcode_length: 4 },
    auScript: {},
    seriesId: 9,
    episodeId: 7,
  });
  nodes(h.tree).find((n) => n.type === 'button' && text(n).startsWith('Buka ponsel')).props.onClick();
  h.render();
  for (const digit of ['1', '2', '3', '4']) click(h, digit);
  await new Promise(setImmediate);
  h.render();
  assert.ok(text(h.tree).includes('Masukkan PIN cerita'));
  assert.ok(text(h.tree).includes('Cerita belum berhasil dimuat'));
});

test('preview exit callback preserves the author document and route', () => {
  const draft = { phone: config('9876'), script };
  const before = JSON.stringify(draft);
  let activeStep = 'try';
  const player = harness();
  player.render({ ...playerProps('9876'), phoneConfig: draft.phone, auScript: draft.script, onBack: () => { activeStep = 'write'; } });
  click(player, 'Keluar Cerita');
  assert.equal(activeStep, 'write');
  assert.equal(JSON.stringify(draft), before);
  assert.equal(player.navigation.href, '/author/episodes/7/modern-studio');
});

test('reader exit prefers onBack, then series, history, and safe home fallback', () => {
  let calls = 0;
  const h = harness();
  h.render(playerProps('', { onBack: () => calls++ }));
  click(h, 'Keluar Cerita');
  assert.equal(calls, 1);
  assert.equal(h.navigation.href, '/author/episodes/7/modern-studio');
  h.render(playerProps(''));
  click(h, 'Keluar Cerita');
  assert.equal(h.navigation.href, '/series/9');
  h.render(playerProps('', { seriesId: undefined }));
  h.history.length = 2;
  click(h, 'Keluar Cerita');
  assert.equal(h.history.calls, 1);
  h.history.length = 1;
  click(h, 'Keluar Cerita');
  assert.equal(h.navigation.href, '/');
});

test('production hydration falls back to remote au-progress when localStorage is empty', async () => {
  let requestedPath = '';
  const h = harness(playerFile, {}, {
    apiGet: (p) => {
      requestedPath = p;
      return Promise.resolve({
        data: {
          au_state: {
            phone_screen: 'messages',
            pin_unlocked: true,
            checkpoint_idx: 0,
            revealed_messages: 2,
            unlocked_notes: ['note-remote'],
          },
        },
      });
    },
  });
  h.render(playerProps('1234', { isTestRig: false }));
  await Promise.resolve();
  h.render(playerProps('1234', { isTestRig: false }));
  assert.equal(requestedPath, 'reader/series/9/episodes/7/au-progress?by=id');
  const persisted = JSON.parse(h.stored.get('au_modern_state_9_7'));
  assert.equal(persisted.screen, 'messages');
  assert.equal(persisted.unlockedPin, true);
  assert.equal(persisted.revealedCount, 2);
  assert.deepEqual(persisted.unlockedNotes, ['note-remote']);
});

test('canonical studio validation rejects invalid PIN before saving', async () => {
  const { normalizeModernDocument, validateModernDocument } = await import('../../lib/modern-document.ts');
  for (const passcode of ['12ab', '123', '123456789']) {
    const draft = normalizeModernDocument({ phone: { format_version: 2, device: { passcode } }, script: { format_version: 2 } });
    assert.ok(validateModernDocument(draft).length > 0);
  }
});

test('publish preparation rejects a draft edited while saving and retains the newer local content', async () => {
  const { normalizeModernDocument } = await import('../../lib/modern-document.ts');
  const document = normalizeModernDocument({
    phone: { format_version: 2 },
    script: { format_version: 2, flow: { scenes: [{ id: "intro", type: "chat", text: "Pembuka" }] } },
  });
  let confirmed = { success: true, statusCode: 200, data: { document, revision: 0 } };
  let complete;
  const h = harness(studioHook, {}, {
    apiGet: async () => confirmed,
    apiPut: (_endpoint, { document: saved, expected_revision }) => new Promise((resolve) => {
      complete = () => {
        confirmed = { success: true, statusCode: 200, data: { document: saved, revision: expected_revision + 1 } };
        resolve(confirmed);
      };
    }),
  });
  h.render();
  await new Promise(setImmediate);
  let studio = h.render();
  assert.equal(studio.revision, 0);
  const publishing = studio.save(true);
  studio.change({ ...studio.document, phone: { ...studio.document.phone, meta: { title: "Judul baru" } } });
  complete();
  assert.equal(await publishing, null);
  studio = h.render();
  assert.equal(studio.revision, 1);
  assert.equal(studio.document.phone.meta.title, "Judul baru");
  assert.match(h.stored.get("altverse_modern_draft_author_7_v2"), /Judul baru/);
  const retry = studio.save(true);
  complete();
  assert.equal(await retry, 2);
});

test('publish preparation stops on cross-device revision changes and quota errors preserve the actual limit', async () => {
  const { normalizeModernDocument } = await import('../../lib/modern-document.ts');
  const document = normalizeModernDocument({
    phone: { format_version: 2 },
    script: { format_version: 2, flow: { scenes: [{ id: "intro", type: "chat", text: "Pembuka" }] } },
  });
  let response = { success: true, statusCode: 200, data: { document, revision: 0 } };
  let savingResponse;
  const h = harness(studioHook, {}, {
    apiGet: async () => response,
    apiPut: async () => savingResponse,
  });
  h.render();
  await new Promise(setImmediate);
  const studio = h.render();
  const message = "Akun gratis dibatasi maksimal 15 adegan per episode AU Modern. Aktifkan Author Pro untuk adegan tanpa batas.";
  savingResponse = { success: false, statusCode: 403, message };
  assert.equal(await studio.save(true), null);
  assert.equal(h.render().error, message);
  savingResponse = { success: true, statusCode: 200, data: { document, revision: 1 } };
  response = { success: true, statusCode: 200, data: { document, revision: 2 } };
  assert.equal(await studio.save(true), null);
  assert.equal(h.render().conflict, true);
  assert.match(h.render().error, /perangkat lain/);
});

test('AI draft adoption installs the confirmed server revision and clears native undo recovery', async () => {
  const { normalizeModernDocument } = await import('../../lib/modern-document.ts');
  const document = normalizeModernDocument({phone: {format_version: 2}, script: {format_version: 2, flow: {scenes: [{id: 'intro', type: 'chat', text: 'Pembuka'}]}}});
  let response = {success: true, statusCode: 200, data: {document, revision: 2}};
  const h = harness(studioHook, {}, {apiGet: async () => response, apiPut: async () => response});
  h.render(); await new Promise(setImmediate);
  let studio = h.render();
  studio.change({...studio.document, phone: {...studio.document.phone, meta: {title: 'Sebelum AI'}}});
  response = {success: true, statusCode: 200, data: {document: h.render().document, revision: 3}};
  assert.equal(await h.render().save(), 3);
  assert.equal(h.render().hasLocalChanges(), false);
  const fromAI = normalizeModernDocument({...document, phone: {...document.phone, meta: {title: 'Draf AI terkonfirmasi'}}});
  response = {success: true, statusCode: 200, data: {document: fromAI, revision: 4}};
  assert.equal(await h.render().reloadFromAI(), true);
  studio = h.render();
  assert.equal(studio.revision, 4);
  assert.equal(studio.document.phone.meta.title, 'Draf AI terkonfirmasi');
  assert.equal(studio.canUndo, false);
  assert.equal(studio.canRedo, false);
  assert.equal(studio.hasLocalChanges(), false);
  assert.equal(h.stored.has('altverse_modern_draft_author_7_v2'), false);
});

test('AI draft adoption preserves edits made before or during its server fetch', async () => {
  const { normalizeModernDocument } = await import('../../lib/modern-document.ts');
  const document = normalizeModernDocument({phone: {format_version: 2}, script: {format_version: 2, flow: {scenes: [{id: 'intro', type: 'chat', text: 'Pembuka'}]}}});
  let get = async () => ({success: true, statusCode: 200, data: {document, revision: 2}});
  const h = harness(studioHook, {}, {apiGet: (...args) => get(...args)});
  h.render(); await new Promise(setImmediate);
  let resolve;
  get = () => new Promise(done => {resolve = done;});
  const loading = h.render().reloadFromAI();
  let studio = h.render();
  studio.change({...studio.document, phone: {...studio.document.phone, meta: {title: 'Tulisan lokal terbaru'}}});
  resolve({success: true, statusCode: 200, data: {document, revision: 3}});
  assert.equal(await loading, false);
  studio = h.render();
  assert.equal(studio.document.phone.meta.title, 'Tulisan lokal terbaru');
  assert.equal(studio.revision, 2);
  assert.equal(studio.conflict, true);
  assert.match(studio.error, /saat hasil AI dimuat/);
  assert.match(h.stored.get('altverse_modern_draft_author_7_v2'), /Tulisan lokal terbaru/);
  assert.equal(await studio.reloadFromAI(), false);
  assert.equal(h.render().document.phone.meta.title, 'Tulisan lokal terbaru');
});

test('late conflict resolution cannot install a different episode draft', async () => {
  const { normalizeModernDocument } = await import('../../lib/modern-document.ts');
  const doc = (label) => normalizeModernDocument({phone: {format_version: 2, meta: {title: label}}, script: {format_version: 2, flow: {scenes: []}}});
  let deferred=false,complete;const options=[];
  const h=harness(studioHook,{}, {apiGet:async(path,_params,opts)=>{options.push(opts);if(deferred&&path.includes('/7/modern-studio'))return new Promise(resolve=>{complete=resolve;});return{success:true,data:{revision:2,document:doc(path.includes('/8/')?'Episode8':'Episode7')}};}});
  h.render();await new Promise(setImmediate);deferred=true;const pending=h.render().resolveConflict(false);
  h.render({episodeId:8});await new Promise(setImmediate);complete({success:true,data:{revision:99,document:doc('OLD EPISODE PRIVATE DRAFT')}});await pending;
  const studio=h.render({episodeId:8});assert.equal(studio.document.phone.meta.title,'Episode8');assert.equal(studio.revision,2);assert.ok(options.some(value=>value?.allowStaleFallback===false));
});

test('conflict resolution preserves edits typed while the account draft loads',async()=>{
  const {normalizeModernDocument}=await import('../../lib/modern-document.ts');
  const document=normalizeModernDocument({phone:{format_version:2},script:{format_version:2,flow:{scenes:[]}}});let get=async()=>({success:true,data:{document,revision:2}}),complete;
  const h=harness(studioHook,{}, {apiGet:(...args)=>get(...args)});h.render();await new Promise(setImmediate);get=()=>new Promise(resolve=>{complete=resolve;});const pending=h.render().resolveConflict(false);
  const studio=h.render();studio.change({...studio.document,phone:{...studio.document.phone,meta:{title:'Latest local edit'}}});complete({success:true,data:{document,revision:3}});await pending;
  assert.equal(h.render().document.phone.meta?.title,'Latest local edit');assert.equal(h.render().conflict,true);assert.match(h.render().error,/saat versi akun dimuat/);
});

test('canonical reader keeps locked apps locked after phone unlock and hidden apps have no home entries', () => {
  const h = harness(canonicalFile);
  const phoneConfig = {
    format_version: 2,
    device: { chat_app: "whatsapp", home_screen: { apps: ["chat", "notes"], dock: ["browser"], hidden: [], widgets: ["weather"] } },
    app_status: { notes: "hidden", safari: "hidden", messages: "locked", weather: "hidden" },
  };
  const auScript = { format_version: 2, flow: { scenes: [{ id: "intro", type: "chat", text: "Mulai" }] } };
  h.render({ phoneConfig, auScript, isTestRig: true });
  const unlock = nodes(h.tree).find((n) => n.type === "button" && text(n).startsWith("Buka ponsel"));
  assert.ok(unlock);
  unlock.props.onClick();
  h.render();
  const homeNodes = nodes(h.tree);
  assert.equal(homeNodes.some((n) => n.type === "AppIcon" && n.props.appKey === "notes"), false);
  assert.equal(homeNodes.some((n) => n.type === "AppIcon" && n.props.appKey === "browser"), false);
  const icon = homeNodes.find((n) => n.type === "button" && n.props.title === "WhatsApp (terkunci)");
  assert.ok(icon);
  icon.props.onClick();
  h.render();
  assert.ok(text(h.tree).includes("WhatsApp terkunci."));
  assert.equal(text(h.tree).includes("Lanjutkan cerita"), true);
});

test('canonical reader chrome labels navigation and uses contact name inside chat', () => {
  const h = harness(canonicalFile);
  h.render({
    episodeTitle: 'Episode 1: Pesan yang tertinggal',
    phoneConfig: {
      format_version: 2,
      device: { chat_app: 'imessage' },
      characters: { companion: { id: 'juno', name: 'Juno' } },
    },
    auScript: { format_version: 2, flow: { start: 'chat', scenes: [{ id: 'chat', type: 'chat', title: 'Percakapan privat', contact: 'juno', text: 'Halo' }] } },
  });
  const navigation = nodes(h.tree).find(n => n.props?.role === 'toolbar');
  assert.equal(navigation.props['aria-label'], 'Navigasi pembaca');
  assert.ok(nodes(navigation).some(n => n.type === 'button' && n.props['aria-label'] === 'Keluar cerita'));
  assert.ok(text(navigation).includes('Episode 1: Pesan yang tertinggal'));
  nodes(h.tree).find(n => n.type === 'button' && text(n).startsWith('Buka ponsel')).props.onClick();
  h.render();
  click(h, 'Lanjutkan cerita');
  const header = nodes(h.tree).find(n => n.props?.className === 'toolbar');
  assert.ok(text(header).includes('Juno'), text(header));
  assert.ok(text(header).includes('Messages'));
  assert.equal(text(header).includes('poin'), false);
  assert.equal(nodes(h.tree).find(n => n.props?.['aria-label'] === 'Home').props.style.color, 'var(--p-ink)');
});

test('publish sends the confirmed draft revision and blocks duplicate clicks before React renders', async () => {
  const { normalizeModernDocument } = await import('../../lib/modern-document.ts');
  const calls = [];
  let complete;
  let saveMode;
  const studio = {
    document: normalizeModernDocument({
      phone: { format_version: 2 },
      script: { format_version: 2, flow: { scenes: [{ id: "intro", type: "chat", text: "Pembuka" }] } },
    }),
    save: (forPublish) => { saveMode = forPublish; return new Promise((resolve) => { complete = resolve; }); },
    markPublishConflict() {},
  };
  const h = harness(canonicalStudio, {}, {
    apiPost: async (...args) => { calls.push(args); return { success: true, statusCode: 204 }; },
  }, {
    "./use-modern-document": { useModernDocument: () => studio },
    "./detail-editor": { DetailEditor: "DetailEditor", CastEditor: "CastEditor" },
    "./scene-editor": { SceneEditor: "SceneEditor" },
    "./app-editor": { AppEditor: "AppEditor" },
    "./modern-studio.module.css": { default: new Proxy({}, { get: (_, key) => key }) },
  });
  h.render();
  const publishStep = nodes(h.tree).find((n) => n.type === "button" && text(n).endsWith("Terbitkan"));
  assert.ok(publishStep);
  publishStep.props.onClick();
  h.render();
  click(h, "Terbitkan episode");
  const confirm = nodes(h.tree).find((n) => n.type === "button" && text(n) === "Ya, terbitkan");
  const first = confirm.props.onClick();
  confirm.props.onClick();
  assert.equal(saveMode, true);
  complete(6);
  await new Promise(setImmediate);
  assert.equal(calls.length, 1);
  assert.equal(calls[0][0], "author/episodes/7/publish");
  assert.equal(calls[0][1].expected_revision, 6);
  await first;
});

test('canonical progress requests use episode ID mode rather than treating it as an episode number', async () => {
  const requested = [];
  const h = harness(canonicalFile, {}, {
    apiGet: async (path) => { requested.push(path); return { success: true, data: { au_state: null } }; },
  });
  h.render({
    phoneConfig: { format_version: 2 },
    auScript: { format_version: 2, flow: { scenes: [{ id: "intro", type: "chat", text: "Mulai" }] } },
    seriesId: 9,
    episodeId: 7,
    isTestRig: false,
  });
  await new Promise(setImmediate);
  h.render();
  assert.deepEqual(requested, ["reader/series/9/episodes/7/au-progress?by=id"]);
});

test('QC10 physical keyboard enables guided reply without simulator keystrokes', () => {
  const h = openCanonicalPhone({format_version:2}, {format_version:2,flow:{playback:'guided',start:'choice',scenes:[{id:'choice',type:'choice',choices:[{text:'Ya, aku siap.',to:'end'}]},{id:'end',type:'ending',text:'Selesai'}]}});
  click(h, 'Lanjutkan cerita');
  click(h, 'Ya, aku siap.');
  let send = nodes(h.tree).find(n=>n.type==='button' && text(n)==='Kirim balasan');
  assert.equal(send.props.disabled,true);
  const input = nodes(h.tree).find(n=>n.props?.['aria-label']==='Balasan pilihan');
  input.props.onChange({target:{value:'Aku siap'}}); h.render();
  send = nodes(h.tree).find(n=>n.type==='button' && text(n)==='Kirim balasan');
  assert.equal(send.props.disabled,false);
  send.props.onClick(); h.render();
  assert.equal(nodes(h.tree).some(n=>n.type==='button' && text(n)==='Kirim balasan'),false);
  assert.ok(text(h.tree).includes('Aku siap'));
});

test('QC10 all chosen widgets render, missing date has no author placeholder', () => {
  const h = openCanonicalPhone({format_version:2, device:{home_screen:{apps:[],dock:[],widgets:['weather','calendar','clock']}, weather_temp:0}}, {format_version:2,flow:{scenes:[]}});
  assert.equal(nodes(h.tree).filter(n=>n.type==='button' && n.props.className==='glass widget').length,3);
  assert.ok(text(h.tree).includes('Jam cerita'));
  assert.ok(text(h.tree).includes('0°'));
  assert.equal(text(h.tree).includes('Tanggal cerita'),false);
});

test('QC10 protected reader preserves saved flow while loading a new revision after PIN', async () => {
  const key='altverse_modern_graph_author_9_7';
  const state={revision:7,screen:'story',pin_unlocked:true,flow_state:{scene_id:'later',message_index:1,history:[{text:'Sudah dibaca'}]}};
  const doc={phone:{format_version:2,has_passcode:true},script:{format_version:2,revision:7,flow:{start:'first',scenes:[{id:'first',type:'chat',text:'Pertama',next:'later'},{id:'later',type:'chat',text:'Terakhir'}]}}};
  const h=harness(canonicalFile,{[key]:JSON.stringify(state)},{apiPost:async()=>({success:true,data:{valid:true,reader_document:doc}})});
  h.render({seriesId:9,episodeId:7,phoneConfig:{format_version:2,has_passcode:true,passcode_length:4},auScript:{}});
  assert.equal(JSON.parse(h.stored.get(key)).flow_state.scene_id,'later');
  nodes(h.tree).find(n=>n.type==='button'&&text(n).startsWith('Buka ponsel')).props.onClick();h.render();
  for(const digit of ['1','2','3','4'])click(h,digit);
  await new Promise(setImmediate);h.render();
  assert.equal(JSON.parse(h.stored.get(key)).flow_state.scene_id,'later');
  assert.ok(text(h.tree).includes('Sudah dibaca'));
});

function openCanonicalPhone(phoneConfig, auScript) {
  const h = harness(canonicalFile);
  h.render({ phoneConfig, auScript, isTestRig: true });
  const unlock = nodes(h.tree).find((node) => node.type === "button" && text(node).startsWith("Buka ponsel"));
  assert.ok(unlock);
  unlock.props.onClick();
  h.render();
  return h;
}

test('canonical Notes and Instagram endings render the referenced authored content without exposing raw target ids', () => {
  for (const presentation of ["notes", "instagram"]) {
    const target = presentation + "_private_target";
    const expected = presentation === "notes" ? "Catatan yang ditemukan" : "Postingan yang ditinggalkan";
    const phoneConfig = {
      format_version: 2,
      apps: {
        notes: [{ id: target, title: "Surat terakhir", body: expected }],
        instagram: { posts: [{ id: target, username: "Nara", caption: expected, image_url: "https://example.com/ending.jpg" }] },
      },
    };
    const auScript = {
      format_version: 2,
      flow: {
        start: "finish",
        playback: "manual",
        scenes: [{ id: "finish", type: "ending", ending_id: "epilogue" }],
        endings: { epilogue: { presentation, target, title: "Epilog", summary: "Cerita selesai" } },
      },
    };
    const h = openCanonicalPhone(phoneConfig, auScript);
    click(h, "Lanjutkan cerita");
    click(h, "Lanjutkan cerita");
    assert.ok(text(h.tree).includes(expected), text(h.tree));
    assert.equal(text(h.tree).includes(target), false);
    if (presentation === "instagram") {
      assert.ok(nodes(h.tree).some((node) => node.type === "img" && node.props.src === "https://example.com/ending.jpg"));
    }
    assert.equal(h.writes.length, 0);
  }
});

test('canonical Instagram exposes authored Stories and Reels details even with no feed posts', () => {
  const h = openCanonicalPhone({
    format_version: 2,
    device: { home_screen: { apps: ["instagram"], dock: [], widgets: [] } },
    apps: { instagram: {
      posts: [],
      stories: [{ name: "Pesan pagi", caption: "Tunggu di stasiun", image_url: "https://example.com/story.jpg" }],
      reels: [{ name: "Rekaman sore", caption: "Perjalanan pulang", video_url: "https://example.com/reel.mp4" }],
    } },
  }, { format_version: 2, flow: { scenes: [] } });
  click(h, " Instagram");
  assert.ok(text(h.tree).includes("Stories"));
  assert.ok(text(h.tree).includes("Reels"));
  assert.equal(text(h.tree).includes("Belum ada isi di aplikasi ini."), false);
  const story = nodes(h.tree).find((node) => node.type === "button" && text(node).includes("Pesan pagi"));
  assert.ok(story);
  story.props.onClick();
  h.render();
  assert.ok(text(h.tree).includes("Tunggu di stasiun"));
  assert.ok(nodes(h.tree).some((node) => node.type === "img" && node.props.src === "https://example.com/story.jpg"));
  nodes(h.tree).find((node) => node.type === "button" && node.props["aria-label"] === "Kembali").props.onClick();
  h.render();
  const reel = nodes(h.tree).find((node) => node.type === "button" && text(node).includes("Rekaman sore"));
  reel.props.onClick();
  h.render();
  assert.ok(text(h.tree).includes("Perjalanan pulang"));
  assert.ok(nodes(h.tree).some((node) => node.type === "video" && node.props.src === "https://example.com/reel.mp4"));
});

test('canonical app lists preserve Flutter YouTube posts and fictional bank transactions alongside Web fields', () => {
  const script = { format_version: 2, flow: { scenes: [] } };
  for (const app of ["youtube", "bank"]) {
    const data = app === "youtube"
      ? { videos: [{ title: "Video web" }], posts: [{ title: "Video Flutter", video_url: "https://example.com/clip.mp4" }] }
      : { items: [{ title: "Catatan web" }], transactions: [{ title: "Catatan Flutter" }], name: "Dompet cerita", balance: 42 };
    const h = openCanonicalPhone({
      format_version: 2,
      device: { home_screen: { apps: [app], dock: [], widgets: [] } },
      apps: { [app]: data },
    }, script);
    click(h, app === "youtube" ? " YouTube" : " Bank");
    assert.ok(text(h.tree).includes(app === "youtube" ? "Video web" : "Catatan web"));
    assert.ok(text(h.tree).includes(app === "youtube" ? "Video Flutter" : "Catatan Flutter"));
    if (app === "bank") {
      assert.ok(text(h.tree).includes("Saldo fiksi: 42"));
      assert.ok(text(h.tree).includes("Tanpa transaksi uang atau pembayaran."));
    }
    assert.equal(h.writes.length, 0);
  }
});
