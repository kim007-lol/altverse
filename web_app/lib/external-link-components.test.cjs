const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');
const { translationFixture } = require('../tests/fixtures/translation.cjs');
const root = path.resolve(__dirname, '..');
function compile(file, modules) {
  const exports = {};
  const source = ts.transpileModule(fs.readFileSync(path.join(root, file), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX, esModuleInterop: true },
  }).outputText;
  new Function('require', 'exports', 'setTimeout', 'clearTimeout', 'setInterval', 'clearInterval', 'performance', 'document', source)(
    (name) => { assert.ok(name in modules, `Unknown dependency ${name}`); return modules[name]; }, exports,
    modules.timers.timeout, () => {}, modules.timers.interval, () => {}, { now: () => modules.timers.now },
    modules.document || { visibilityState: 'visible', hasFocus: () => true });
  return exports;
}
function harness(file, overrides = {}) {
  let cursor = 0, mounting = true;
  const slots = [], effects = [], cleanups = [], calls = [];
  const timers = { timeouts: [], intervals: [], now: 0 };
  timers.timeout = (fn, delay) => { timers.timeouts.push({ fn, delay }); return timers.timeouts.length; };
  timers.interval = (fn) => { timers.intervals.push(fn); return timers.intervals.length; };
  const jsx = (type, props) => ({ type, props });
  const react = {
    useState(initial) { const i = cursor++; if (!(i in slots)) slots[i] = typeof initial === 'function' ? initial() : initial; return [slots[i], (next) => { slots[i] = typeof next === 'function' ? next(slots[i]) : next; }]; },
    useRef(initial) { const i = cursor++; if (!(i in slots)) slots[i] = { current: initial }; return slots[i]; },
    useEffect(effect) { if (mounting) effects.push(effect); },
    useCallback(fn) { return fn; },
  };
  const services = {
    apiGet: async () => ({ success: true, data: { music_path: '', music_title: '' } }),
    apiPatch: async (...args) => { calls.push(['PATCH', ...args]); return { success: true, data: { id: 77 } }; },
    apiPost: async (...args) => { calls.push(['POST', ...args]); return { success: true, data: { id: 77 } }; },
    apiUploadMedia: async (...args) => { calls.push(['UPLOAD', ...args]); return { success: true, data: { path: 'episodes/song.mp3' } }; },
    resolveMediaUrl: (value) => !value ? '' : value.startsWith('https:') ? value : 'https://cdn.example.com/' + value,
    parseJsonSafe: (value, fallback) => value || fallback,
    getCached: () => null,
    ...overrides,
  };
  const modules = {
    react, timers,
    'react/jsx-runtime': { jsx, jsxs: jsx, Fragment: 'fragment' },
    'lucide-react': new Proxy({}, { get: (_, name) => String(name) }),
    '@/lib/api-client': services,
    '@/lib/theme-store': { useThemeStore: (select) => select({ tokens: {} }) },
    '@/lib/use-translation': { useTranslation: () => translationFixture('id') },
    './episode-music-panel': { EpisodeMusicPanel: 'music-panel' },
    'next/navigation': { useParams: () => ({ id: '50', seriesId: '50', episodeId: '77' }), useRouter: () => ({ push() {}, back() {} }) },
    'next/link': { __esModule: true, default: 'Link' },
    sonner: { toast: { success() {}, info() {}, error() {} } },
    '@/lib/auth-store': { useAuthStore: () => ({ user: overrides.authUser === undefined ? { id: 9 } : overrides.authUser, isInitialized: overrides.authInitialized ?? true, refreshProfile: async () => {} }) },
    '@/components/layout/app-shell': { AppShell: 'AppShell' },
    '@/components/shared/author-episode-editor': { AuthorEpisodeEditor: 'AuthorEpisodeEditor' },
    '@/components/studio/ai/ai-story-partner': { AIStoryPartner: 'AIStoryPartner', AIStoryMemoryButton: 'AIStoryMemoryButton' },
    '@/lib/modern-document': { characterList: () => [] },
    '@/components/shared/user-nameplate': { UserNameplate: 'UserNameplate' },
    '@/components/reader/modern-phone-player': { ModernPhonePlayer: 'ModernPhonePlayer' },
    '@/components/reader/classic-au-renderer': { ClassicAuRenderer: 'ClassicAuRenderer' },
    '@/components/reader/ClassicCarouselReader': { ClassicCarouselReader: 'ClassicCarouselReader' },
    '@/components/reader/episode-comment-drawer': { EpisodeCommentDrawer: 'EpisodeCommentDrawer' },
    '@/components/reader/modern-external-wrapper': { ModernExternalWrapper: 'ModernExternalWrapper' },
    '@/components/reader/episode-background-music': { EpisodeBackgroundMusic: 'EpisodeBackgroundMusic' },
  };
  const document = { visibilityState: 'visible', focused: true, listeners: {},
    hasFocus: () => document.focused,
    addEventListener: (name, fn) => { document.listeners[name] = fn; },
    removeEventListener: (name) => { delete document.listeners[name]; } };
  modules.document = document;
  modules['@/lib/external-link-reader'] = compile('lib/external-link-reader.ts', modules);
  modules['@/lib/reader-logic'] = compile('lib/reader-logic.ts', modules);
  const exported = compile(file, modules);
  const Component = exported.EpisodeMusicPanel || exported.AuthorEpisodeEditor || exported.ModernExternalWrapper || exported.EpisodeBackgroundMusic || exported.ReadingView || exported.default;
  return {
    calls, services, timers, document,
    render(props) { cursor = 0; const tree = Component(props); mounting = false; return tree; },
    async effects() { for (const effect of effects) { const cleanup = effect(); if (typeof cleanup === 'function') cleanups.push(cleanup); } await new Promise(setImmediate); },
    unmount() { cleanups.forEach((cleanup) => cleanup()); },
  };
}
function nodes(tree) { if (!tree || typeof tree !== 'object') return []; if (Array.isArray(tree)) return tree.flatMap(nodes); return [tree, ...nodes(tree.props?.children)]; }
function text(tree) { if (typeof tree === 'string' || typeof tree === 'number') return String(tree); if (!tree) return ''; if (Array.isArray(tree)) return tree.map(text).join(' '); return text(tree.props?.children); }
function button(tree, label) { const found = nodes(tree).find((node) => node.type === 'button' && (node.props['aria-label'] === label || text(node).includes(label))); assert.ok(found, `Missing button ${label}`); return found.props; }
function input(tree, label) { const wrapper = nodes(tree).find((node) => node.type === 'label' && text(node).includes(label)); assert.ok(wrapper, `Missing field ${label}`); return nodes(wrapper).find((node) => ['input', 'textarea', 'select'].includes(node.type)).props; }

