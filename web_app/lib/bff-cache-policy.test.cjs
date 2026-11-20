const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { ServerResponse } = require('node:http');
const ts = require('typescript');
const { NextRequest } = require('next/server');
const { unstable_getResponseFromNextConfig } = require('next/experimental/testing/server');
const { NodeNextResponse } = require('next/dist/server/base-http/node');
const { sendResponse } = require('next/dist/server/send-response');

function loadSource(relative, fetchImpl, modules = new Map()) {
  const file = path.resolve(__dirname, relative);
  if (modules.has(file)) return modules.get(file);
  const exports = {};
  modules.set(file, exports);
  const output = ts.transpileModule(fs.readFileSync(file, 'utf8'), {
    fileName: file,
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText;
  const dependencies = (name) => name.startsWith('@/lib/')
    ? loadSource(name.slice('@/lib/'.length) + '.ts', fetchImpl, modules)
    : require(name);
  new Function('require', 'exports', 'fetch', 'process', output)(
    dependencies, exports, fetchImpl,
    { env: { BACKEND_INTERNAL_URL: 'https://backend.invalid', NODE_ENV: 'production' } },
  );
  return exports;
}

const nextConfig = loadSource('../next.config.ts').default;

async function configuredResponse(pathname) {
  return unstable_getResponseFromNextConfig({
    url: 'https://altverse.invalid' + pathname,
    nextConfig,
  });
}

// Next installs config headers before App Route responses. Exercise its actual
// Node response sender, which retains an already-set Cache-Control header.
async function outgoingResponse(pathname, routeResponse) {
  const configured = await configuredResponse(pathname);
  const outgoing = new NodeNextResponse(new ServerResponse({ method: 'HEAD' }));
  configured.headers.forEach((value, name) => outgoing.setHeader(name, value));
  await sendResponse({ method: 'HEAD' }, outgoing, routeResponse);
  return outgoing;
}

function assertPrivateNoStore(response) {
  const policy = response.getHeader('cache-control') || '';
  assert.match(policy, /(?:^|,\s*)no-store(?:,|$)/);
  assert.match(policy, /(?:^|,\s*)private(?:,|$)/);
  assert.doesNotMatch(policy, /(?:^|,\s*)public(?:,|$)/);
}

test('configured headers preserve the actual wallet BFF no-store policy for success and errors', async () => {
  for (const status of [200, 401, 403, 503]) {
    const route = loadSource('../app/api/proxy/[...path]/route.ts', async () =>
      Response.json({ success: status === 200, data: { coins: 42 } }, { status }));
    const response = await route.GET(new NextRequest('https://altverse.invalid/api/proxy/wallet', {
      headers: { cookie: 'altverse_access_token=fixture-access' },
    }), { params: Promise.resolve({ path: ['wallet'] }) });
    const outgoing = await outgoingResponse('/api/proxy/wallet', response);
    assert.equal(outgoing.statusCode, status);
    assertPrivateNoStore(outgoing);
    assert.equal(outgoing.getHeader('pragma'), 'no-cache');
  }
});

test('auth session and login responses are private even when their handlers omit cache headers', async () => {
  for (const pathname of ['/api/auth/session', '/api/auth/login', '/api/auth', '/api/proxy']) {
    const outgoing = await outgoingResponse(pathname, Response.json({ success: true }));
    assertPrivateNoStore(outgoing);
  }
});

test('API CSRF rejections retain private no-store without reaching a route handler', async () => {
  const { middleware } = loadSource('../middleware.ts');
  const pathname = '/api/auth/login';
  const rejected = middleware(new NextRequest('https://altverse.invalid' + pathname, {
    method: 'POST', headers: { 'sec-fetch-site': 'cross-site' },
  }));
  assert.equal(rejected.status, 403);
  assertPrivateNoStore(await outgoingResponse(pathname, rejected));
});

test('page revalidation and public image caching keep their own policies', async () => {
  assert.equal((await configuredResponse('/login')).headers.get('cache-control'), 'no-cache, must-revalidate');
  assert.equal((await configuredResponse('/reader')).headers.get('cache-control'), 'no-cache, must-revalidate');
  for (const pathname of ['/api/images/covers/fixture.webp', '/_next/static/chunk.js', '/_next/image', '/favicon.ico']) {
    assert.equal((await configuredResponse(pathname)).headers.get('cache-control'), null);
  }
  const image = await outgoingResponse('/api/images/covers/fixture.webp', new Response(null, {
    headers: { 'Cache-Control': 'public, max-age=31536000, immutable' },
  }));
  assert.equal(image.getHeader('cache-control'), 'public, max-age=31536000, immutable');
});
