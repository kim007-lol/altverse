import { describe, it } from "node:test";
import assert from "node:assert/strict";

import {
  resolveMediaUrl,
  resolveMediaFallbackUrl,
  applyMediaFallbackOnError,
  isAcceptedMediaProxyContentType,
} from "./proxy-security.ts";
import {
  shouldRenderModernPlayer,
  readerFormatLabel,
  findEpisodeIndex,
  buildEpisodeReadHref,
  extractContinueReadingTarget,
} from "./reader-logic.ts";
import { panelBookmarkMap } from "./classic-bookmarks.ts";

describe("media resolution & image proxy guards", () => {
  it("normalizes dev_storage /aureader/ and external /images/ URLs through /api/images/", () => {
    assert.equal(
      resolveMediaUrl("http://127.0.0.1:49152/aureader/episodes/ep1/panel-1.webp"),
      "/api/images/episodes/ep1/panel-1.webp"
    );
    assert.equal(
      resolveMediaUrl("http://localhost:8080/images/covers/series-1.webp"),
      "/api/images/covers/series-1.webp"
    );
    assert.equal(
      resolveMediaUrl("https://api.altverse.web.id/api/v1/images/avatars/u1.png"),
      "/api/images/avatars/u1.png"
    );
    assert.equal(
      resolveMediaUrl("https://img.altverse.web.id/covers/a.webp"),
      "https://img.altverse.web.id/covers/a.webp"
    );
  });

  it("provides same-origin /api/images/ fallback for R2 custom-domain URLs without looping", () => {
    assert.equal(
      resolveMediaFallbackUrl("https://img.altverse.web.id/classic/ep2/p1.webp"),
      "/api/images/classic/ep2/p1.webp"
    );
    assert.equal(
      resolveMediaFallbackUrl("/api/images/classic/ep2/p1.webp"),
      ""
    );
    assert.equal(resolveMediaFallbackUrl("data:image/png;base64,abc"), "");
  });

  it("rejects HTML/JSON soft-404 content types in image proxy", () => {
    assert.equal(isAcceptedMediaProxyContentType("text/html; charset=utf-8"), false);
    assert.equal(isAcceptedMediaProxyContentType("application/json"), false);
    assert.equal(isAcceptedMediaProxyContentType("text/plain"), false);
    assert.equal(isAcceptedMediaProxyContentType("image/webp"), true);
    assert.equal(isAcceptedMediaProxyContentType("audio/mpeg"), true);
    assert.equal(isAcceptedMediaProxyContentType("application/octet-stream"), true);
    assert.equal(isAcceptedMediaProxyContentType(null), true);
  });
});

describe("reader episode rendering, matching, and Continue Reading navigation", () => {
  it("shows the true series format in locked and open reader labels", () => {
    assert.equal(readerFormatLabel("modern", true), "AU Modern · Simulasi HP");
    assert.equal(readerFormatLabel("modern"), "AU Modern · Simulasi HP interaktif");
    assert.equal(readerFormatLabel("classic", true), "AU Classic · Cerita visual");
  });

  it("hydrates initial Classic carousel bookmarks from the API envelope", () => {
    assert.deepEqual(panelBookmarkMap({ bookmarks: [{ panel_uid: "panel-1" }] }), {
      "panel-1": true,
    });
  });
  it("falls back to uploaded image pages instead of empty modern phone when no scenes/checkpoints exist", () => {
    assert.equal(
      shouldRenderModernPlayer({
        auType: "modern",
        auScript: { checkpoints: [], scenes: [] },
        phoneConfig: { has_passcode: false, passcode_length: 4, apps: [] },
        pages: [{ id: 1, image_url: "pages/1.webp" }],
      }),
      false
    );
    assert.equal(
      shouldRenderModernPlayer({
        auType: "",
        auScript: null,
        phoneConfig: { wallpaper: "" },
        pages: [{ id: 1, image_url: "pages/1.webp" }],
      }),
      false
    );
    assert.equal(
      shouldRenderModernPlayer({
        auType: "modern",
        auScript: { scenes: [{ id: "s1", messages: [{ id: "m1", text: "Halo" }] }] },
        phoneConfig: {},
        pages: [{ id: 1, image_url: "pages/1.webp" }],
      }),
      true
    );
    assert.equal(
      shouldRenderModernPlayer({
        auType: "modern",
        auScript: null,
        phoneConfig: {},
        pages: [],
      }),
      true
    );
  });

  it("uses the Modern phone reader when a flow-v2 graph exists alongside legacy pages", () => {
    assert.equal(
      shouldRenderModernPlayer({
        auType: "modern",
        auScript: { flow: { start: "s1", scenes: [{ id: "s1", type: "chat" }] } },
        phoneConfig: {},
        pages: [{ id: 1, image_url: "pages/legacy.webp" }],
      }),
      true,
    );
  });

  it("matches episode index across float strings and avoids id vs episode_number collision", () => {
    const episodes = [
      { id: 10, episode_number: 1 },
      { id: 2, episode_number: 2 },
    ];
    assert.equal(findEpisodeIndex(episodes, "1.0", 0), 0);
    assert.equal(findEpisodeIndex(episodes, "2", 2), 1);
    assert.equal(findEpisodeIndex(episodes, "10", 10), 0);
  });

  it("builds /series/:slugOrId/:episodeNumber href and extracts flat Continue Reading payloads", () => {
    assert.equal(
      buildEpisodeReadHref({
        seriesId: 9,
        seriesSlug: "kopi-senja",
        episodeNumber: 5,
        episodeId: 42,
      }),
      "/series/kopi-senja/5"
    );

    const target = extractContinueReadingTarget({
      series_id: 9,
      series_slug: "kopi-senja",
      episode_number: 5,
      last_episode_id: 42,
      last_episode: "Episode 5",
      progress_percentage: 72,
    });
    assert.equal(target.href, "/series/kopi-senja/5");
    assert.equal(target.label, "Episode 5");
    assert.equal(target.progress, 72);
  });
});

describe("single-hop image fallback", () => {
  it("retries CDN image once via /api/images/ and refuses infinite loop", () => {
    const img = {
      dataset: {} as Record<string, string | undefined>,
      currentSrc: "https://img.altverse.web.id/episodes/12/slide-1.webp",
      src: "https://img.altverse.web.id/episodes/12/slide-1.webp",
      getAttribute(name: string) {
        return name === "src" ? this.src : null;
      },
    };
    assert.equal(applyMediaFallbackOnError(img), true);
    assert.equal(img.src, "/api/images/episodes/12/slide-1.webp");
    assert.equal(applyMediaFallbackOnError(img), false);
  });
});