test('music panel uploads audio with music kind, saves title/path and explicitly removes it', async () => {
  const h = harness('components/shared/episode-music-panel.tsx');
  const props = { episodeId: 77 };
  let tree = h.render(props);
  await h.effects(); tree = h.render(props);
  const file = new File(['audio'], 'song.mp3', { type: 'audio/mpeg' });
  nodes(tree).find((node) => node.type === 'input' && node.props.type === 'file').props.onChange({ target: { files: [file], value: 'file' } });
  await new Promise(setImmediate);
  await button(h.render(props), 'Simpan musik').onClick();
  assert.equal(h.calls[0][0], 'UPLOAD');
  assert.equal(h.calls[0][2], 'music');
  assert.deepEqual(h.calls[1], ['PATCH', 'author/episodes/77', { music_path: 'episodes/song.mp3', music_title: 'song' }]);
  await button(h.render(props), 'Hapus musik').onClick();
  assert.deepEqual(h.calls[2][2], { music_path: '', music_title: '' });
});

test('music panel rejects unsafe pasted audio before issuing a request', async () => {
  const h = harness('components/shared/episode-music-panel.tsx');
  const props = { episodeId: 77 };
  h.render(props); await h.effects();
  input(h.render(props), 'URL musik').onChange({ target: { value: 'javascript:alert(1)' } });
  await button(h.render(props), 'Simpan musik').onClick();
  assert.equal(h.calls.length, 0);
  assert.ok(text(h.render(props)).includes('HTTPS'));
});

