const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');
const { NextRequest } = require('next/server');

// Execute the actual route and cookie/security helpers. Only the upstream
// network is replaced; assertions inspect the returned NextResponse.
function proxyHarness(fetchImpl) {
  const modules = new Map();
  function load(relative) {
    const file = path.resolve(__dirname, relative);
    if (modules.has(file)) return modules.get(file);
    const exports = {};
    modules.set(file, exports);
    const output = ts.transpileModule(fs.readFileSync(file, 'utf8'), {
      fileName: file,
      compilerOptions: { module: ts.ModuleKind.CommonJS },
    }).outputText;
    const dependencies = (name) => name.startsWith('@/lib/')
      ? load(name.slice('@/lib/'.length) + '.ts') : require(name);
    new Function('require', 'exports', 'fetch', 'process', output)(
      dependencies, exports, fetchImpl,
      { env: { BACKEND_INTERNAL_URL: 'https://backend.invalid', NODE_ENV: 'production' } },
    );
    return exports;
  }
  return load('../app/api/proxy/[...path]/route.ts');
}

function request(pathname = 'author/episodes/7/ai/state', options = {}) {
  return new NextRequest('https://altverse.invalid/api/proxy/' + pathname, {
    headers: { cookie: 'altverse_access_token=fixture-access' },
    ...options,
  });
}

const context = (pathname = 'author/episodes/7/ai/state') => ({
  params: Promise.resolve({ path: pathname.split('/') }),
});

function assertPrivateNoStore(response) {
  const policy = response.headers.get('cache-control') || '';
  assert.match(policy, /(?:^|,\s*)no-store(?:,|$)/);
  assert.match(policy, /(?:^|,\s*)private(?:,|$)/);
  assert.equal(response.headers.get('pragma'), 'no-cache');
}

test('private AI JSON and upstream JSON errors cannot become cacheable BFF responses', async () => {
  for (const status of [200, 401, 403, 422, 503]) {
    const payload = { success: status === 200, data: { private_story: 'fixture' } };
    const route = proxyHarness(async (url, init) => {
      assert.equal(url, 'https://backend.invalid/api/v1/author/episodes/7/ai/state');
      assert.equal(init.cache, 'no-store');
      assert.equal(init.headers.get('authorization'), 'Bearer fixture-access');
      return Response.json(payload, {
        status, headers: { 'Cache-Control': 'public, max-age=86400' },
      });
    });
    const response = await route.GET(request(), context());
    assert.equal(response.status, status);
    assert.deepEqual(await response.json(), payload);
    assertPrivateNoStore(response);
  }
});

test('private binary attachments retain content and download metadata without allowing storage', async () => {
  const bytes = new Uint8Array([0, 1, 2, 255]);
  const route = proxyHarness(async () => new Response(bytes, {
    headers: {
      'Content-Type': 'image/png',
      'Content-Disposition': 'attachment; filename="fixture.png"',
      'Cache-Control': 'no-store, private',
    },
  }));
  const response = await route.GET(request(), context());
  assert.equal(response.status, 200);
  assert.equal(response.headers.get('content-type'), 'image/png');
  assert.equal(response.headers.get('content-disposition'), 'attachment; filename="fixture.png"');
  assert.deepEqual(new Uint8Array(await response.arrayBuffer()), bytes);
  assertPrivateNoStore(response);
});

test('non-standard JSON fallback also returns a private no-store response', async () => {
  const route = proxyHarness(async () => new Response('{incomplete', {
    status: 502, headers: { 'Content-Type': 'application/json' },
  }));
  const response = await route.GET(request(), context());
  assert.equal(response.status, 502);
  assert.equal(await response.text(), '{incomplete');
  assertPrivateNoStore(response);
});

test('BFF connectivity errors and rejected paths remain private without upstream data', async () => {
  let calls = 0;
  const route = proxyHarness(async () => { calls++; throw new Error('fixture network failure'); });
  const unavailable = await route.GET(request(), context());
  assert.equal(unavailable.status, 502);
  assertPrivateNoStore(unavailable);
  const rejected = await route.GET(request(), context('reader/../admin'));
  assert.equal(rejected.status, 400);
  assertPrivateNoStore(rejected);
  assert.equal(calls, 1, 'invalid paths must not contact the upstream');
});

test('token-rotating responses keep HttpOnly cookies and strip tokens without losing no-store', async () => {
  const route = proxyHarness(async () => Response.json({
    success: true,
    data: { id: 7, access_token: 'fixture-new-access', refresh_token: 'fixture-new-refresh' },
  }));
  const response = await route.POST(request('auth/switch-role', {
    method: 'POST', body: JSON.stringify({ role: 'author' }),
  }), context('auth/switch-role'));
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { success: true, data: { id: 7 } });
  const cookie = response.cookies.get('altverse_access_token');
  assert.equal(cookie.value, 'fixture-new-access');
  assert.equal(cookie.httpOnly, true);
  assert.equal(cookie.secure, true);
  assertPrivateNoStore(response);
});
