import { describe, it } from "node:test";
import assert from "node:assert/strict";
import {
  buildPanelSharePath,
  clampSlideIndex,
  computePreloadSlideIndices,
  isQualifiedCarouselRead,
  resolvePanelJumpIndex,
  sanitizeCommentBody,
} from "./classic-fase5-logic.ts";

describe("Fase 5 Unified Horizontal Carousel, Deep-Link, Telemetry & Comment Helpers", () => {
  it("resolves ?panel=uid jump index cleanly and falls back to saved progress or 0", () => {
    const pages = [
      { id: 1, page_number: 1, image_path: "/api/images/1.webp", panel_uid: "pan-a" },
      { id: 2, page_number: 2, image_path: "/api/images/2.webp", panel_uid: "pan-b" },
      { id: 3, page_number: 3, image_path: "/api/images/3.webp", panel_uid: "pan-c" },
    ];
    assert.equal(resolvePanelJumpIndex(pages, "pan-b", 1), 1);
    assert.equal(resolvePanelJumpIndex(pages, "missing", 3), 2);
    assert.equal(resolvePanelJumpIndex(pages, null, 99), 2);
    assert.equal(clampSlideIndex(-4, pages.length), 0);
  });

  it("computes +/- 1 preload window without out-of-bounds indices", () => {
    assert.deepEqual(computePreloadSlideIndices(0, 5), [0, 1]);
    assert.deepEqual(computePreloadSlideIndices(2, 5), [1, 2, 3]);
    assert.deepEqual(computePreloadSlideIndices(4, 5), [3, 4]);
    assert.deepEqual(computePreloadSlideIndices(0, 0), []);
  });

  it("evaluates qualified carousel read rule (>=5s and >=3 slides, or reached end)", () => {
    assert.equal(isQualifiedCarouselRead({ dwellMs: 4999, slidesViewed: 4, reachedEnd: false }), false);
    assert.equal(isQualifiedCarouselRead({ dwellMs: 6000, slidesViewed: 2, reachedEnd: false }), false);
    assert.equal(isQualifiedCarouselRead({ dwellMs: 5000, slidesViewed: 3, reachedEnd: false }), true);
    assert.equal(isQualifiedCarouselRead({ dwellMs: 1200, slidesViewed: 1, reachedEnd: true }), true);
  });

  it("sanitizes comment bodies and builds safe panel share links", () => {
    assert.equal(sanitizeCommentBody("<script>alert(1)</script> Halo  <b>kak</b>!"), "Halo kak!");
    assert.equal(sanitizeCommentBody("   \x00\x07  "), "");
    assert.equal(buildPanelSharePath("senja-kampus", "12", "pan-c"), "/series/senja-kampus/12?panel=pan-c");
    assert.equal(buildPanelSharePath("senja-kampus", "12", null), "/series/senja-kampus/12");
  });
});