test('music panel prevents overwriting saved audio when initial load fails', async () => {
  const h = harness('components/shared/episode-music-panel.tsx', { apiGet: async () => ({ success: false, message: 'Koneksi terputus' }) });
  const props = { episodeId: 77 };
  h.render(props); await h.effects();
  const tree = h.render(props);
  assert.equal(button(tree, 'Simpan musik').disabled, true);
  assert.ok(text(tree).includes('Koneksi terputus'));
  assert.ok(button(tree, 'Muat ulang musik'));
  await button(tree, 'Simpan musik').onClick();
  assert.equal(h.calls.length, 0);
});

test('external author mode checks URL before create and submits source/music contract', async () => {
  const h = harness('components/shared/author-episode-editor.tsx');
  const saved = [];
  const props = { seriesId: 50, auType: 'modern', nextNumber: 1, onClose() {}, onSaved: (...args) => saved.push(args) };
  input(h.render(props), 'Judul episode').onChange({ target: { value: 'Cerita dari luar' } });
  nodes(h.render(props)).find((node) => node.type === 'input' && node.props.value === 'external_link').props.onChange();
  input(h.render(props), 'Tautan cerita publik').onChange({ target: { value: 'https://stories.example.com/my-story/#opening' } });
  await nodes(h.render(props)).find((node) => node.type === 'form').props.onSubmit({ preventDefault() {} });
  assert.equal(h.calls.length, 0);
  h.services.apiPost = async (endpoint, payload) => { h.calls.push(['POST', endpoint, payload]); return endpoint.endsWith('check-external-url')
    ? { success: true, data: { normalized_url: 'https://stories.example.com/my-story', domain: 'stories.example.com', embeddable: false, review_status: 'pending_review' } }
    : { success: true, data: { id: 77 } }; };
  await button(h.render(props), 'Cek tautan').onClick();
  await new Promise(setImmediate);
  assert.ok(text(h.render(props)).includes('Menunggu peninjauan'));
  await nodes(h.render(props)).find((node) => node.type === 'form').props.onSubmit({ preventDefault() {} });
  assert.equal(h.calls[1][2].modern_source_type, 'external_link');
  assert.equal(h.calls[1][2].external_url, 'https://stories.example.com/my-story/#opening');
  assert.equal(saved[0][1], false);
});

test('author episode save rejects invalid music and waits for audio upload to finish', async () => {
  const h = harness('components/shared/author-episode-editor.tsx');
  const props = { seriesId: 50, auType: 'classic', nextNumber: 1, onClose() {}, onSaved() {} };
  input(h.render(props), 'Judul episode').onChange({ target: { value: 'Classic audio' } });
  nodes(h.render(props)).find(node => node.type === 'music-panel').props.onChange({ music_path: 'javascript:alert(1)', music_title: 'Unsafe' });
  await nodes(h.render(props)).find(node => node.type === 'form').props.onSubmit({ preventDefault() {} });
  assert.equal(h.calls.length, 0);
  assert.ok(text(h.render(props)).includes('HTTPS'));
  const panel = nodes(h.render(props)).find(node => node.type === 'music-panel');
  panel.props.onChange({ music_path: 'episodes/song.mp3', music_title: 'Soundtrack' });
  panel.props.onBusyChange(true);
  assert.equal(button(h.render(props), 'Buat episode').disabled, true);
  await nodes(h.render(props)).find(node => node.type === 'form').props.onSubmit({ preventDefault() {} });
  assert.equal(h.calls.length, 0);
  panel.props.onBusyChange(false);
  await nodes(h.render(props)).find(node => node.type === 'form').props.onSubmit({ preventDefault() {} });
  assert.equal(h.calls[0][2].music_path, 'episodes/song.mp3');
});

