const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');

function loadPage(relative, extras = '', fetchImpl) {
  const source = fs.readFileSync(path.join(__dirname, relative), 'utf8');
  const output = ts.transpileModule(source + extras, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX },
  }).outputText;
  const exports = {};
  const dependencies = (name) => name === '@/lib/bff-cookies'
    ? { getBackendBaseUrl: () => 'https://backend.invalid' } : {};
  new Function('require', 'exports', 'fetch', output)(dependencies, exports, fetchImpl);
  return exports;
}

function registerValidation() {
  return loadPage('../app/register/page.tsx', '\nexport { validateFieldValue, mapBackendErrors, resolveUsername };');
}

test('registration validates username and name using backend length rules', () => {
  const { validateFieldValue: validate } = registerValidation();
  assert.equal(validate('username', ''), undefined, 'optional username may be omitted');
  assert.ok(validate('username', 'ab'));
  assert.equal(validate('username', 'reader_1'), undefined);
  assert.ok(validate('username', 'a'.repeat(51)));
  assert.ok(validate('name', 'A'));
  assert.equal(validate('name', 'Ai'), undefined);
  assert.ok(validate('name', 'a'.repeat(101)));
  assert.ok(validate('password', '1234567'));
  assert.equal(validate('password', '12345678'), undefined);
});

test('generated username fits backend bounds even with two-character or long names', () => {
  const { resolveUsername, validateFieldValue } = registerValidation();
  for (const name of ['Ai', 'Nama Pena', 'a'.repeat(100)]) {
    const username = resolveUsername(name, '');
    assert.ok(username);
    assert.equal(validateFieldValue('username', username), undefined);
  }
  assert.equal(resolveUsername('Nama', ' custom_user '), 'custom_user');
});

test('registration retains server username errors for inline display', () => {
  const { mapBackendErrors } = registerValidation();
  assert.deepEqual(mapBackendErrors({ username: ['Username sudah dipakai'], name: 'Nama terlalu pendek' }), {
    username: 'Username sudah dipakai', name: 'Nama terlalu pendek',
  });
});

test('sitemap includes series after the first 50-item page', async () => {
  const calls = [];
  const fetchImpl = async (url, options) => {
    calls.push({ url, options });
    const page = Number(new URL(url).searchParams.get('page') || 1);
    const data = page === 1
      ? Array.from({ length: 50 }, (_, i) => ({ id: i + 1, updated_at: '2026-11-11T00:00:00Z' }))
      : [{ id: 51, updated_at: '2026-11-11T00:00:00Z' }];
    return { ok: true, json: async () => ({ success: true, data, meta: { current_page: page, last_page: 2 } }) };
  };
  const sitemap = loadPage('../app/sitemap.ts', '', fetchImpl).default;
  const result = await sitemap();
  assert.ok(result.some((entry) => entry.url.endsWith('/series/51')));
  assert.equal(calls.length, 2);
  assert.equal(new URL(calls[1].url).searchParams.get('page'), '2');
  assert.ok(calls.every(({ url }) => new URL(url).searchParams.get('per_page') === '50'));
  assert.ok(calls.every(({ options }) => options.cache === 'no-store' && options.signal));
});

test('sitemap stops on an empty page even if metadata claims more pages', async () => {
  let count = 0;
  const sitemap = loadPage('../app/sitemap.ts', '', async () => {
    count++;
    assert.ok(count < 3, 'must not loop on empty result');
    return { ok: true, json: async () => ({ data: [], meta: { last_page: 100 } }) };
  }).default;
  assert.ok((await sitemap()).length > 0);
  assert.equal(count, 1);
});
