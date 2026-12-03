const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const ts = require("typescript");
const { NextRequest } = require("next/server");

function loadRoute(fetchMock) {
  function load(file) {
    const absolute = path.resolve(__dirname, file);
    const exports = {};
    const js = ts.transpileModule(fs.readFileSync(absolute, "utf8"), {
      compilerOptions: { module: ts.ModuleKind.CommonJS },
    }).outputText;
    new Function("exports", "require", "fetch", "process", js)(
      exports,
      (name) => name.startsWith("@/lib/") ? load(name.slice(6) + ".ts") : require(name),
      fetchMock,
      { env: { BACKEND_INTERNAL_URL: "https://backend.invalid", NEXT_PUBLIC_R2_PUBLIC_URL: "https://cdn.invalid" } },
    );
    return exports;
  }
  return load("../app/api/images/[...path]/route.ts");
}

function request(key, method = "GET") {
  return [
    new NextRequest("https://web.invalid/api/images/" + key, {
      method, headers: { cookie: "altverse_access_token=fixture" },
    }),
    { params: Promise.resolve({ path: key.split("/") }) },
  ];
}

test("guarded episode media forwards the session and keeps success private", async () => {
  const route = loadRoute(async (url, init) => {
    assert.equal(url, "https://backend.invalid/images/episodes/2/page.png");
    assert.equal(init.headers.get("authorization"), "Bearer fixture");
    assert.equal(init.cache, "no-store");
    return new Response("image bytes", { headers: { "Content-Type": "image/png" } });
  });
  const response = await route.GET(...request("episodes/2/page.png"));
  assert.equal(response.status, 200);
  assert.equal(response.headers.get("cache-control"), "private, no-store");
  assert.equal(await response.text(), "image bytes");
});

test("guard denial never retries against the public CDN and cannot be cached", async () => {
  const upstreamCalls = [];
  const route = loadRoute(async (url) => {
    upstreamCalls.push(url);
    if (url.startsWith("https://cdn.invalid/")) {
      return new Response("fixture CDN", { headers: { "Content-Type": "image/png" } });
    }
    return new Response(null, { status: 404 });
  });
  const response = await route.HEAD(...request("classic/2/panel.png", "HEAD"));
  assert.deepEqual(upstreamCalls, ["https://backend.invalid/images/classic/2/panel.png"]);
  assert.equal(response.status, 404);
  assert.equal(response.headers.get("cache-control"), "private, no-store");
  assert.equal(response.body, null);
});

test("ordinary cover requests retain CDN caching without sending credentials", async () => {
  const route = loadRoute(async (url, init) => {
    assert.equal(url, "https://cdn.invalid/covers/item.png");
    assert.equal(new Headers(init.headers).has("authorization"), false);
    return new Response("fixture cover", { headers: { "Content-Type": "image/png" } });
  });
  const response = await route.GET(...request("covers/item.png"));
  assert.equal(response.status, 200);
  assert.match(response.headers.get("cache-control"), /public/);
});
