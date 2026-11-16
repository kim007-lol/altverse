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
const studioFile = path.join(root, 'app/author/episodes/[id]/modern-studio/page.tsx');
const compiled = new Map();
function compile(file) {
  if (!compiled.has(file)) compiled.set(file, ts.transpileModule(fs.readFileSync(file, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.React, esModuleInterop: true },
  }).outputText);
  return compiled.get(file);
}

function harness(file = playerFile, saved = {}, apiOverrides = {}) {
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
    '@/components/reader/modern-phone-player': { ModernPhonePlayer: 'ModernPhonePlayer', IosRealIcon: 'IosRealIcon' },
    '@/components/layout/app-shell': { AppShell: 'AppShell' },
    '@/lib/error-helper': { formatApiErrorMessage: String },
    '@/lib/theme-store': { useThemeStore: (select) => select({ tokens: {} }) },
    'next/navigation': {
      useParams: () => ({ id: '7' }),
      useSearchParams: () => new URLSearchParams('seriesId=9'),
      useRouter: () => ({ push: noNetwork, back: noNetwork }),
    },
  };
  function load(sourceFile) {
    const exports = {};
    vm.runInNewContext(compile(sourceFile), {
      exports,
      require(name) {
        if (name === '@/lib/au-schema') return load(path.join(root, 'lib/au-schema.ts'));
        if (name.endsWith('.json')) return JSON.parse(fs.readFileSync(path.resolve(path.dirname(sourceFile), name), 'utf8'));
        assert.ok(name in modules, `unmocked import: ${name}`);
        return modules[name];
      },
      window: { localStorage: storage, location: navigation, history, setTimeout: () => 1, clearTimeout() {} },
      localStorage: storage,
      console,
    }, { filename: sourceFile });
    return exports;
  }
  const exports = load(file);
  component = exports.ModernPhonePlayer || exports.default().props.children.type;
  function render(nextProps = props) {
    props = nextProps;
    for (let pass = 0; pass < 10; pass++) {
      cursor = 0; pending = []; dirty = false;
      tree = component(props);
      // Studio fetching is outside these regressions; never execute its effects.
      if (file === playerFile) pending.forEach((effect) => effect());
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

test('studio preview exit returns to the editor without changing the route or draft', () => {
  const studio = harness(studioFile);
  studio.render({});
  const pinInput = nodes(studio.tree).find((n) => n.type === 'input' && n.props.placeholder === 'Contoh: 0411');
  pinInput.props.onChange({ target: { value: '9876' } });
  studio.render();
  click(studio, '5. Try as Reader');
  let preview = nodes(studio.tree).find((n) => n.type === 'ModernPhonePlayer');
  const draft = JSON.stringify(preview.props.phoneConfig);
  assert.equal(typeof preview.props.onBack, 'function', 'studio must supply a preview-local exit');
  const player = harness();
  player.render(preview.props);
  click(player, 'Keluar Cerita');
  studio.render();
  assert.equal(player.navigation.href, '/author/episodes/7/modern-studio');
  assert.equal(studio.navigation.href, '/author/episodes/7/modern-studio');
  preview = nodes(studio.tree).find((n) => n.type === 'ModernPhonePlayer');
  assert.equal(JSON.stringify(preview.props.phoneConfig), draft);
  const returnedPinInput = nodes(studio.tree).find((n) => n.type === 'input' && n.props.placeholder === 'Contoh: 0411');
  assert.equal(returnedPinInput?.props.value, '9876', 'return to Setup HP & PIN with unsaved edits intact');
  assert.equal(preview.key, null, 'live preview must not remount on every draft edit');
  const panel = nodes(studio.tree).find((n) => n.props?.className?.includes('lg:col-span-5'));
  assert.ok(panel.props.className.includes('hidden lg:block'), 'mobile preview returns to editor');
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
  assert.equal(requestedPath, 'reader/series/9/episodes/7/au-progress');
  const persisted = JSON.parse(h.stored.get('au_modern_state_9_7'));
  assert.equal(persisted.screen, 'messages');
  assert.equal(persisted.unlockedPin, true);
  assert.equal(persisted.revealedCount, 2);
  assert.deepEqual(persisted.unlockedNotes, ['note-remote']);
});

test('studio rejects invalid non-digit or out-of-range passcode before calling API', async () => {
  const errors = [];
  let apiCalled = false;
  const studio = harness(studioFile, {}, {
    apiPut: () => { apiCalled = true; return Promise.resolve({ success: true }); },
    apiPatch: () => { apiCalled = true; return Promise.resolve({ success: true }); },
  });
  studio.render({});
  const pinInput = nodes(studio.tree).find((n) => n.type === 'input' && n.props.placeholder === 'Contoh: 0411');
  pinInput.props.onChange({ target: { value: '12ab' } });
  studio.render();
  const saveBtn = nodes(studio.tree).find((n) => n.type === 'button' && text(n).includes('Simpan'));
  assert.ok(saveBtn, 'Simpan button must exist');
  await saveBtn.props.onClick();
  assert.equal(apiCalled, false, 'invalid passcode must be rejected client-side before API call');
});


