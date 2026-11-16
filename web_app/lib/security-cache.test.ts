import { describe, test } from "node:test";
import assert from "node:assert/strict";

import {
  resolveMediaUrl,
  safeCssUrl,
  BoundedLRUMap,
  cleanSafeImageProxyPath,
  isSafeApiProxyPath,
  resolveSafeProxyResponseType,
} from "./proxy-security.ts";

describe("web security & cache hardening", () => {
  test("resolveMediaUrl rejects XSS/SVG/control schemes and preserves safe media URLs", () => {
    assert.equal(resolveMediaUrl("javascript:alert(1)"), "");
    assert.equal(resolveMediaUrl("vbscript:msgbox(1)"), "");
    assert.equal(resolveMediaUrl("data:text/html,<script>alert(1)</script>"), "");
    assert.equal(resolveMediaUrl("data:image/svg+xml,<svg onload=alert(1)>"), "");
    assert.equal(resolveMediaUrl("//evil.com/leak.png"), "");
    assert.equal(resolveMediaUrl("https://evil.com/a.png\r\nX: y"), "");

    assert.equal(resolveMediaUrl("episodes/1/page.webp"), "/api/images/episodes/1/page.webp");
    assert.equal(
      resolveMediaUrl("/api/images/episodes/1/page.webp"),
      "/api/images/episodes/1/page.webp"
    );
    assert.equal(
      resolveMediaUrl("/api/v1/images/covers/a.webp"),
      "/api/images/covers/a.webp"
    );
    assert.equal(
      resolveMediaUrl("data:image/png;base64,iVBORw0KGgo="),
      "data:image/png;base64,iVBORw0KGgo="
    );
    assert.equal(
      resolveMediaUrl("https://img.altverse.web.id/covers/a.webp"),
      "https://img.altverse.web.id/covers/a.webp"
    );
  });

  test("safeCssUrl strips CSS url() breakout characters", () => {
    assert.equal(safeCssUrl('https://img.altverse.web.id/a.png);background:url(evil)'), "");
    assert.equal(safeCssUrl('https://img.altverse.web.id/a.png" onclick="x'), "");
    assert.equal(
      safeCssUrl("https://img.altverse.web.id/covers/wall.webp"),
      'url("https://img.altverse.web.id/covers/wall.webp")'
    );
  });

  test("BoundedLRUMap caps entries and evicts oldest on insert", () => {
    const lru = new BoundedLRUMap<number>(3);
    lru.set("a", 1);
    lru.set("b", 2);
    lru.set("c", 3);
    assert.equal(lru.get("a"), 1); // refreshes "a", so "b" is oldest
    lru.set("d", 4);
    assert.equal(lru.size, 3);
    assert.equal(lru.get("b"), undefined);
    assert.equal(lru.get("a"), 1);
    assert.equal(lru.get("d"), 4);
  });

  test("image & API proxy path validators enforce prefix & traversal rules", () => {
    assert.equal(cleanSafeImageProxyPath(["proofs", "receipt.jpg"]), null);
    assert.equal(cleanSafeImageProxyPath(["..", "etc", "passwd"]), null);
    assert.equal(cleanSafeImageProxyPath(["episodes", "1", "p.webp"]), "episodes/1/p.webp");
    assert.equal(cleanSafeImageProxyPath(["classic", "ep-1", "slide.webp"]), "classic/ep-1/slide.webp");
    assert.equal(cleanSafeImageProxyPath(["assets", "bg.png"]), "assets/bg.png");
    assert.equal(cleanSafeImageProxyPath(["series", "s1.webp"]), "series/s1.webp");

    assert.equal(isSafeApiProxyPath("reader/fyp"), true);
    assert.equal(isSafeApiProxyPath("reader/search\\evil"), false);
    assert.equal(isSafeApiProxyPath("reader/x@evil.com"), false);
    assert.equal(isSafeApiProxyPath("reader/x%00y"), false);
    assert.equal(isSafeApiProxyPath("reader//evil"), false);

    assert.deepEqual(resolveSafeProxyResponseType("text/html; charset=utf-8"), {
      contentType: "application/octet-stream",
      disposition: "attachment",
    });
    assert.deepEqual(resolveSafeProxyResponseType("image/svg+xml"), {
      contentType: "application/octet-stream",
      disposition: "attachment",
    });
    assert.deepEqual(resolveSafeProxyResponseType("image/webp"), {
      contentType: "image/webp",
      disposition: "inline",
    });
  });
});
