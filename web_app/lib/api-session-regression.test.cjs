const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const ts = require("typescript");

function deferred() {
  let resolve, reject;
  const promise = new Promise((yes, no) => { resolve = yes; reject = no; });
  return { promise, resolve, reject };
}
function response(data) {
  return { ok: true, status: 200, json: async () => ({ success: true, data }) };
}
function modules() {
  const queue = [];
  function evaluate(file, imports, extra = {}) {
    const loaded = { exports: {} };
    vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname, file), "utf8"), {
      compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
    }).outputText, {
      module: loaded, exports: loaded.exports,
      require: (name) => {
        assert.ok(name in imports, "Unexpected import " + name);
        return imports[name];
      },
      fetch: () => { const item = deferred(); queue.push(item); return item.promise; },
      URLSearchParams, FormData, AbortSignal, console, process: { env: {} }, ...extra,
    });
    return loaded.exports;
  }
  const i18nStub = {
    getActiveLocale: () => "en",
    translateServerMessage: (msg) => msg || "",
    getDictionary: () => ({
      nav: {
        switchRoleFailed: "Failed to switch role",
        sessionChangedReload: "Session changed. Please reload before switching roles.",
        switchedToAuthorRole: "Switched to Author Studio Mode",
        switchedToReaderRole: "Switched to Reader Mode",
        switchRoleServerError: "Could not reach the server while switching roles",
      },
    }),
  };
  const langStoreStub = {
    useLanguageStore: {
      getState: () => ({
        locale: "en",
        syncFromUserPreference: () => {},
      }),
    },
  };
  const api = evaluate("api-client.ts", {
    "./error-helper": { formatApiErrorMessage: () => "Periksa isian." },
    "./i18n": i18nStub,
    "./language-store": langStoreStub,
    "./proxy-security": { BoundedLRUMap: class extends Map { constructor() { super(); } } },
  });
  const auth = evaluate("auth-store.ts", {
    "./api-client": api,
    "./i18n": i18nStub,
    "./language-store": langStoreStub,
    zustand: { create: (create) => {
      let state;
      state = create((patch) => { state = { ...state, ...patch }; }, () => state);
      return { getState: () => state };
    } },
  }).useAuthStore;
  return { api, auth, queue };
}

test("role changes invalidate cached author data for the same account", async () => {
  const { api, auth, queue } = modules();
  auth.getState().setUser({ id: 1, role: "author" });
  const pending = api.apiGet("author/series");
  queue[0].resolve(response([{ id: 5 }]));
  await pending;
  assert.ok(api.getCached("author/series"));
  auth.getState().setUser({ id: 1, role: "reader" });
  assert.equal(api.getCached("author/series"), null);
});

test("late account A response cannot replace account B cache or its pending request", async () => {
  const { api, queue } = modules();
  const old = api.apiGet("author/episodes/8/modern-studio");
  api.clearAllApiCaches();
  const current = api.apiGet("author/episodes/8/modern-studio");
  queue[0].resolve(response({ owner: "A" }));
  assert.equal((await old).success, false);
  assert.equal(api.getCached("author/episodes/8/modern-studio"), null);
  const joined = api.apiGet("author/episodes/8/modern-studio");
  assert.equal(queue.length, 2);
  queue[1].resolve(response({ owner: "B" }));
  assert.equal((await current).data.owner, "B");
  assert.equal((await joined).data.owner, "B");
  assert.equal(api.getCached("author/episodes/8/modern-studio").data.owner, "B");
});

test("a pre-save GET cannot repopulate the cache after a successful save", async () => {
  const { api, queue } = modules();
  const old = api.apiGet("author/episodes/8/modern-studio");
  const save = api.apiPut("author/episodes/8/modern-studio", { expected_revision: 2 });
  queue[1].resolve(response({ revision: 3 }));
  await save;
  const readBack = api.apiGet("author/episodes/8/modern-studio");
  assert.equal(queue.length, 3);
  queue[0].resolve(response({ revision: 2 }));
  await old;
  assert.equal(api.getCached("author/episodes/8/modern-studio"), null);
  queue[2].resolve(response({ revision: 3 }));
  assert.equal((await readBack).data.revision, 3);
});

test("a profile refresh clears account caches when server identity changed", async () => {
  const { api, auth, queue } = modules();
  auth.getState().setUser({ id: 1, role: "author" });
  const cached = api.apiGet("author/series");
  queue[0].resolve(response({ owner: 1 }));
  await cached;
  const refresh = auth.getState().refreshProfile();
  queue[1].resolve(response({ user: { id: 2, role: "author" } }));
  await refresh;
  assert.equal(auth.getState().user.id, 2);
  assert.equal(api.getCached("author/series"), null);
});

test("late profile refresh cannot replace a newly selected account", async () => {
  const { auth, queue } = modules();
  auth.getState().setUser({ id: 1, role: "author" });
  const refresh = auth.getState().refreshProfile();
  auth.getState().setUser({ id: 2, role: "author" });
  queue[0].resolve(response({ user: { id: 1, role: "author" } }));
  await refresh;
  assert.equal(auth.getState().user.id, 2);
});

test("confirmed deletion clears private session locally without another logout request", async () => {
  const { api, auth, queue } = modules();
  auth.getState().setUser({ id: 1, role: "author" });
  const read = api.apiGet("author/series");
  queue[0].resolve(response([{ id: 5 }]));
  await read;
  const logout = auth.getState().logout({ localOnly: true });
  assert.equal(auth.getState().user, null);
  assert.equal(auth.getState().activeMode, "reader");
  assert.equal(api.getCached("author/series"), null);
  assert.equal(queue.length, 1, "successful DELETE already cleared server cookies");
  await logout;
});

test("a late logout response cannot erase a newer account", async () => {
  const { auth, queue } = modules();
  auth.getState().setUser({ id: 1, role: "author" });
  const logout = auth.getState().logout();
  auth.getState().setUser({ id: 2, role: "reader" });
  queue[0].resolve(response({}));
  await logout;
  assert.equal(auth.getState().user.id, 2);
});

test("strict AI reads reject network failures while ordinary screens retain their stale fallback", async () => {
  const {api, queue} = modules();
  const endpoint = 'author/episodes/8/ai/state';
  const initial = api.apiGet(endpoint);
  queue[0].resolve(response({canvas: {fingerprint: 'old'}, can_undo: true}));
  await initial;
  const ordinary = api.apiGet(endpoint, undefined, {forceRefresh: true});
  const strict = api.apiGet(endpoint, undefined, {forceRefresh: true, allowStaleFallback: false});
  assert.equal(queue.length, 3, 'strict reads must not join an in-flight request with permissive fallback');
  queue[1].reject(new Error('offline'));
  queue[2].reject(new Error('offline'));
  assert.equal((await ordinary).success, true);
  const failed = await strict;
  assert.equal(failed.success, false);
  assert.equal(failed.statusCode, 0);
  assert.equal(failed.data, null);
});