test('external wrapper never embeds unapproved source and uses restrictive sandbox when approved', async () => {
  const base = { external_url: 'https://stories.example.com/story', external_embeddable: true };
  const props = { title: 'Story', source: base, onReport: async () => null };
  const h = harness('components/reader/modern-external-wrapper.tsx');
  assert.equal(nodes(h.render(props)).filter((node) => node.type === 'iframe').length, 0);
  const approved = { ...props, source: { ...base, external_review_status: 'approved' } };
  const frame = nodes(h.render(approved)).find((node) => node.type === 'iframe');
  assert.equal(frame.props.sandbox, 'allow-scripts allow-same-origin');
  assert.equal(frame.props.referrerPolicy, 'no-referrer');
  assert.ok(!frame.props.sandbox.includes('forms'));
});

test('external wrapper provides twelve-second fallback and only qualifies after visible dwell', async () => {
  let qualified = 0;
  const h = harness('components/reader/modern-external-wrapper.tsx');
  const props = { title: 'Story', source: { external_url: 'https://stories.example.com/story', external_review_status: 'approved', external_embeddable: true }, onReport: async () => null, onQualifiedRead: () => qualified++ };
  h.render(props); await h.effects();
  assert.equal(qualified, 0);
  assert.equal(h.timers.timeouts[0].delay, 12000);
  h.timers.timeouts[0].fn();
  assert.ok(text(h.render(props)).includes('Situs sumber mungkin membatasi'));
  const clock = harness('components/reader/modern-external-wrapper.tsx');
  clock.render({ ...props, source: { ...props.source, external_embeddable: false } });
  await clock.effects();
  for (let n = 0; n < 14; n++) { clock.timers.now += 1000; clock.timers.intervals[0](); }
  assert.equal(qualified, 0);
  clock.document.visibilityState = 'hidden'; clock.document.listeners.visibilitychange();
  clock.timers.now += 30000; clock.timers.intervals[0]();
  clock.document.visibilityState = 'visible'; clock.document.listeners.visibilitychange();
  assert.equal(qualified, 0);
  clock.timers.now += 999; clock.timers.intervals[0]();
  assert.equal(qualified, 0);
  clock.timers.now += 1; clock.timers.intervals[0]();
  assert.equal(qualified, 1);
  clock.timers.now += 1000; clock.timers.intervals[0]();
  assert.equal(qualified, 1);
});

test('BGM starts stopped/muted for external and releases audio on unmount', async () => {
  let plays = 0, pauses = 0, removed = 0;
  const h = harness('components/reader/episode-background-music.tsx');
  const props = { source: 'episodes/song.mp3', episodeKey: '77', external: true };
  const tree = h.render(props);
  const node = nodes(tree).find((item) => item.type === 'audio');
  const audio = { muted: false, play: async () => { plays++; }, pause: () => pauses++, removeAttribute: () => removed++, load() {} };
  node.props.ref.current = audio;
  await h.effects();
  assert.equal(plays, 0);
  assert.equal(audio.muted, true);
  await button(h.render(props), 'Putar musik latar').onClick();
  assert.equal(plays, 1);
  assert.equal(audio.muted, false);
  h.unmount();
  assert.equal(pauses, 1); assert.equal(removed, 1);
});

test('native Modern early return retains episode BGM from allowed top-level metadata', async () => {
  const h = harness('components/reader/reading-view.tsx', { apiGet: async (endpoint) => ({ success: true, data: endpoint.includes('/episodes/77')
    ? { episode: { id: 77, series_id: 50, title: 'Native' }, au_type: 'modern', music_path: 'episodes/song.mp3', music_title: 'Shared song', phone_config: { format_version: 2 }, au_script: { flow: { scenes: [{ id: 'a', type: 'chat' }] } } }
    : [] }) });
  h.render({}); await h.effects();
  const tree = h.render({});
  assert.ok(nodes(tree).some(node => node.type === 'ModernPhonePlayer'));
  const music = nodes(tree).find(node => node.type === 'EpisodeBackgroundMusic');
  assert.ok(music, 'Modern early return must mount the shared BGM component');
  assert.equal(music.props.title, 'Shared song');
  assert.equal(music.props.source, 'episodes/song.mp3', 'The shared player resolves the raw storage key exactly once');
});

