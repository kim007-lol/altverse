import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import ts from 'typescript';

const directory = path.dirname(fileURLToPath(import.meta.url));

// Execute the actual private component with controlled hooks/network promises;
// this isolates proof-identity transitions without a live payment service.
function harness() {
  let cursor = 0, effectCursor = 0, nextObject = 0;
  const slots = [], effectSlots = [], pending = [], requests = [], revoked = [];
  const jsx = (type, props) => ({ type, props });
  const react = {
    useState(initial) {
      const index = cursor++;
      if (!(index in slots)) slots[index] = initial;
      return [slots[index], (next) => { slots[index] = typeof next === 'function' ? next(slots[index]) : next; }];
    },
    useEffect(effect, dependencies) {
      const index = effectCursor++;
      const previous = effectSlots[index];
      if (!previous || dependencies.some((value, i) => !Object.is(value, previous.dependencies[i]))) {
        pending.push(() => {
          previous?.cleanup?.();
          effectSlots[index] = { dependencies, cleanup: effect() };
        });
      }
    },
  };
  const api = {
    defaults: { baseURL: 'https://local-api.example.invalid/api/v1' },
    get(url, options) {
      return new Promise((resolve, reject) => requests.push({ url, options, resolve, reject }));
    },
  };
  const modules = {
    react,
    'react/jsx-runtime': { jsx, jsxs: jsx, Fragment: 'fragment' },
    '@/lib/api': { api },
    '@/components/ui/skeleton': { Skeleton: 'Skeleton' },
  };
  const source = fs.readFileSync(path.join(directory, '../app/dashboard/finance/page.tsx'), 'utf8') + '\nexport { AuthenticatedProofImage };';
  const compiled = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX } }).outputText;
  const exported = {};
  new Function('require', 'exports', 'URL', compiled)(
    (name) => modules[name] ?? new Proxy({}, { get: (_, property) => String(property) }),
    exported,
    { createObjectURL: () => 'blob:proof-' + (++nextObject), revokeObjectURL: (url) => revoked.push(url) },
  );
  return {
    requests, revoked,
    render(props) { cursor = effectCursor = 0; return exported.AuthenticatedProofImage(props); },
    effects() { while (pending.length) pending.shift()(); },
    flush: () => new Promise(setImmediate),
  };
}

test('same order with a new proof pointer hides the old image before its new request resolves', async () => {
  const h = harness();
  const oldProps = { topupId: 17, fallbackUrl: 'proofs/old.png', alt: 'Bukti QC' };
  h.render(oldProps); h.effects();
  h.requests[0].resolve({ data: new Blob(['old'], { type: 'image/png' }) });
  await h.flush();
  const oldImage = h.render(oldProps);
  assert.equal(oldImage.type, 'img');
  const nextProps = { ...oldProps, fallbackUrl: 'proofs/new.png' };
  assert.notEqual(h.render(nextProps).type, 'img', 'old proof must disappear immediately when its pointer changes');
  h.effects();
  assert.deepEqual(h.revoked, [oldImage.props.src]);
  assert.equal(h.requests.length, 2);
  assert.notEqual(h.render(nextProps).type, 'img');
  h.requests[1].resolve({ data: new Blob(['new'], { type: 'image/png' }) });
  await h.flush();
  const newImage = h.render(nextProps);
  assert.equal(newImage.type, 'img');
  assert.notEqual(newImage.props.src, oldImage.props.src);
});

test('a failed proof pointer does not keep the replacement in its old error state', async () => {
  const h = harness();
  const oldProps = { topupId: 17, fallbackUrl: 'proofs/missing.png', alt: 'Bukti QC' };
  h.render(oldProps); h.effects();
  h.requests[0].reject(new Error('missing'));
  await h.flush();
  assert.equal(h.render(oldProps).type, 'div');
  const nextProps = { ...oldProps, fallbackUrl: 'proofs/replacement.png' };
  assert.equal(h.render(nextProps).type, 'Skeleton', 'replacement must load instead of inheriting the old error');
  h.effects();
  h.requests[1].resolve({ data: new Blob(['replacement'], { type: 'image/png' }) });
  await h.flush();
  assert.equal(h.render(nextProps).type, 'img');
});