test('external reader uses its qualified token route without instant progress or read tracking', async () => {
  const h = harness('components/reader/reading-view.tsx', { apiGet: async (endpoint) => ({ success: true, data: endpoint.includes('/episodes/77')
    ? { episode: { id: 77, series_id: 50, title: 'External' }, au_type: 'modern', modern_source_type: 'external_link', external_url: 'https://stories.example.com/story', external_review_status: 'approved', external_embeddable: true, external_read_token: 'qualified-token' }
    : [] }) });
  h.render({}); await h.effects();
  assert.equal(h.calls.length, 0);
  const wrapper = nodes(h.render({})).find(node => node.type === 'ModernExternalWrapper');
  assert.ok(wrapper);
  wrapper.props.onQualifiedRead(); wrapper.props.onQualifiedRead();
  await new Promise(setImmediate);
  assert.deepEqual(h.calls, [['POST', 'reader/series/50/episodes/77/external-read', { token: 'qualified-token' }]]);
});

test('locked Modern reader mounts neither external story nor BGM even when metadata is stale', async () => {
  const h = harness('components/reader/reading-view.tsx', { apiGet: async (endpoint) => ({ success: true, data: endpoint.includes('/episodes/77')
    ? { locked: true, episode: { id: 77, series_id: 50, title: 'Locked', modern_source_type: 'external_link', music_path: 'episodes/song.mp3', external_url: 'https://stories.example.com/story' }, au_type: 'modern' }
    : [] }) });
  h.render({}); await h.effects();
  const tree = h.render({});
  assert.equal(nodes(tree).some(node => ['ModernExternalWrapper', 'EpisodeBackgroundMusic', 'ModernPhonePlayer'].includes(node.type)), false);
  assert.equal(h.calls.length, 0);
});

test('guest external token qualifies once while authenticated social reporting remains locked', async () => {
  const h = harness('components/reader/reading-view.tsx', { authUser: null, apiGet: async (endpoint) => ({ success: true, data: endpoint.includes('/episodes/77')
    ? { episode: { id: 77, series_id: 50, title: 'Guest external' }, au_type: 'modern', modern_source_type: 'external_link', external_url: 'https://stories.example.com/story', external_review_status: 'approved', external_embeddable: true, external_read_token: 'guest-token' }
    : [] }) });
  h.render({}); await h.effects();
  const wrapper = nodes(h.render({})).find(node => node.type === 'ModernExternalWrapper');
  wrapper.props.onQualifiedRead(); wrapper.props.onQualifiedRead();
  await new Promise(setImmediate);
  assert.deepEqual(h.calls, [['POST', 'reader/series/50/episodes/77/external-read', { token: 'guest-token' }]]);
  assert.match(await wrapper.props.onReport('Tautan rusak', 'test'), /masuk/);
  assert.equal(h.calls.length, 1);
});

test('episode management waits for auth hydration before fetching its format and list', async () => {
  const calls = [];
  const h = harness('app/author/series/[id]/episodes/page.tsx', { authUser: null, authInitialized: false, apiGet: async (endpoint) => { calls.push(endpoint); return {success:true,data:[]}; } });
  h.render({}); await h.effects();
  assert.deepEqual(calls, [], 'An early request would be invalidated when auth hydration changes sessionEpoch');
  assert.equal(text(h.render({})).includes('Karya ini memakai AU Classic'), false, 'Unknown format must not be presented as Classic');
});

test('episode management shows a retry when the series format cannot be loaded', async () => {
  const h = harness('app/author/series/[id]/episodes/page.tsx', { apiGet: async () => ({success:false,message:'Koneksi terputus',data:null}) });
  h.render({}); await h.effects();
  const tree = h.render({});
  assert.ok(text(tree).includes('Koneksi terputus'));
  assert.ok(button(tree, 'Muat ulang karya'));
  assert.equal(button(tree, 'Tambah Episode Baru').disabled, true);
});
